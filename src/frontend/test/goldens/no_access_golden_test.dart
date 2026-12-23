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
  // The two cases of the screen: no listed group, and a reader who opens the
  // exceptions address.
  final Map<String, Harness Function()> cases = <String, Harness Function()>{
    'no_group': () => Harness()..backend.catalogStatus = 403,
    'reader': () => Harness()..backend.exceptionsStatus = 403,
  };

  for (final MapEntry<String, Harness Function()> c in cases.entries) {
    for (final MapEntry<String, Size> device in devices.entries) {
      for (final ThemeMode mode in <ThemeMode>[
        ThemeMode.light,
        ThemeMode.dark,
      ]) {
        final String name = 'no_access_${c.key}_${device.key}_${mode.name}';
        testWidgets(name, (WidgetTester tester) async {
          tester.view.physicalSize = device.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final Harness h = c.value();
          await h.signedIn('/exceptions');
          await tester.pumpWidget(h.app(mode));
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('images/$name.png'),
          );
        });
      }
    }
  }
}
