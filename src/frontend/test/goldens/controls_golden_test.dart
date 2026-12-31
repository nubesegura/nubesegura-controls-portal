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
  // Name of the image to the address, and the tool used last.
  const Map<String, (String, String?)> screens = <String, (String, String?)>{
    'controls_data': ('/controls', null),
    'controls_no_matches': ('/controls?q=nothing', null),
    'control_hook_terraform': ('/controls/SC-AWS-LAMBDA-002', 'terraform'),
    'control_both_cloudformation': ('/controls/SC-AWS-S3-001', null),
    'controls_google': ('/controls?cloud=GCP', null),
    'control_google': ('/controls/SC-GCP-DEMO-001', null),
  };

  Future<void> shot(
    WidgetTester tester,
    String name, {
    required Size size,
    required ThemeMode mode,
    String path = '/controls',
    String? tool,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Harness h = Harness()
      ..backend.controls = <Object?>[
        ...sampleControls(),
        // Only on the screens of Google, so the others stay as they are.
        if (path.contains('GCP')) ...<Object?>[
          googleControl(
            'SC-GCP-DEMO-001',
            title: 'Example control one',
            severity: 'LOW',
          ),
          googleControl(
            'SC-GCP-SAMPLE-002',
            title: 'Example control two',
            severity: 'MEDIUM',
          ),
        ],
      ]
      ..browser.lastTool = tool;
    await h.signedIn(path);
    await tester.pumpWidget(h.app(mode));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/$name.png'),
    );
  }

  for (final MapEntry<String, Size> device in devices.entries) {
    for (final ThemeMode mode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      for (final MapEntry<String, (String, String?)> screen
          in screens.entries) {
        final String name = '${screen.key}_${device.key}_${mode.name}';
        testWidgets(name, (WidgetTester tester) async {
          await shot(
            tester,
            name,
            size: device.value,
            mode: mode,
            path: screen.value.$1,
            tool: screen.value.$2,
          );
        });
      }
    }
  }

  testWidgets('controls on a phone with text at 200 %', (
    WidgetTester tester,
  ) async {
    await shot(
      tester,
      'controls_data_phone_large_text',
      size: devices['phone']!,
      mode: ThemeMode.light,
      textScale: 2,
    );
  });
}
