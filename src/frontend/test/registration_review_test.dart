/// What the form must never claim, lose or keep out of date.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/form.dart';

typedef Answer = http.Response Function(Map<String, Object?> request);

const String notConfirmed =
    'We could not confirm the result. Look at the list before trying again.';
const String mayBeThis =
    'An exception for the same scope already exists and may be this one.';
const String conflict =
    'This page and the server disagree about sample data. Treat this as a '
    'real registration, and reload the page.';
const String promise = 'Sample data: nothing will be registered';

Answer refused(int status, String code, [Map<String, Object?>? more]) =>
    (_) => answer(status, <String, Object?>{'code': code, ...?more});

http.Response lost(Map<String, Object?> _) =>
    throw http.ClientException('offline');

Answer invalid(String field, String problem) =>
    refused(400, 'invalid_request', <String, Object?>{
      'errors': <Object?>[
        <String, String>{'field': field, 'problem': problem},
      ],
    });

/// The hook loses the first answer and then gives [second].
Harness lostThen(Answer second, {Answer? checkov}) {
  int calls = 0;
  return secOps(sampleData: false)
    ..backend.register = (Map<String, Object?> request) async {
      if (request['engine'] == 'checkov') {
        return (checkov ?? succeeded)(request);
      }
      return (calls++ == 0 ? lost : second)(request);
    };
}

Harness answering(Answer all) =>
    secOps(sampleData: false)
      ..backend.register = (Map<String, Object?> request) async => all(request);

/// Fills the Checkov form, up to before the review.
Future<void> checkovFilled(
  WidgetTester tester,
  Harness h, {
  Size size = web,
}) async {
  await open(tester, h, size: size);
  await chooseControl(tester, 'SC-AWS-S3-002');
  await fillCheckov(tester);
  await fillEnd(tester);
}

/// The server moves to the next UTC day.
void nextDay(Harness h) {
  h.now = h.now.add(const Duration(days: 1));
  h.backend.registration = <String, Object?>{
    ...h.backend.registration!,
    'first_date': '2026-12-26',
    'last_date': '2027-06-24',
  };
}

Future<void> chooseDate(WidgetTester tester, String date) =>
    type(tester, 'Expiry date', date);

String? errorOf(WidgetTester tester, String label) =>
    tester.widget<TextField>(field(label)).decoration!.errorText;

bool hasFocus(WidgetTester tester, String label) =>
    tester.widget<TextField>(field(label)).focusNode!.hasFocus;

void expectNoCertainty() {
  expect(find.textContaining('Nothing was registered'), findsNothing);
  expect(find.textContaining('Not registered'), findsNothing);
  expect(find.text('Back to edit'), findsNothing);
}

