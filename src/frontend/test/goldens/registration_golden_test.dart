@Tags(<String>['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';
import '../support/form.dart';
import '../support/several.dart';

Future<void> _bothEngines(WidgetTester tester) async {
  await chooseControl(tester, 'SC-AWS-SQS-001');
  await press(tester, find.widgetWithText(CheckboxListTile, 'Hook'));
  await press(tester, find.widgetWithText(CheckboxListTile, 'Checkov'));
}

/// Takes the focus out and shows the top of the page.
Future<void> _rest(WidgetTester tester, {bool top = true}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  if (top && find.byType(SingleChildScrollView).evaluate().isNotEmpty) {
    final ScrollableState scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scrollable.position.jumpTo(0);
  }
  await tester.pumpAndSettle();
}

/// Shows the [target] in the middle of the window.
Future<void> _show(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await _rest(tester, top: false);
}

/// Each screen, by the steps that lead to it.
final Map<String, Future<void> Function(WidgetTester)> _screens =
    <String, Future<void> Function(WidgetTester)>{
      'registration_empty': (WidgetTester tester) => _rest(tester),
      'registration_hook_month': (WidgetTester tester) async {
        await chooseControl(tester, 'SC-AWS-LAMBDA-002');
        await fillHook(tester);
        await press(tester, find.text('1 month'));
        // The dates are under the scope: show them.
        await tester.ensureVisible(field('Reason'));
        await _rest(tester, top: false);
      },
      'registration_both': (WidgetTester tester) async {
        await _bothEngines(tester);
        await _rest(tester);
      },
      'registration_errors': (WidgetTester tester) async {
        await chooseControl(tester, 'SC-AWS-LAMBDA-002');
        await type(tester, 'Stack name', 'example-*');
        await review(tester);
        await _rest(tester);
      },
      'registration_review_both': (WidgetTester tester) async {
        await _bothEngines(tester);
        await fillHook(tester);
        await fillCheckov(tester, branch: '*', resource: '');
        await fillEnd(tester);
        await review(tester);
        await _rest(tester);
      },
      'registration_accounts': (WidgetTester tester) async {
        await severalFilled(tester);
        await _show(tester, find.textContaining('(max 10)'));
      },
      'registration_over_maximum': (WidgetTester tester) async {
        await chooseControl(tester, 'SC-AWS-LAMBDA-002');
        for (int i = 1; i <= 6; i++) {
          await addAccount(tester, account(i));
        }
        await pressRegion(tester, 'us-east-1');
        await pressRegion(tester, 'us-east-2');
        await review(tester);
        await _show(tester, find.textContaining('(max 10)'));
      },
      'registration_review_several': (WidgetTester tester) async {
        await severalFilled(tester);
        await review(tester);
        await _rest(tester);
      },
      'registration_simulation_several': (WidgetTester tester) async {
        await severalFilled(tester);
        await review(tester);
        await press(tester, find.text('Run simulation'));
        await _rest(tester);
      },
      'registration_simulation': (WidgetTester tester) async {
        await chooseControl(tester, 'SC-AWS-S3-002');
        await fillCheckov(tester);
        await fillEnd(tester);
        await review(tester);
        await press(tester, find.text('Run simulation'));
        await _rest(tester);
      },
    };

/// The results of the real server: each with the answer of the hook.
final Map<String, bool> _results = <String, bool>{
  'registration_result_both': true,
  'registration_result_hook_failed': false,
};

void main() {
  const Map<String, Size> devices = <String, Size>{'phone': phone, 'web': web};

  for (final MapEntry<String, Size> device in devices.entries) {
    for (final ThemeMode mode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      final String suffix = '${device.key}_${mode.name}';
      for (final MapEntry<String, Future<void> Function(WidgetTester)> screen
          in _screens.entries) {
        final String name = '${screen.key}_$suffix';
        testWidgets(name, (WidgetTester tester) async {
          await open(tester, secOps(), size: device.value, mode: mode);
          await screen.value(tester);

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('images/$name.png'),
          );
        });
      }

      for (final MapEntry<String, bool> result in _results.entries) {
        final String name = '${result.key}_$suffix';
        testWidgets(name, (WidgetTester tester) async {
          final Harness h = secOps(sampleData: false);
          h.backend.register = (Map<String, Object?> request) async =>
              request['engine'] == 'hook' && !result.value
              ? answer(503, <String, Object?>{'code': 'unavailable'})
              : succeeded(request);
          await submit(tester, h, size: device.value, mode: mode);
          await _rest(tester);

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('images/$name.png'),
          );
        });
      }

      testWidgets('registration_result_mixed_$suffix', (
        WidgetTester tester,
      ) async {
        int calls = 0;
        final Harness h = secOps(sampleData: false);
        h.backend.register = (Map<String, Object?> request) async =>
            switch (++calls) {
              2 => answer(409, <String, Object?>{
                'code': 'duplicate',
                'expires_on': '2027-01-25',
              }),
              3 => answer(500, <String, Object?>{'code': 'error'}),
              _ => succeeded(request),
            };
        await severalToReview(tester, h, size: device.value, mode: mode);
        await press(tester, find.text('Register 4 exceptions'));
        await _rest(tester);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('images/registration_result_mixed_$suffix.png'),
        );
      });

      testWidgets('exceptions_new_$suffix', (WidgetTester tester) async {
        final Harness h = secOps()..backend.controls = sampleControls();
        h.backend.exceptions = sampleExceptions(h.now);
        await open(
          tester,
          h,
          path: '/exceptions',
          size: device.value,
          mode: mode,
        );

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('images/exceptions_new_$suffix.png'),
        );
      });
    }
  }

  testWidgets('the form on a phone with text at 200 %', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, secOps(), size: phone, mode: ThemeMode.light);
    await chooseControl(tester, 'SC-AWS-S3-002');
    await _rest(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/registration_form_phone_large_text.png'),
    );
  });

  testWidgets('several accounts on a phone with text at 200 %', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, secOps(), size: phone, mode: ThemeMode.light);
    await severalFilled(tester);
    await _show(tester, find.byTooltip('Remove account ${account(1)}'));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/registration_accounts_phone_large_text.png'),
    );
  });
}
