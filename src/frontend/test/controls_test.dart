import 'package:controls_portal/ui/filters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test.dart' show open;
import 'support/fakes.dart';

Harness sample() => Harness()..backend.controls = sampleControls();

Future<void> tapShown(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Each filter is one node that says its name and value, and the button that
/// clears them has a name of its own.
void expectNamedFilters(WidgetTester tester, Map<String, String> filters) {
  for (final MapEntry<String, String> filter in filters.entries) {
    expect(
      find.bySemanticsLabel(
        RegExp('^(?=.*${filter.key})(?=.*${filter.value})', dotAll: true),
      ),
      findsWidgets,
      reason: filter.key,
    );
  }
  expect(find.bySemanticsLabel('Clear filters'), findsOneWidget);
}

// The card is read as one node, so the sentence is a part of its label.
final Finder scopeNotice = find.bySemanticsLabel(
  RegExp(
    r'Each example shows only this control\. '
    r'Other controls can also apply to the same resource\.',
  ),
);

void main() {
  const Size wide = Size(1280, 800);

  testWidgets('the list shows resources, severity and publication', (
    WidgetTester tester,
  ) async {
    await open(tester, sample(), size: wide);

    expect(find.text('AWS - S3 - AWS::S3::Bucket'), findsNWidgets(2));
    expect(find.text('Hook, Checkov'), findsOneWidget);
    expect(find.text('No equivalent'), findsOneWidget);
    expect(
      find.text(
        'Updated: Hook 15 Jan 2026 12:00 UTC - Checkov 14 Jan 2026 09:30 UTC',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a publication of an earlier year shows its year', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Harness h = sample()
      ..backend.hookPublishedAt = '2024-12-22T10:05:00Z'
      ..backend.checkovPublishedAt = '2024-12-21T16:40:00Z';
    await open(tester, h);

    final Finder dates = find.text(
      'Updated: Hook 22 Dec 2024 10:05 UTC - '
      'Checkov 21 Dec 2024 16:40 UTC',
    );
    expect(dates, findsOneWidget);
    expectShownWhole(tester, dates);
  });

  testWidgets('search and filters stay in the address and can be cleared', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await open(tester, h, path: '/controls?service=S3', size: wide);
    expect(find.text('SC-AWS-TAG-001'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pumpAndSettle();
    expect(
      GoRouter.of(tester.element(find.byType(TextField)))
          .routeInformationProvider
          .value
          .uri
          .toString(),
      '/controls?q=nothing+like+this&service=S3',
    );
    expect(
      find.text('No controls match. Clear the search and filters.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
    await tester.pumpAndSettle();
    expect(find.text('SC-AWS-TAG-001'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  for (final (Size size, double scale, bool inline)
      in const <(Size, double, bool)>[
        (Size(1280, 800), 1, true),
        (Size(1280, 800), 2, false),
        // 88 px of the window are above the content, which needs 640.
        (Size(1280, 728), 1, true),
        (Size(1280, 727), 1, false),
        (Size(412, 915), 1, false),
      ]) {
    testWidgets('filters in sight at $size, text x$scale: $inline', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, sample(), size: size);

      expect(tester.takeException(), isNull);
      expect(find.byType(FilterDropdown), findsNWidgets(inline ? 6 : 0));
      expect(find.text('Filters'), inline ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('the on-screen keyboard puts the filters behind the button', (
    WidgetTester tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await open(tester, sample(), size: const Size(1024, 768));

    expect(tester.takeException(), isNull);
    expect(find.byType(FilterDropdown), findsNothing);
    expect(find.text('Filters'), findsOneWidget);
  });

  testWidgets('a phone filters in a sheet and keeps them on the way back', (
    WidgetTester tester,
  ) async {
    await open(tester, sample());

    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    // The second filter is the service one, after the cloud one.
    await tester.tap(find.text('All').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LAMBDA').last);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Filters (1)'), findsOneWidget);

    await tester.tap(find.text('SC-AWS-LAMBDA-002'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Filters (1)'), findsOneWidget);
    expect(find.text('SC-AWS-S3-001'), findsNothing);
  });

  testWidgets('a direct address opens the card after the login', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await open(tester, h, path: '/controls/SC-AWS-LAMBDA-002');

    expect(find.text('What it prevents'), findsOneWidget);
    expect(find.text('dev: Warns'), findsOneWidget);
    expect(find.text('prod: Not published'), findsOneWidget);
    expect(find.text('Security Hub Lambda.5 - Medium'), findsOneWidget);
    expect(find.text('us-east-1, us-east-2, us-west-2'), findsOneWidget);
  });

  testWidgets('an unknown ID offers the catalog', (WidgetTester tester) async {
    await open(tester, sample(), path: '/controls/SC-AWS-NONE-001');

    expect(find.text('Control not found'), findsOneWidget);
    await tester.tap(find.text('Go to controls'));
    await tester.pumpAndSettle();
    expect(find.text('SC-AWS-TAG-001'), findsOneWidget);
  });

  testWidgets('copy takes exactly the example and the tool is remembered', (
    WidgetTester tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text']! as String;
        }
        return null;
      },
    );
    final Harness h = sample();
    await open(tester, h, path: '/controls/SC-AWS-LAMBDA-002');

    await tapShown(tester, find.text('Copy').first);
    expect(
      copied,
      'ExampleResource:\n'
      '  Type: AWS::Lambda::Function\n'
      '  Properties:\n'
      '    VpcConfig:\n'
      '      SubnetIds: [subnet-zone-a, subnet-zone-b]',
    );
    expect(find.text('Example copied'), findsOneWidget);

    await tapShown(tester, find.text('Terraform'));
    expect(h.browser.lastTool, 'terraform');
    expect(
      find.text(
        'This control does not check Terraform. Follow the example to comply.',
      ),
      findsOneWidget,
    );
    // The CloudFormation type stays in sight on the other tab.
    expect(find.text('AWS::Lambda::Function'), findsOneWidget);
    expect(find.text('aws_lambda_function'), findsOneWidget);
  });

  testWidgets('a missing example is said, in the tab used last', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..browser.lastTool = 'terraform';
    await open(tester, h, path: '/controls/SC-AWS-TAG-001');

    expect(find.text('Example not available'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
  });

  testWidgets('a control that Checkov also checks has no Terraform notice', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..browser.lastTool = 'terraform';
    await open(tester, h, path: '/controls/SC-AWS-S3-001');

    expect(find.text('aws_s3_bucket_public_access_block'), findsOneWidget);
    expect(find.textContaining('does not check Terraform'), findsNothing);
  });

  testWidgets('the examples say that other controls can also apply', (
    WidgetTester tester,
  ) async {
    // Large text on a narrow screen: an overflow would fail the test.
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Harness h = sample();
    await open(
      tester,
      h,
      path: '/controls/SC-AWS-LAMBDA-002',
      size: const Size(360, 800),
    );
    expect(scopeNotice, findsOneWidget);
    await tapShown(tester, find.text('Terraform'));
    expect(scopeNotice, findsOneWidget);

    GoRouter.of(tester.element(scopeNotice)).go('/controls/SC-AWS-TAG-001');
    await tester.pumpAndSettle();
    expect(find.text('Example not available'), findsOneWidget);
    expect(scopeNotice, findsNothing);
  });

  testWidgets('one example alone has the sentence too', (
    WidgetTester tester,
  ) async {
    final List<Object?> controls = sampleControls();
    final Map<String, Object?> examples =
        controls.cast<Map<String, Object?>>().firstWhere(
              (c) => c['id'] == 'SC-AWS-LAMBDA-002',
            )['examples']!
            as Map<String, Object?>;
    (examples['cloudformation']! as Map<String, Object?>).remove(
      'non_compliant',
    );
    (examples['terraform']! as Map<String, Object?>).remove('compliant');
    final Harness h = Harness()..backend.controls = controls;
    await open(tester, h, path: '/controls/SC-AWS-LAMBDA-002');

    expect(find.text('Non-compliant'), findsNothing);
    expect(scopeNotice, findsOneWidget);
    await tapShown(tester, find.text('Terraform'));
    expect(find.text('Compliant'), findsNothing);
    expect(scopeNotice, findsOneWidget);
  });

  testWidgets('a failed copy is not confirmed', (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'denied');
        }
        return null;
      },
    );
    await open(tester, sample(), path: '/controls/SC-AWS-LAMBDA-002');

    await tapShown(tester, find.text('Copy').first);

    expect(find.text('Something went wrong.'), findsOneWidget);
    expect(find.text('Example copied'), findsNothing);
  });

  testWidgets('every filter is announced with its name and value', (
    WidgetTester tester,
  ) async {
    await open(tester, sample(), path: '/controls?service=S3', size: wide);

    expectNamedFilters(tester, <String, String>{
      'Service': 'S3',
      'Engine': 'All',
      'Environment': 'All',
      'Severity': 'All',
    });
  });
}