void main() {
  group('after an unclear answer', () {
    for (final (String name, Answer second, String cause)
        in <(String, Answer, String)>[
          (
            'unavailable',
            refused(503, 'unavailable'),
            'Hook exceptions are not available now.',
          ),
          (
            'too many requests',
            (_) =>
                answer(429, <String, Object?>{'message': 'Too Many Requests'}),
            'Too many requests. Try again in a moment.',
          ),
          (
            'invalid',
            invalid('reason', 'too_short'),
            'Reason: Write between 10 and 500 characters, in one paragraph',
          ),
          (
            'forbidden',
            refused(403, 'forbidden'),
            'You do not have access to this page',
          ),
          (
            'duplicate',
            refused(409, 'duplicate', <String, Object?>{
              'expires_on': '2027-01-25',
            }),
            '$mayBeThis It expires on 25 Jan 2027.',
          ),
          ('duplicate without a date', refused(409, 'duplicate'), mayBeThis),
        ]) {
      testWidgets('a retry answered $name stays not confirmed', (
        WidgetTester tester,
      ) async {
        await submit(tester, lostThen(second), engines: <String>['Hook']);
        await press(tester, find.text('Try again'));

        expect(find.text('Hook: Not confirmed'), findsOneWidget);
        expect(find.text(notConfirmed), findsOneWidget);
        expect(find.text(cause), findsOneWidget);
        expectNoCertainty();
      });
    }

    for (final (String name, Answer checkov) in <(String, Answer)>[
      ('invalid', invalid('repo', 'format')),
      ('forbidden', refused(403, 'forbidden')),
    ]) {
      testWidgets('the other part answered $name keeps the warning and offers '
          'no edit', (WidgetTester tester) async {
        await submit(tester, lostThen(succeeded, checkov: checkov));

        expect(find.text('Hook: Not confirmed'), findsOneWidget);
        expect(find.text(notConfirmed), findsOneWidget);
        expect(find.text('Back to edit'), findsNothing);
      });
    }

    testWidgets(
      'an unclear Checkov answer keeps the edit, as it stores nothing',
      (WidgetTester tester) async {
        final Harness h = secOps(sampleData: false)
          ..backend.register = (Map<String, Object?> request) async =>
              request['engine'] == 'checkov'
              ? lost(request)
              : invalid('reason', 'too_short')(request);
        await submit(tester, h);

        expect(find.text('Checkov: Not prepared'), findsOneWidget);
        expect(find.text('Back to edit'), findsOneWidget);
      },
    );

    testWidgets('a simulation from a real site does not clear the doubt', (
      WidgetTester tester,
    ) async {
      final Harness h = lostThen(
        (Map<String, Object?> request) => accepted(request, 'simulated'),
      );
      await submit(tester, h, engines: <String>['Hook']);
      await press(tester, find.text('Try again'));

      expect(find.text('Hook: Not confirmed'), findsOneWidget);
      expectNoCertainty();
    });

    testWidgets('another exception starts without doubt', (
      WidgetTester tester,
    ) async {
      final Harness h = lostThen(invalid('reason', 'too_short'));
      await submit(tester, h, engines: <String>['Hook']);
      await press(tester, find.text('Register another'));
      await chooseControl(tester, 'SC-AWS-TAG-001');
      await fillHook(tester, region: false);
      await press(tester, find.byType(DropdownButtonFormField<String>));
      await tester.tap(find.text('us-east-2').last);
      await tester.pumpAndSettle();
      await fillEnd(tester);
      await review(tester);
      await press(tester, find.byType(FilledButton).last);

      expect(find.text('Hook: Not registered'), findsOneWidget);
      expect(find.text('Back to edit'), findsOneWidget);
    });
  });

  group('sample and real data', () {
    testWidgets('a sample site with a real server promises nothing', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps()
        ..backend.dataMode = 'real'
        ..backend.register = (Map<String, Object?> request) async =>
            succeeded(request);
      await checkovFilled(tester, h);
      expect(find.text(promise), findsNothing);
      await review(tester);

      expect(find.text(promise), findsNothing);
      expect(find.text('Run simulation'), findsNothing);
      expect(find.text(conflict), findsOneWidget);
      await press(tester, find.text('Prepare entry'));
      expect(find.text('Checkov: Prepared - not in force'), findsOneWidget);
      expect(find.textContaining('Sample data'), findsNothing);
    });

    testWidgets('a real site with a sample server shows what happened', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps(sampleData: false)..backend.dataMode = 'sample';
      await checkovFilled(tester, h);
      await review(tester);

      expect(find.text('Run simulation'), findsNothing);
      expect(find.text(conflict), findsOneWidget);
      await press(tester, find.text('Prepare entry'));
      expect(
        find.text('Simulation completed. Nothing was registered.'),
        findsOneWidget,
      );
    });

    testWidgets('a real answer to a sample page is shown as real', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps()
        ..backend.register = (Map<String, Object?> request) async =>
            succeeded(request);
      await checkovFilled(tester, h);
      await review(tester);
      await press(tester, find.text('Run simulation'));

      expect(find.text('Checkov: Prepared - not in force'), findsOneWidget);
      expect(find.textContaining('Sample data'), findsNothing);
    });

    testWidgets('a server that turns real before sending asks again', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      await review(tester);
      h.backend.dataMode = 'real';
      await press(tester, find.text('Run simulation'));

      expect(h.backend.registrations, isEmpty);
      expect(find.text('Prepare entry'), findsOneWidget);
      expect(find.text(promise), findsNothing);
    });

    testWidgets('the duplicates of hooks follow the list, not the site', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps()
        ..backend.dataMode = 'real'
        ..backend.exceptions = <Object?>[
          <String, Object?>{
            'source': 'hook',
            'control_id': 'SC-AWS-TAG-001',
            'account_id': '111111111111',
            'region': 'us-east-2',
            'stack_name': 'example-stack',
            'logical_id': 'ExampleQueue',
            'expires_on': '2027-03-01',
          },
        ];
      await open(tester, h);
      await chooseControl(tester, 'SC-AWS-TAG-001');
      await fillHook(tester);
      await fillEnd(tester);
      await review(tester);

      expect(find.text('Register exception'), findsOneWidget);
    });
  });

  testWidgets('only the rules repository on github.com over https is opened', (
    WidgetTester tester,
  ) async {
    for (final (String url, bool linked) in <(String, bool)>[
      ('http://github.com/sample-org/rules', false),
      ('https://example.com/sample-org/rules', false),
      ('https://github.com.example.com/sample-org/rules', false),
      ('https://github.com/sample-org/rules', true),
    ]) {
      final Harness h = answering(
        (Map<String, Object?> request) => answer(200, <String, Object?>{
          'result': 'prepared',
          'engine': 'checkov',
          'control_id': request['control_id'],
          'entry': sentEntry,
          'repository_url': url,
        }),
      );
      await tester.pumpWidget(const SizedBox());
      await submit(tester, h, engines: <String>['Checkov']);

      expect(
        find.text('Open the rules repository'),
        linked ? findsOneWidget : findsNothing,
        reason: url,
      );
    }
  });

  group('leaving the page', () {
    testWidgets('asks only while there is data that was not sent', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await open(tester, h);
      expect(h.browser.asksBeforeLeaving, isFalse);
      await chooseControl(tester, 'SC-AWS-S3-002');
      expect(h.browser.asksBeforeLeaving, isTrue);
      await fillCheckov(tester);
      await fillEnd(tester);
      await review(tester);
      expect(h.browser.asksBeforeLeaving, isTrue);
      await press(tester, find.text('Run simulation'));
      expect(h.browser.asksBeforeLeaving, isFalse);
    });

    testWidgets('stops asking once the data is discarded', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      await press(tester, find.text('Cancel'));
      await press(tester, find.text('Discard'));

      expect(h.browser.asksBeforeLeaving, isFalse);
    });

    testWidgets('does not ask when the session takes the data', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      h.backend.refreshStatus = 400;
      h.now = h.now.add(const Duration(hours: 1));
      await tester.tap(find.widgetWithText(FilledButton, 'Review exception'));
      await tester.pump(const Duration(seconds: 1));

      expect(h.browser.left, isNotNull);
      expect(h.browser.askedWhenLeft, isFalse);
    });
  });

  group('the rules of the day', () {
    testWidgets('are read again before the review', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      await chooseDate(tester, '2026-12-25');
      nextDay(h);
      await review(tester);

      expect(find.text('Run simulation'), findsNothing);
      expect(errorOf(tester, 'Expiry date'), contains('26 Dec 2026'));
      expect(errorOf(tester, 'Expiry date'), isNot(contains('25 Dec')));
    });

    testWidgets('are read again before sending, and nothing stale leaves', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      await chooseDate(tester, '2026-12-25');
      await review(tester);
      nextDay(h);
      await press(tester, find.text('Run simulation'));

      expect(h.backend.registrations, isEmpty);
      expect(errorOf(tester, 'Expiry date'), contains('26 Dec 2026'));
    });

    testWidgets('are read again when the UTC day changes', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps()..now = DateTime.utc(2026, 12, 25, 23, 59);
      await checkovFilled(tester, h);
      nextDay(h);
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();

      expect(find.textContaining('24 Jun 2027'), findsOneWidget);
      expect(
        tester.widget<TextField>(field('Branch')).controller!.text,
        'main',
      );
    });

    testWidgets('are read again after a 400, under the field', (
      WidgetTester tester,
    ) async {
      final Harness h = answering(invalid('expires_on', 'before_first_date'));
      await checkovFilled(tester, h);
      await chooseDate(tester, '2026-12-25');
      await review(tester);
      // The day changes while the answer is on its way.
      h.backend.register = (Map<String, Object?> request) async {
        nextDay(h);
        return invalid('expires_on', 'before_first_date')(request);
      };
      await press(tester, find.text('Prepare entry'));
      await press(tester, find.text('Back to edit'));

      expect(errorOf(tester, 'Expiry date'), contains('26 Dec 2026'));
      expect(hasFocus(tester, 'Expiry date'), isTrue);
    });
  });

  for (final (String name, int status, String shown) in <(String, int, String)>[
    ('fails', 500, 'Something went wrong. Reference: ref-1234'),
    ('is refused', 403, 'You do not have access to this page'),
  ]) {
    testWidgets('nothing is sent when reading the rules $name', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps();
      await checkovFilled(tester, h);
      await review(tester);
      h.backend.exceptionsStatus = status;
      await press(tester, find.text('Run simulation'));

      expect(h.backend.registrations, isEmpty);
      expect(find.text(shown), findsOneWidget);
      expect(h.browser.asksBeforeLeaving, status != 403);
    });
  }

  testWidgets('the causes of a 400 are under their fields until changed', (
    WidgetTester tester,
  ) async {
    final Harness h = answering(invalid('branch', 'format'));
    await checkovFilled(tester, h);
    await review(tester);
    await press(tester, find.text('Prepare entry'));
    await press(tester, find.text('Back to edit'));

    expect(errorOf(tester, 'Branch'), isNotNull);
    expect(hasFocus(tester, 'Branch'), isTrue);
    expect(find.text('1 field needs attention'), findsOneWidget);
    await review(tester);
    expect(find.text('Prepare entry'), findsNothing);

    await type(tester, 'Branch', 'develop');
    expect(errorOf(tester, 'Branch'), isNull);
    await review(tester);
    expect(find.text('Prepare entry'), findsOneWidget);
  });

  testWidgets('one quick duration of the group is chosen at a time', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());

    expect(
      tester.getSemantics(find.text('1 month')),
      isSemantics(isInMutuallyExclusiveGroup: true),
    );
  });

  testWidgets('the account field is named as the account ID', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());
    await chooseControl(tester, 'SC-AWS-TAG-001');

    expect(field('Account ID'), findsOneWidget);
  });

  testWidgets('the browser is asked to keep and correct nothing', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());
    await chooseControl(tester, 'SC-AWS-SQS-001');
    await press(tester, find.widgetWithText(CheckboxListTile, 'Hook'));
    await press(tester, find.widgetWithText(CheckboxListTile, 'Checkov'));

    for (final String label in <String>[
      'Account ID',
      'Stack name',
      'Logical ID',
      'Repository',
      'Branch',
      'Resource (optional)',
      'Expiry date',
      'Reason',
    ]) {
      final TextField input = tester.widget<TextField>(field(label));
      expect(input.autofillHints, isNull, reason: label);
      expect(input.autocorrect, isFalse, reason: label);
      expect(input.enableSuggestions, isFalse, reason: label);
      expect(
        input.spellCheckConfiguration!.spellCheckEnabled,
        isFalse,
        reason: label,
      );
    }
  });
}
