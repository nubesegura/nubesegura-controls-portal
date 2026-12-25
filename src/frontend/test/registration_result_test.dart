import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/form.dart';

typedef Answer = http.Response Function(Map<String, Object?> request);

/// The real server, with [hook] or [checkov] instead of success.
Harness serving({Answer? hook, Answer? checkov}) {
  final Harness h = secOps(sampleData: false);
  h.backend.register = (Map<String, Object?> request) async =>
      (request['engine'] == 'hook' ? hook : checkov)?.call(request) ??
      succeeded(request);
  return h;
}

Answer refused(int status, String code, [Map<String, Object?>? more]) =>
    (_) => answer(status, <String, Object?>{'code': code, ...?more});

Iterable<Object?> sent(Harness h) =>
    h.backend.registrations.map((Map<String, Object?> b) => b['engine']);

/// What the clipboard receives.
List<Object?> recordClipboard(WidgetTester tester) {
  final List<Object?> copied = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (MethodCall call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<Object?, Object?>)['text']);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

const String notConfirmed =
    'We could not confirm the result. Look at the list before trying again.';
const String hookDown =
    'Hook exceptions are not available now. Nothing was registered.';

void main() {
  testWidgets('a registered hook and a prepared entry, announced and focused', (
    WidgetTester tester,
  ) async {
    final Harness h = serving();
    final List<Object?> copied = recordClipboard(tester);
    await submit(tester, h);

    expect(find.text('Hook: Registered'), findsOneWidget);
    expect(
      find.text('Valid through the end of 25 Jan 2027 (UTC)'),
      findsOneWidget,
    );
    expect(find.text('Checkov: Prepared - not in force'), findsOneWidget);
    expect(find.textContaining('Checkov: Registered'), findsNothing);
    for (final String step in <String>[
      'What remains:',
      '1. Add the entry to the exceptions file with a pull request.',
      '2. After the review and merge, publish a release.',
      '3. Update the repository that needs it to that release.',
      'If the list is empty ([]), delete the brackets and put the entry under '
          'it.',
    ]) {
      expect(find.text(step), findsOneWidget, reason: step);
    }
    expect(find.textContaining('expired entry'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(
      tester.getSemantics(find.text('Hook: Registered')),
      isSemantics(isLiveRegion: true, isHeader: true, isFocused: true),
    );

    await press(tester, find.text('Copy entry'));
    expect(copied, <Object?>[sentEntry]);
    expect(find.text('Entry copied'), findsOneWidget);

    await press(tester, find.text('Open the rules repository'));
    expect(h.browser.opened, Uri.parse(rulesRepository));
  });

  testWidgets('only an https address of the repository is opened', (
    WidgetTester tester,
  ) async {
    final Harness h = serving(
      checkov: (Map<String, Object?> request) => answer(200, <String, Object?>{
        'result': 'prepared',
        'engine': 'checkov',
        'control_id': request['control_id'],
        'entry': sentEntry,
        'repository_url': 'javascript:alert(1)',
      }),
    );
    await submit(tester, h, engines: <String>['Checkov']);

    expect(find.text('Copy entry'), findsOneWidget);
    expect(find.text('Open the rules repository'), findsNothing);
  });

  testWidgets('an expired entry of the same scope is to be replaced', (
    WidgetTester tester,
  ) async {
    final Harness h = serving()
      ..backend.exceptions = <Object?>[
        <String, Object?>{
          'source': 'checkov',
          'control_id': 'SC-AWS-SQS-001',
          'repo': 'sample-org/sample-repository',
          'branch': 'main',
          'resource': 'AWS::SQS::Queue.ExampleQueue',
          'expires_on': '2026-12-01',
        },
      ];
    await submit(tester, h, engines: <String>['Checkov']);

    expect(
      find.text(
        'An expired entry exists for the same scope. Replace it with this one.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a simulation shows no entry and no result of the engines', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps();
    // Whatever else the answer carries.
    h.backend.register = (Map<String, Object?> request) async =>
        answer(200, <String, Object?>{
          'result': 'simulated',
          'engine': request['engine'],
          'control_id': request['control_id'],
          'entry': sentEntry,
          'repository_url': rulesRepository,
        });
    await submit(tester, h);

    expect(
      find.text('Simulation completed. Nothing was registered.'),
      findsOneWidget,
    );
    for (final String text in <String>[
      'SC-AWS-SQS-001',
      'sample-org/sample-repository',
      '111111111111',
      'example-stack',
      '25 Jan 2027',
    ]) {
      expect(find.textContaining(text), findsWidgets, reason: text);
    }
    expect(find.text('Copy entry'), findsNothing);
    expect(find.textContaining('repo:'), findsNothing);
    expect(find.textContaining('Prepared'), findsNothing);
    expect(find.textContaining(': Registered'), findsNothing);
    expect(find.textContaining('What remains'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Go to exceptions'), findsOne);
  });

  testWidgets('a failed part is named and only it is sent again', (
    WidgetTester tester,
  ) async {
    bool down = true;
    final Completer<void> gate = Completer<void>();
    final Harness h = serving(
      hook: (Map<String, Object?> request) =>
          down ? refused(503, 'unavailable')(request) : succeeded(request),
    );
    await submit(tester, h);

    expect(find.text('Hook: Not registered'), findsOneWidget);
    expect(find.text(hookDown), findsOneWidget);
    expect(find.text('Checkov: Prepared - not in force'), findsOneWidget);

    down = false;
    final Future<http.Response> Function(Map<String, Object?>) server =
        h.backend.register!;
    h.backend.register = (Map<String, Object?> request) async {
      await gate.future;
      return server(request);
    };
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.tap(find.text('Registering…'), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(sent(h), <String>['hook', 'checkov', 'hook']);
    final List<Map<String, Object?>> bodies = h.backend.registrations.toList();
    expect(bodies.last, bodies.first);
    expect(find.text('Hook: Registered'), findsOneWidget);
    expect(find.text('Checkov: Prepared - not in force'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Hook: Registered')),
      isSemantics(isFocused: true),
    );
  });

  for (final (String name, Answer lost) in <(String, Answer)>[
    ('the table did not answer', refused(502, 'not_confirmed')),
    ('the function failed', refused(500, 'error')),
    ('the answer is lost', (_) => throw http.ClientException('offline')),
  ]) {
    testWidgets('a hook is not confirmed when $name, and can be retried', (
      WidgetTester tester,
    ) async {
      final Harness h = serving(hook: lost);
      await submit(tester, h, engines: <String>['Hook']);

      expect(find.text('Hook: Not confirmed'), findsOneWidget);
      expect(find.text(notConfirmed), findsOneWidget);
      expect(find.textContaining('Nothing was registered'), findsNothing);
      expect(find.textContaining(': Registered'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Go to exceptions'), findsOne);

      await press(tester, find.text('Try again'));
      expect(sent(h), <String>['hook', 'hook']);
    });
  }

  testWidgets('a lost answer of Checkov is not prepared', (
    WidgetTester tester,
  ) async {
    final Harness h = serving(checkov: refused(500, 'error'));
    await submit(tester, h, engines: <String>['Checkov']);

    expect(find.text('Checkov: Not prepared'), findsOneWidget);
    expect(
      find.text('Something went wrong. Reference: ref-1234'),
      findsOneWidget,
    );
    expect(find.textContaining('Nothing was'), findsNothing);
    expect(find.text('Copy entry'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  for (final (String name, Answer refusal, String message, bool again)
      in <(String, Answer, String, bool)>[
        (
          'duplicate',
          refused(409, 'duplicate', <String, Object?>{
            'expires_on': '2027-03-01',
          }),
          'An active exception already exists. It expires on 1 Mar 2027.',
          false,
        ),
        (
          'duplicate with a date that cannot be read',
          refused(409, 'duplicate', <String, Object?>{'expires_on': 'soon'}),
          'Something went wrong. Reference: ref-1234',
          false,
        ),
        (
          'too many requests',
          (_) => answer(429, <String, Object?>{'message': 'Too Many Requests'}),
          'Too many requests. Try again in a moment.',
          true,
        ),
        (
          'stopped at the edge',
          refused(411, ''),
          'Something went wrong. Reference: ref-1234',
          false,
        ),
      ]) {
    testWidgets('a hook refused: $name', (WidgetTester tester) async {
      await submit(tester, serving(hook: refusal), engines: <String>['Hook']);

      expect(find.text('Hook: Not registered'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Try again'), again ? findsOneWidget : findsNothing);
      expect(find.text('Back to edit'), findsNothing);
    });
  }

  testWidgets('Checkov not available says nothing was prepared', (
    WidgetTester tester,
  ) async {
    final Harness h = serving(checkov: refused(503, 'unavailable'));
    await submit(tester, h, engines: <String>['Checkov']);

    expect(
      find.text(
        'Checkov exceptions are not available now. Nothing was prepared.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a 400 shows the cause by field and goes back to the values', (
    WidgetTester tester,
  ) async {
    final Harness h = serving(
      hook: refused(400, 'invalid_request', <String, Object?>{
        'errors': <Object?>[
          <String, String>{'field': 'expires_on', 'problem': 'after_last_date'},
          <String, String>{'field': 'control_id', 'problem': 'not_in_catalog'},
          <String, String>{'field': 'logical_id', 'problem': 'not_allowed'},
          <String, String>{'field': 'unheard', 'problem': 'unheard'},
        ],
      }),
    );
    await submit(tester, h, engines: <String>['Hook']);

    expect(find.text('Hook: Not registered'), findsOneWidget);
    for (final String cause in <String>[
      'Expiry date: Choose a date from 25 Dec 2026 to 23 Jun 2027',
      'Control: Choose a control from the list',
      'Logical ID: This control covers the whole stack. It takes no logical ID',
    ]) {
      expect(find.text(cause), findsOneWidget, reason: cause);
    }
    expect(find.textContaining('unheard'), findsNothing);
    expect(find.text('Try again'), findsNothing);

    await press(tester, find.text('Back to edit'));
    expect(
      tester.widget<TextField>(field('Account ID')).controller!.text,
      '111111111111',
    );
  });

  testWidgets('a 400 beside a success does not go back', (
    WidgetTester tester,
  ) async {
    final Harness h = serving(
      hook: refused(400, 'invalid_request', <String, Object?>{
        'errors': <Object?>[],
      }),
    );
    await submit(tester, h);

    expect(
      find.text('Something went wrong. Reference: ref-1234'),
      findsOneWidget,
    );
    expect(find.text('Back to edit'), findsNothing);
  });

  testWidgets('no access for one part keeps the part that succeeded', (
    WidgetTester tester,
  ) async {
    await submit(tester, serving(checkov: refused(403, 'forbidden')));

    expect(find.text('Hook: Registered'), findsOneWidget);
    expect(find.text('Checkov: Not prepared'), findsOneWidget);
    expect(find.text('You do not have access to this page'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('no access at a retry shows the page without access', (
    WidgetTester tester,
  ) async {
    int calls = 0;
    final Harness h = serving(
      hook: (Map<String, Object?> request) => calls++ == 0
          ? refused(503, 'unavailable')(request)
          : refused(403, 'forbidden')(request),
    );
    await submit(tester, h, engines: <String>['Hook']);
    await press(tester, find.text('Try again'));

    expect(find.text('You do not have access to this page'), findsOneWidget);
    expect(find.textContaining('111111111111'), findsNothing);
  });

  testWidgets('Register another opens an empty form', (
    WidgetTester tester,
  ) async {
    final Harness h = serving();
    await submit(tester, h, size: phone);
    await press(tester, find.text('Register another'));

    expect(field('Control'), findsOneWidget);
    expect(tester.widget<TextField>(field('Reason')).controller!.text, isEmpty);
    expect(sent(h), <String>['hook', 'checkov']);
  });

  testWidgets('the result fits at 200 % on a narrow phone', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await submit(
      tester,
      serving(hook: refused(502, 'not_confirmed')),
      size: const Size(360, 640),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('the list and the detail say when a Checkov entry is in force', (
    WidgetTester tester,
  ) async {
    const String note =
        'In force only after a release, in repositories that use it';
    final Harness h = secOps();
    h.backend.exceptions = <Object?>[
      <String, Object?>{
        'source': 'checkov',
        'control_id': 'SC-AWS-S3-002',
        'expires_on': '2027-03-01',
      },
      <String, Object?>{
        'source': 'hook',
        'control_id': 'SC-AWS-TAG-001',
        'expires_on': '2027-03-01',
      },
    ];
    await open(tester, h, path: '/exceptions');
    expect(find.text(note), findsOneWidget);

    await tester.tap(find.text('SC-AWS-S3-002'));
    await tester.pumpAndSettle();
    expect(find.text(note), findsNWidgets(2));
  });
}
