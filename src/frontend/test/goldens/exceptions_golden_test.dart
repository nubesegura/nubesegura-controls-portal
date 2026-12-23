@Tags(<String>['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';

void main() {
  const Map<String, Size> devices = <String, Size>{
    'phone': Size(412, 915),
    'web': Size(1280, 800),
  };

  testWidgets('exceptions on a phone with text at 200 %', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = devices['phone']!;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Harness h = Harness()
      ..backend.canViewExceptions = true
      ..backend.controls = sampleControls()
      ..backend.leftOut = 0;
    h.backend.exceptions = sampleExceptions(h.now);
    await h.signedIn('/exceptions');
    await tester.pumpWidget(h.app(ThemeMode.light));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/exceptions_data_phone_large_text.png'),
    );
  });

  for (final MapEntry<String, Size> device in devices.entries) {
    for (final ThemeMode mode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      for (final String screen in <String>[
        'exceptions_source_down',
        'exception_whole_stack',
      ]) {
        final String name = '${screen}_${device.key}_${mode.name}';
        testWidgets(name, (WidgetTester tester) async {
          tester.view.physicalSize = device.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final bool down = screen == 'exceptions_source_down';
          final Harness h = Harness()
            ..backend.canViewExceptions = true
            ..backend.controls = sampleControls()
            ..backend.leftOut = 0
            ..backend.hookAvailable = !down;
          h.backend.exceptions = <Object?>[
            for (final Object? record in sampleExceptions(h.now))
              if (!down ||
                  (record! as Map<String, Object?>)['source'] != 'hook')
                record,
          ];
          await h.signedIn('/exceptions');
          await tester.pumpWidget(h.app(mode));
          await tester.pumpAndSettle();
          if (!down) {
            await tester.tap(find.text('SC-AWS-TAG-001'));
            await tester.pumpAndSettle();
          }

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('images/$name.png'),
          );
        });
      }
    }
  }
}
