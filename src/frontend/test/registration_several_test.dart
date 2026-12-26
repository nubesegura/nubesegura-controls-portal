/// Several accounts and Regions in one submission.
library;

import 'dart:async';

import 'package:controls_portal/api/registration.dart';
import 'package:controls_portal/api/registration_form.dart';
import 'package:controls_portal/api/registration_outcome.dart';
import 'package:controls_portal/session/return_address.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/form.dart';
import 'support/several.dart';

/// The third request of a submission of three combinations and Checkov gets
/// [second] as the answer of the second one.
Future<(Harness, RegistrationForm)> sentWith(
  http.Response Function(Map<String, Object?>) second,
) async {
  int calls = 0;
  final (Harness h, RegistrationForm form) = await severalForm(
    accounts: 3,
    checkov: true,
  );
  h.backend.register = (Map<String, Object?> request) async =>
      ++calls == 2 ? second(request) : succeeded(request);
  await form.confirm();
  return (h, form);
}

http.Response Function(Map<String, Object?>) refused(int status, String code) =>
    (_) => answer(status, <String, Object?>{'code': code});

void main() {
  group('the limit', () {
    test('10 combinations pass and 11 do not', () async {
      for (final (int accounts, List<String> regions, bool passes)
          in <(int, List<String>, bool)>[
            (5, <String>['us-east-1', 'us-east-2'], true),
            (10, <String>['us-east-2'], true),
            (11, <String>['us-east-2'], false),
            (4, <String>['us-east-1', 'us-east-2', 'us-west-2'], false),
          ]) {
        final (_, RegistrationForm form) = await severalForm(
          accounts: accounts,
          regions: regions,
          review: false,
        );

        expect(await form.review(), passes, reason: '$accounts $regions');
        expect(form.tooManyCombinations, !passes);
      }
    });

    test('the Checkov entry is not a combination', () async {
      final (_, RegistrationForm form) = await severalForm(
        accounts: 10,
        checkov: true,
      );

      expect(form.parts, hasLength(11));
      expect(form.parts.last.engine, Engine.checkov);
    });
  });

  test('an account is added once and a change of control keeps the Regions it '
      'has', () async {
    final (_, RegistrationForm form) = await severalForm(
      accounts: 1,
      regions: <String>['us-east-2', 'us-west-2'],
      review: false,
    );

    form.set(Field.accountId, account(1));
    expect(form.addAccount(), isFalse);
    expect(form.repeatedAccount, isTrue);
    expect(form.accounts, <String>[account(1)]);
    expect(await form.review(), isFalse);

    form.selectControl(null);
    form.selectControl('SC-AWS-TAG-001');
    expect(form.regions, <String>['us-east-2']);
    expect(form.accounts, <String>[account(1)]);
    form.selectControl('SC-AWS-S3-002');
    expect(form.accounts, isEmpty);
  });

  test(
    'one request at a time, the combinations first and Checkov last',
    () async {
      final (Harness h, RegistrationForm form) = await severalForm(
        accounts: 2,
        checkov: true,
      );
      int flying = 0;
      int most = 0;
      h.backend.register = (Map<String, Object?> request) async {
        most = ++flying > most ? flying : most;
        await Future<void>.delayed(Duration.zero);
        flying--;
        return succeeded(request);
      };

      await form.confirm();

      expect(most, 1);
      expect(sentAccounts(h), <Object?>[account(1), account(2), 'checkov']);
    },
  );

  for (final (String name, http.Response Function(Map<String, Object?>) second)
      in <(String, http.Response Function(Map<String, Object?>))>[
        ('registered', succeeded),
        ('duplicate', refused(409, 'duplicate')),
        ('not valid', refused(400, 'invalid_request')),
      ]) {
    test('after "$name" the rest is sent', () async {
      final (Harness h, _) = await sentWith(second);

      expect(sentAccounts(h), <Object?>[
        account(1),
        account(2),
        account(3),
        'checkov',
      ]);
    });
  }

  for (final (String name, http.Response Function(Map<String, Object?>) second)
      in <(String, http.Response Function(Map<String, Object?>))>[
        ('unavailable', refused(503, 'unavailable')),
        (
          'too many requests',
          (_) => answer(429, <String, Object?>{'message': 'x'}),
        ),
        ('too large', refused(413, '')),
        ('stopped at the edge', refused(404, '')),
        ('not confirmed', refused(500, 'error')),
      ]) {
    test('after "$name" no more combinations are sent', () async {
      final (Harness h, RegistrationForm form) = await sentWith(second);

      expect(sentAccounts(h), <Object?>[account(1), account(2), 'checkov']);
      expect(form.outcomes.values.elementAt(2), isNull);
    });
  }

  test(
    'a loss of access also stops the Checkov entry and offers no new try',
    () async {
      final (Harness h, RegistrationForm form) = await sentWith(
        refused(403, 'forbidden'),
      );

      expect(sentAccounts(h), <Object?>[account(1), account(2)]);
      expect(form.denied, isFalse);
      expect(form.outcomes.values.skip(2), <Object?>[null, null]);
      expect(form.retryable, isEmpty);
    },
  );

  test('a retry sends only what is missing, with the same values', () async {
    final (Harness h, RegistrationForm form) = await severalForm(
      accounts: 4,
      checkov: true,
    );
    int calls = 0;
    h.backend.register = (Map<String, Object?> request) async =>
        switch (++calls) {
          2 => refused(409, 'duplicate')(request),
          3 => refused(503, 'unavailable')(request),
          _ => succeeded(request),
        };
    await form.confirm();
    final List<Map<String, Object?>> first = h.backend.registrations.toList();

    await form.retry();

    final List<Map<String, Object?>> again = h.backend.registrations
        .skip(first.length)
        .toList();
    expect(sentAccounts(h).skip(first.length), <Object?>[
      account(3),
      account(4),
    ]);
    expect(again.first, first[2]);
    expect(
      form.outcomes.values.whereType<RegistrationAccepted>(),
      hasLength(4),
    );
    expect(form.retryable, isEmpty);
  });

  test(
    'a part that was not confirmed stays so when a retry stops before it',
    () async {
      final (Harness h, RegistrationForm form) = await severalForm(accounts: 2);
      h.backend.register = (Map<String, Object?> request) async =>
          refused(500, 'error')(request);
      await form.confirm();
      await form.retry();
      expect(form.outcomes.values.first, isA<RegistrationUnconfirmed>());
      expect(form.outcomes.values.last, isNull);
      expect(form.retryable, hasLength(2));
      expect(form.canFix, isFalse);
    },
  );

  test('in sample mode a known duplicate is marked and not sent', () async {
    final (Harness h, RegistrationForm form) = await severalForm(
      accounts: 2,
      sample: true,
      duplicates: 1,
    );
    await form.confirm();

    expect(sentAccounts(h), <Object?>[account(2)]);
    expect(form.skipped(form.outcomes.keys.first), isTrue);
    expect(form.outcomes.values.first, isA<RegistrationRefused>());
  });

  test('with every combination a duplicate there is no review', () async {
    final (_, RegistrationForm form) = await severalForm(
      accounts: 2,
      sample: true,
      duplicates: 2,
      review: false,
    );

    expect(await form.review(), isFalse);
    expect(form.onlyDuplicates, isTrue);
  });

  test('a session lost at the third request sends nothing else and returns to '
      'the list', () async {
    final (Harness h, RegistrationForm form) = await severalForm(
      accounts: 4,
      checkov: true,
    );
    h.browser.location = Uri.parse('$site/#$registrationPath');
    int calls = 0;
    h.backend.register = (Map<String, Object?> request) async {
      if (++calls == 2) {
        h.backend.refreshStatus = 400;
        h.now = h.now.add(const Duration(hours: 1));
      }
      return succeeded(request);
    };

    await form.confirm();

    expect(sentAccounts(h), <Object?>[account(1), account(2)]);
    expect(h.browser.pending, contains('"return":"$exceptionsPath"'));
    expect(h.session.returnWhileSending, isNull);
  });

  testWidgets('after signing in again the list is open, and the page asked to '
      'stay during a retry', (WidgetTester tester) async {
    final Completer<void> gate = Completer<void>();
    final Harness h = secOps(sampleData: false);
    h.backend.register = (Map<String, Object?> request) async =>
        refused(503, 'unavailable')(request);
    await submit(tester, h, engines: <String>['Hook']);
    expect(h.browser.asksBeforeLeaving, isFalse);

    h.backend.register = (Map<String, Object?> request) async {
      await gate.future;
      return http.Response('', 401);
    };
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(h.browser.asksBeforeLeaving, isTrue);

    h.backend.refreshStatus = 400;
    h.now = h.now.add(const Duration(minutes: 1));
    gate.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(h.browser.askedWhenLeft, isFalse);

    h.backend.refreshStatus = 200;
    await h.completeLogin();
    await tester.pumpAndSettle();
    expect(find.text('There are no active exceptions'), findsOneWidget);
  });

  test('a second new try while one is on its way sends nothing', () async {
    final (Harness h, RegistrationForm form) = await severalForm(accounts: 2);
    h.backend.register = (Map<String, Object?> request) async =>
        refused(503, 'unavailable')(request);
    await form.confirm();
    final Completer<void> gate = Completer<void>();
    h.backend.register = (Map<String, Object?> request) async {
      await gate.future;
      return succeeded(request);
    };

    final Future<void> first = form.retry();
    await pumpEventQueue();
    final Future<void> second = form.retry();
    await pumpEventQueue();

    expect(h.backend.registrations, hasLength(2));
    gate.complete();
    await Future.wait(<Future<void>>[first, second]);
    expect(h.backend.registrations, hasLength(3));
  });

  test('a duplicate that appears after the review stops the sending', () async {
    final (Harness h, RegistrationForm form) = await severalForm(
      accounts: 2,
      sample: true,
    );
    h.backend.exceptions = <Object?>[duplicateEntry(account(1), 'us-east-2')];

    await form.confirm();

    expect(h.backend.registrations, isEmpty);
    expect(form.step, FormStep.review);
  });

  for (final (String name, bool rejected) in <(String, bool)>[
    ('a new token is rejected', true),
    ('the user signs out in another tab', false),
  ]) {
    test('when $name while sending, the next login opens the list', () async {
      final (Harness h, RegistrationForm form) = await severalForm(accounts: 2);
      h.browser.location = Uri.parse('$site/#$registrationPath');
      h.now = h.now.add(const Duration(minutes: 1));
      h.backend.register = (Map<String, Object?> request) async {
        if (rejected) return http.Response('', 401);
        h.browser.elsewhere!();
        return succeeded(request);
      };

      await form.confirm();
      h.session.signIn();

      expect(sentAccounts(h).toSet(), <Object?>{account(1)});
      expect(h.browser.pending, contains('"return":"$exceptionsPath"'));
    });
  }

  test('a Region the new control lacks is removed, not only hidden', () async {
    final (_, RegistrationForm form) = await severalForm(
      accounts: 1,
      regions: <String>['us-east-2', 'us-west-2'],
      review: false,
    );

    form
      ..selectControl('SC-AWS-TAG-001')
      ..selectControl('SC-AWS-LAMBDA-002');

    expect(form.regions, <String>['us-east-2']);
  });

  group('on screen', () {
    testWidgets('a duplicate of Checkov alone leaves the hooks to be sent', (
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
            'expires_on': '2027-03-01',
          },
        ];
      await severalToReview(tester, h, checkov: true);
      await press(tester, find.text('Register 4 exceptions'));

      expect(
        h.backend.registrations.map((Map<String, Object?> b) => b['engine']),
        <String>['hook', 'hook', 'hook', 'hook'],
      );
      expect(find.text('Checkov: Not prepared'), findsOneWidget);
      expect(
        find.text(
          'An active exception already exists. It expires on 1 Mar 2027.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the summary is success only with the Checkov entry, and a '
        'failed one is announced', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      bool down = true;
      final Harness h = serving();
      h.backend.register = (Map<String, Object?> request) async =>
          down && request['engine'] == 'checkov'
          ? refused(503, 'unavailable')(request)
          : succeeded(request);
      await severalToReview(tester, h, checkov: true);
      await press(tester, find.text('Register 4 and prepare entry'));

      final Finder summary = find.text('4 of 4 registered');
      expect(find.byIcon(Icons.check_circle_outline), findsNWidgets(4));
      expect(find.byIcon(Icons.warning_amber), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Checkov: Not prepared')),
        isSemantics(isLiveRegion: true, isHeader: true, isFocused: false),
      );
      expect(tester.getSemantics(summary), isSemantics(isFocused: true));

      down = false;
      await press(tester, find.text('Try again'));

      // The summary and the four lines; the other warning is the entry's.
      expect(find.byIcon(Icons.check_circle_outline), findsNWidgets(5));
      expect(
        tester.getSemantics(find.text('Checkov: Prepared - not in force')),
        isSemantics(isLiveRegion: false, isHeader: true, isFocused: false),
      );
      expect(
        tester.getSemantics(summary),
        isSemantics(isLiveRegion: true, isFocused: true),
      );
      semantics.dispose();
    });

    testWidgets('a part in doubt is left out of the total', (
      WidgetTester tester,
    ) async {
      int calls = 0;
      final Harness h = serving();
      h.backend.register = (Map<String, Object?> request) async => ++calls == 1
          ? refused(500, 'error')(request)
          : accepted(request, 'simulated');
      await severalToReview(tester, h);
      await press(tester, find.text('Register 4 exceptions'));
      await press(tester, find.text('Try again (4)'));

      expect(
        find.text('3 of 4 simulated. Nothing was registered.'),
        findsOneWidget,
      );
    });

    testWidgets('the total is announced, also when the last account leaves', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await open(tester, secOps());
      await chooseControl(tester, 'SC-AWS-LAMBDA-002');
      await addAccount(tester, account(1));
      expect(find.textContaining('(max 10)'), findsNothing);

      await pressRegion(tester, 'us-east-2');
      await press(tester, find.byTooltip('Remove account ${account(1)}'));

      expect(
        tester.getSemantics(
          find.text('0 accounts x 1 Region = 0 exceptions (max 10)'),
        ),
        isSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('the list cannot be opened while a new try runs', (
      WidgetTester tester,
    ) async {
      final Completer<void> gate = Completer<void>();
      final Harness h = serving();
      h.backend.register = (Map<String, Object?> request) async =>
          refused(503, 'unavailable')(request);
      await submit(tester, h, engines: <String>['Hook']);
      h.backend.register = (Map<String, Object?> request) async {
        await gate.future;
        return succeeded(request);
      };
      final Finder toList = find.widgetWithText(
        FilledButton,
        'Go to exceptions',
      );

      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(tester.widget<FilledButton>(toList).onPressed, isNull);

      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(toList).onPressed, isNotNull);
    });

    testWidgets('accounts are added with Enter and Add, once each', (
      WidgetTester tester,
    ) async {
      await open(tester, secOps());
      await chooseControl(tester, 'SC-AWS-LAMBDA-002');
      await type(tester, 'Account ID', account(1));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove account ${account(1)}'), findsOneWidget);
      expect(
        tester.widget<TextField>(field('Account ID')).focusNode!.hasFocus,
        isTrue,
      );

      await addAccount(tester, account(1));
      expect(find.text('This account is already in the list'), findsOneWidget);
      await addAccount(tester, '123');
      expect(find.text('Enter the 12 digits of the account'), findsOneWidget);
      await addAccount(tester, account(2));
      expect(find.byTooltip('Remove account ${account(2)}'), findsOneWidget);
    });

    testWidgets('over the maximum shows the calculation and no review', (
      WidgetTester tester,
    ) async {
      await open(tester, secOps());
      await chooseControl(tester, 'SC-AWS-LAMBDA-002');
      for (int i = 1; i <= 6; i++) {
        await addAccount(tester, account(i));
      }
      await pressRegion(tester, 'us-east-1');
      await pressRegion(tester, 'us-east-2');
      await type(tester, 'Stack name', 'example-stack');
      await type(tester, 'Logical ID', 'ExampleFunction');
      await fillEnd(tester);
      await review(tester);

      expect(
        find.text('6 accounts x 2 Regions = 12 exceptions (max 10)'),
        findsOneWidget,
      );
      expect(find.text('1 field needs attention'), findsOneWidget);
      expect(find.text('Run simulation'), findsNothing);
    });

    testWidgets('a single account and Region look as before', (
      WidgetTester tester,
    ) async {
      final Harness h = serving();
      await submit(tester, h, engines: <String>['Hook']);

      expect(find.text('Hook: Registered'), findsOneWidget);
      expect(find.textContaining(' of 1 '), findsNothing);
      expect(find.textContaining('(max'), findsNothing);
    });

    testWidgets('the review has one line per combination and the result one '
        'state each, with progress and one retry', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final Completer<void> gate = Completer<void>();
      final Harness h = serving();
      int calls = 0;
      h.backend.register = (Map<String, Object?> request) async {
        calls++;
        if (calls == 2) await gate.future;
        return switch (calls) {
          2 => answer(409, <String, Object?>{
            'code': 'duplicate',
            'expires_on': '2027-01-25',
          }),
          3 => refused(500, 'error')(request),
          _ => succeeded(request),
        };
      };
      await severalToReview(tester, h, checkov: true);

      for (final String line in <String>[
        '4 exceptions will be registered',
        '1. ${account(1)}  us-east-1',
        '4. ${account(2)}  us-east-2',
      ]) {
        expect(find.text(line), findsOneWidget, reason: line);
      }
      await tester.ensureVisible(find.text('Register 4 and prepare entry'));
      await tester.tap(find.text('Register 4 and prepare entry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Registering 2 of 4…'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('1 of 4 registered')),
        isSemantics(isLiveRegion: true, isHeader: true, isFocused: true),
      );
      for (final String state in <String>[
        '${account(1)}  us-east-1  Registered',
        '${account(1)}  us-east-2  Not registered',
        '${account(2)}  us-east-1  Not confirmed',
        '${account(2)}  us-east-2  Not sent',
        'Checkov: Prepared - not in force',
        'An active exception already exists. It expires on 25 Jan 2027.',
        'Try again (2)',
      ]) {
        expect(find.text(state), findsOneWidget, reason: state);
      }
      expect(
        tester.getSemantics(find.text('${account(2)}  us-east-2  Not sent')),
        isSemantics(isLiveRegion: false),
      );

      await press(tester, find.text('Try again (2)'));
      expect(find.text('3 of 4 registered'), findsOneWidget);
      expect(find.textContaining('Try again'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a simulation never says Registered', (
      WidgetTester tester,
    ) async {
      final Harness h = secOps()
        ..backend.exceptions = <Object?>[
          duplicateEntry(account(1), 'us-east-1'),
        ];
      await severalToReview(tester, h);
      expect(
        find.text(
          'Already has an active exception until 1 Mar 2027. It will not be '
          'sent',
        ),
        findsOneWidget,
      );
      expect(find.text('4 exceptions'), findsOneWidget);
      await press(tester, find.text('Run simulation'));

      expect(
        find.text('Simulation completed. Nothing was registered.'),
        findsOneWidget,
      );
      expect(find.text('4. ${account(2)}  us-east-2'), findsOneWidget);
      expect(
        find.text(
          'An active exception already exists. It expires on 1 Mar 2027.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Registered'), findsNothing);
      expect(h.backend.registrations, hasLength(3));
    });

    testWidgets('a simulation that stops says what was simulated', (
      WidgetTester tester,
    ) async {
      int calls = 0;
      final Harness h = secOps();
      h.backend.register = (Map<String, Object?> request) async => ++calls == 1
          ? accepted(request, 'simulated')
          : refused(503, 'unavailable')(request);
      await severalToReview(tester, h);
      await press(tester, find.text('Run simulation'));

      expect(
        find.text('1 of 4 simulated. Nothing was registered.'),
        findsOneWidget,
      );
      expect(find.text('Try again (3)'), findsOneWidget);
      expect(find.textContaining('Registered'), findsNothing);
    });

    testWidgets(
      'accounts and Regions work with the keyboard only, with names',
      (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await open(tester, secOps());
        await chooseControl(tester, 'SC-AWS-LAMBDA-002');

        Future<void> key(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
        }

        Finder remove(int i) => find.byTooltip('Remove account ${account(i)}');
        bool focused(Finder target) =>
            FocusManager.instance.primaryFocus?.context != null &&
            find
                .descendant(
                  of: target,
                  matching: find.byElementPredicate(
                    (Element e) =>
                        e == FocusManager.instance.primaryFocus!.context,
                  ),
                  matchRoot: true,
                )
                .evaluate()
                .isNotEmpty;
        Future<void> tabTo(Finder target) async {
          for (int i = 0; i < 40 && !focused(target); i++) {
            await key(LogicalKeyboardKey.tab);
          }
          expect(focused(target), isTrue, reason: '$target');
        }

        await tabTo(field('Account ID'));
        for (final int i in <int>[1, 2]) {
          tester.testTextInput.enterText(account(i));
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
        }
        final Finder first = find.ancestor(
          of: remove(1),
          matching: find.byType(IconButton),
        );
        expect(tester.getSize(first).height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(first),
          isSemantics(tooltip: 'Remove account ${account(1)}', isButton: true),
        );
        await tabTo(first);
        await key(LogicalKeyboardKey.enter);
        expect(remove(1), findsNothing);
        final Finder second = find.ancestor(
          of: remove(2),
          matching: find.byType(IconButton),
        );
        expect(focused(second), isTrue);
        await key(LogicalKeyboardKey.enter);
        expect(focused(field('Account ID')), isTrue);

        await tabTo(find.widgetWithText(CheckboxListTile, 'us-east-2'));
        await key(LogicalKeyboardKey.space);
        expect(
          tester
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, 'us-east-2'),
              )
              .value,
          isTrue,
        );
        expect(find.bySemanticsLabel('Regions'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets('several accounts fit at 200 % on a narrow phone', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      int calls = 0;
      final Harness h = serving();
      h.backend.register = (Map<String, Object?> request) async =>
          ++calls == 2 ? refused(500, 'error')(request) : succeeded(request);
      await severalToReview(tester, h, size: const Size(360, 640));
      expect(tester.takeException(), isNull);
      await press(tester, find.text('Register 4 exceptions'));

      expect(tester.takeException(), isNull);
    });
  });
}
