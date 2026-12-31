import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test.dart' show open;
import 'support/fakes.dart';
import 'support/form.dart' as form;

const Size wide = Size(1280, 800);
const String unrated = 'SC-GCP-SAMPLE-002';
const String rated = 'SC-GCP-DEMO-001';

Harness mixed() => Harness()
  ..backend.controls = <Object?>[
    ...sampleControls(),
    googleControl(unrated),
    googleControl(rated, severity: 'LOW'),
  ];

Future<void> pick(WidgetTester tester, String filter, String option) async {
  await tester.tap(
    find.descendant(
      of: find.widgetWithText(InputDecorator, filter),
      matching: find.byType(DropdownButton<String>),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

String address(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .routeInformationProvider
        .value
        .uri
        .toString();

Finder inRow(String id, String text) => find.descendant(
  of: find.widgetWithText(ListTile, id),
  matching: find.textContaining(text),
);

void main() {
  testWidgets('the list names both clouds and shows the own severity', (
    WidgetTester tester,
  ) async {
    await open(tester, mixed(), size: wide);

    expect(
      inRow(rated, 'Google Cloud - DEMO - Terraform only'),
      findsOneWidget,
    );
    expect(inRow(rated, 'Low'), findsOneWidget);
    expect(inRow(unrated, 'No equivalent'), findsOneWidget);
    expect(inRow('SC-AWS-S3-001', 'AWS - S3 - '), findsOneWidget);
  });

  testWidgets('the cloud and severity filters take Google controls', (
    WidgetTester tester,
  ) async {
    await open(
      tester,
      mixed(),
      path: '/controls?cloud=GCP&severity=LOW',
      size: wide,
    );

    expect(find.text(rated), findsOneWidget);
    expect(find.text(unrated), findsNothing);
    expect(find.textContaining('AWS - '), findsNothing);
    expect(find.text('Search by code or title'), findsOneWidget);
  });

  testWidgets('the AWS filter leaves Google out', (WidgetTester tester) async {
    await open(tester, mixed(), path: '/controls?cloud=AWS', size: wide);
    expect(find.text(rated), findsNothing);
    expect(find.text('SC-AWS-S3-001'), findsOneWidget);
  });

  testWidgets('a Google card has no Security Hub nor CloudFormation', (
    WidgetTester tester,
  ) async {
    await open(tester, mixed(), path: '/controls/$rated', size: wide);

    expect(find.text('Google Cloud'), findsOneWidget);
    expect(find.text('Severity: Low'), findsOneWidget);
    expect(find.textContaining('Security Hub'), findsNothing);
    expect(find.text('CloudFormation'), findsNothing);
    // The conforming example names another resource type.
    expect(
      find.text('resource "google_example_other" "example" {}'),
      findsOneWidget,
    );
    expect(find.text('Example not available'), findsNothing);
  });

  testWidgets('an AWS card keeps its tools and names its cloud', (
    WidgetTester tester,
  ) async {
    await open(tester, mixed(), path: '/controls/SC-AWS-LAMBDA-002');

    expect(find.text('AWS'), findsOneWidget);
    expect(find.text('Security Hub Lambda.5 - Medium'), findsOneWidget);
    expect(find.text('CloudFormation'), findsOneWidget);
  });

  testWidgets('the chosen cloud survives search, filters, card and back', (
    WidgetTester tester,
  ) async {
    await open(tester, mixed(), size: wide);

    await pick(tester, 'Cloud', 'Google Cloud');
    expect(address(tester), '/controls?cloud=GCP');

    await tester.enterText(find.byType(TextField), 'SC-');
    await tester.pumpAndSettle();
    expect(address(tester), '/controls?q=SC-&cloud=GCP');

    for (final (String filter, String option) in <(String, String)>[
      ('Service', 'DEMO'),
      ('Engine', 'Checkov'),
      ('Environment', 'prod'),
      ('Severity', 'Low'),
    ]) {
      await pick(tester, filter, option);
      expect(address(tester), contains('cloud=GCP'), reason: filter);
    }

    await tester.tap(find.text(rated));
    await tester.pumpAndSettle();
    expect(address(tester), startsWith('/controls/$rated?'));
    expect(address(tester), contains('cloud=GCP'));

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(address(tester), contains('cloud=GCP'));
    expect(find.text('Google Cloud'), findsOneWidget);
  });

  for (final Size size in const <Size>[Size(900, 500), Size(1280, 500)]) {
    testWidgets('the filters fit at $size with text at 200 %', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await open(tester, mixed(), size: size);

      expect(tester.takeException(), isNull);
      // Behind the button when they do not fit in one row.
      if (find.text('Filters').evaluate().isNotEmpty) {
        await tester.tap(find.text('Filters'));
        await tester.pumpAndSettle();
      }
      expect(find.widgetWithText(InputDecorator, 'Cloud'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a card without required properties has no empty field', (
    WidgetTester tester,
  ) async {
    await open(tester, mixed(), path: '/controls/$rated');

    expect(find.text('Required'), findsNothing);
    expect(find.text('Logical ID'), findsOneWidget);
  });

  for (final bool hookDown in <bool>[false, true]) {
    testWidgets(
      'an exception of a Google control never offers Hook, down: $hookDown',
      (WidgetTester tester) async {
        final Harness h = form.secOps();
        h.backend
          ..hookAvailable = !hookDown
          // The server leaves such a record out; the page does not count on it.
          ..controls = <Object?>[
            formControl(unrated, <String>['hook', 'checkov']),
          ];
        await form.open(tester, h);

        await form.chooseControl(tester, unrated);

        expect(find.widgetWithText(CheckboxListTile, 'Hook'), findsNothing);
        expect(find.textContaining('Hook: Not available'), findsNothing);
        expect(
          find.text('Engine: Checkov. Hooks do not check this control.'),
          findsOneWidget,
        );
        expect(form.field('Account ID'), findsNothing);
      },
    );
  }
}
