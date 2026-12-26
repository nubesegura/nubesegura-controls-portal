import 'package:controls_portal/ui/exception_detail.dart';
import 'package:controls_portal/ui/exceptions_screen.dart';
import 'package:controls_portal/ui/filters.dart';
import 'package:controls_portal/ui/keyboard_list.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test.dart' show open;
import 'controls_test.dart' show expectNamedFilters, tapShown;
import 'support/fakes.dart';

Harness sample() {
  final Harness h = Harness()
    ..backend.canViewExceptions = true
    ..backend.controls = sampleControls()
    ..backend.leftOut = 0;
  h.backend.exceptions = sampleExceptions(h.now);
  return h;
}

void main() {
  const Size wide = Size(1280, 800);
  const String none = 'There are no active exceptions';
  const String soonRow = 'SC-AWS-LAMBDA-002';
  const String account = '111111111111';

  Future<void> show(WidgetTester tester, Harness h, {Size size = wide}) =>
      open(tester, h, path: '/exceptions', size: size);

  /// The next periodic check, at [now] of the injected clock.
  Future<void> recheck(WidgetTester tester, Harness h, [DateTime? now]) async {
    h.now = now ?? h.now.add(exceptionsRecheck);
    await tester.pump(exceptionsRecheck);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String filter, String value) async {
    await tapShown(
      tester,
      find.descendant(
        of: find.widgetWithText(FilterDropdown, filter),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    await tester.tap(find.text(value).last);
    await tester.pumpAndSettle();
  }

  String searched(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('the list shows the nearest expiry first, with its data', (
    WidgetTester tester,
  ) async {
    await show(tester, sample());

    expect(find.text('5 days left'), findsOneWidget);
    expect(find.text('Expires soon'), findsNWidgets(2));
    expect(find.text('6 Jan 2026 UTC'), findsOneWidget);
    expect(find.text('Fake sample'), findsNWidgets(5));
    expect(find.text('Whole stack'), findsOneWidget);
    expect(find.text('Control not in the catalog'), findsOneWidget);
    expect(find.text('Expired'), findsNothing);
    expect(
      tester.getTopLeft(find.text(soonRow)).dy,
      lessThan(tester.getTopLeft(find.text('SC-AWS-S3-002')).dy),
    );
    expect(
      find.text('Hooks: live - Checkov copy: 14 Jan 2026 09:30 UTC'),
      findsOneWidget,
    );

    await choose(tester, 'State', 'Expired');
    // In the row: the state filter shows the same word.
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'SC-AWS-S3-001'),
        matching: find.text('Expired'),
      ),
      findsOneWidget,
    );
    expect(find.text('SC-AWS-S3-001'), findsOneWidget);
    expect(find.text(soonRow), findsNothing);
  });

  testWidgets('a copy of an earlier year shows its year', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final Harness h = sample()
      ..backend.checkovPublishedAt = '2024-12-21T16:40:00Z';
    await show(tester, h, size: const Size(412, 915));

    final Finder dates = find.text(
      'Hooks: live - Checkov copy: 21 Dec 2024 16:40 UTC',
    );
    expect(dates, findsOneWidget);
    expectShownWhole(tester, dates);
  });

  testWidgets('an exception expires while the page is open', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..now = DateTime.utc(2026, 1, 1, 23, 59);
    h.backend.exceptions = <Object?>[
      <String, Object?>{
        'source': 'checkov',
        'control_id': 'SC-AWS-S3-001',
        'expires_on': '2026-01-01',
      },
    ];
    await show(tester, h);
    expect(find.text('Last day'), findsOneWidget);

    await recheck(tester, h, DateTime.utc(2026, 1, 2));
    expect(find.text('SC-AWS-S3-001'), findsNothing);
    expect(find.text(none), findsOneWidget);
  });

  testWidgets('a source that is down never reads as no exceptions', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..backend.hookAvailable = false;
    h.backend.exceptions = <Object?>[];
    await show(tester, h);

    expect(
      find.text(
        'Hook exceptions are not available now. The list is incomplete.',
      ),
      findsOneWidget,
    );
    expect(find.text(none), findsNothing);
    expect(find.text('Checkov copy: 14 Jan 2026 09:30 UTC'), findsOneWidget);
    expect(find.bySemanticsLabel('Try again: Hook'), findsOneWidget);

    // Records left out make the list incomplete too.
    h.backend
      ..hookAvailable = true
      ..leftOut = 1;
    await recheck(tester, h);
    expect(find.text(none), findsNothing);

    h.backend.leftOut = 0;
    await recheck(tester, h);
    expect(find.text(none), findsOneWidget);
  });

  testWidgets('a hook exception shows its stack and opens its control', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await show(tester, h);
    await tapShown(tester, find.text(soonRow));

    for (final String value in <String>[
      '000000000000',
      'us-east-2',
      'example-stack',
      'ExampleFunction',
      'example-user',
      '15 Jan 2026 12:00 UTC',
    ]) {
      expect(find.text(value), findsOneWidget, reason: value);
    }
    expect(
      find.descendant(
        of: find.byType(ExceptionDetail),
        matching: find.textContaining('In force only'),
      ),
      findsNothing,
    );
    // The panel is next to the list.
    expect(find.byType(TextField), findsOneWidget);

    await tapShown(tester, find.text('Open control'));
    expect(
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .routeInformationProvider
          .value
          .uri
          .path,
      '/controls/$soonRow',
    );
    expect(
      h.backend.requests.where((r) => r.url.path.startsWith('/api')),
      everyElement(predicate((dynamic r) => r.method == 'GET')),
    );
  });

  testWidgets('a Checkov exception says it covers all resources', (
    WidgetTester tester,
  ) async {
    await show(tester, sample());
    await tapShown(tester, find.text('SC-AWS-SQS-999'));

    expect(find.text('sample-org/sample-repository'), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
    expect(find.text('All resources'), findsOneWidget);
    // The row of the list, and the detail.
    expect(
      find.textContaining('In force only after a release'),
      findsAtLeast(2),
    );
    expect(find.text('Control not in the catalog'), findsNWidgets(2));
    expect(find.text('Open control'), findsNothing);
  });

  testWidgets('an incomplete catalog does not call a control missing', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..backend.hookAvailable = false;
    await show(tester, h);
    await tapShown(tester, find.text('SC-AWS-SQS-999'));

    expect(find.text('Control not in the catalog'), findsNothing);
    expect(
      find.text(
        'The catalog is incomplete. This control cannot be opened now.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a phone opens a page and closing keeps the list', (
    WidgetTester tester,
  ) async {
    await show(tester, sample(), size: const Size(412, 915));
    await tester.enterText(find.byType(TextField), 'example-stack');
    await tester.pumpAndSettle();
    await tapShown(tester, find.text('SC-AWS-TAG-001'));

    expect(find.text('Whole stack'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(searched(tester), 'example-stack');
    expect(find.text(soonRow), findsOneWidget);
    expect(find.text('SC-AWS-S3-002'), findsNothing);

    await tapShown(tester, find.text('SC-AWS-TAG-001'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
  });

  testWidgets('search, filters and selection never leave the memory', (
    WidgetTester tester,
  ) async {
    const String text = 'example-stack';
    final List<String> sent = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (MethodCall call) async {
        sent.add('${call.method} ${call.arguments}');
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        null,
      ),
    );
    final Harness h = sample();
    await show(tester, h);
    final GoRouter router = GoRouter.of(tester.element(find.byType(TextField)));
    // Also an address that a redirect would clean later.
    router.routeInformationProvider.addListener(
      () => sent.add('${router.routeInformationProvider.value.uri}'),
    );

    void expectNothingOut() {
      final String out = <Object?>[
        ...sent,
        router.routeInformationProvider.value.uri,
        h.browser.location,
        h.browser.left,
        h.browser.pending,
        h.browser.lastTool,
        for (final Title title in tester.widgetList<Title>(find.byType(Title)))
          title.title,
      ].join('\n');
      for (final String secret in <String>[text, account, 'TAG-001']) {
        expect(out, isNot(contains(secret)));
      }
    }

    await choose(tester, 'Account', account);
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
    await tapShown(tester, find.text('SC-AWS-TAG-001'));
    expect(searched(tester), text);
    expectNothingOut();

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expectNothingOut();

    final TextField field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enableSuggestions, isFalse);
    expect(field.autocorrect, isFalse);
    expect(
      field.spellCheckConfiguration,
      const SpellCheckConfiguration.disabled(),
    );
  });

  testWidgets('a control is not called missing with records left out', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..backend.leftOut = 1;
    await show(tester, h);
    await tapShown(tester, find.text('SC-AWS-SQS-999'));

    expect(find.text('Control not in the catalog'), findsNothing);
    expect(find.textContaining('catalog is incomplete'), findsOneWidget);
  });

  testWidgets('the focus goes to the detail and back to the row', (
    WidgetTester tester,
  ) async {
    await show(tester, sample());
    bool focusIn(Finder finder) => find
        .descendant(
          of: finder,
          matching: find.byElementPredicate(
            (Element e) => e == FocusManager.instance.primaryFocus!.context,
          ),
        )
        .evaluate()
        .isNotEmpty;

    await tapShown(tester, find.text('SC-AWS-TAG-001'));
    expect(focusIn(find.widgetWithIcon(IconButton, Icons.close)), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
    expect(focusIn(find.widgetWithText(ListTile, 'SC-AWS-TAG-001')), isTrue);
  });

  for (final Size size in const <Size>[Size(600, 900), Size(915, 412)]) {
    testWidgets('rows stay usable at ${size.width}x${size.height}', (
      WidgetTester tester,
    ) async {
      await show(tester, sample(), size: size);
      final Finder rows = find.byType(KeyboardList);
      expect(tester.getSize(rows).height, greaterThan(200));
      await tapShown(tester, find.text(soonRow));

      // Below the expanded width the detail is a page, not a panel.
      final bool page = size.width < 840;
      expect(find.byType(TextField), page ? findsNothing : findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text(soonRow), findsOneWidget);
    });
  }

  testWidgets('the state changes at 00:00 UTC without a new request', (
    WidgetTester tester,
  ) async {
    final Harness h = sample()..now = DateTime.utc(2026, 1, 1, 23, 59);
    h.backend.exceptions = <Object?>[
      <String, Object?>{
        'source': 'checkov',
        'control_id': 'SC-AWS-S3-001',
        'expires_on': '2026-01-01',
      },
    ];
    await show(tester, h);
    final int asked = h.backend.to('/api/exceptions').length;

    h.now = DateTime.utc(2026, 1, 2);
    await tester.pump(const Duration(minutes: 1));

    expect(find.text('SC-AWS-S3-001'), findsNothing);
    expect(h.backend.to('/api/exceptions'), hasLength(asked));
  });

  testWidgets('losing the role forgets search, filters and selection', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await show(tester, h);
    await choose(tester, 'Source', 'Hook');
    await tester.enterText(find.byType(TextField), 'example');
    await tester.pumpAndSettle();
    await tapShown(tester, find.text('SC-AWS-TAG-001'));

    h.backend.exceptionsStatus = 403;
    await recheck(tester, h);
    expect(find.text(account), findsNothing);

    h.backend.exceptionsStatus = 200;
    await recheck(tester, h);
    expect(searched(tester), isEmpty);
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.text('SC-AWS-S3-002'), findsOneWidget);
  });

  testWidgets('the open filter sheet empties when the role is lost', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await show(tester, h, size: const Size(412, 915));
    await tapShown(tester, find.text('Filters'));
    expect(find.byType(FilterDropdown), findsNWidgets(5));

    h.backend.exceptionsStatus = 403;
    await recheck(tester, h);
    expect(find.byType(FilterDropdown), findsNothing);
  });

  testWidgets('a session that ends forgets what was chosen', (
    WidgetTester tester,
  ) async {
    final Harness h = sample();
    await show(tester, h);
    await tester.enterText(find.byType(TextField), 'example');
    await tester.pumpAndSettle();
    await tapShown(tester, find.text('SC-AWS-TAG-001'));

    h.session.reject();
    await tester.pumpAndSettle();
    expect(find.text(account), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Sign in'));
    await h.completeLogin();
    await tester.pumpAndSettle();
    expect(searched(tester), isEmpty);
    expect(find.byTooltip('Close'), findsNothing);
  });

  testWidgets('every filter is announced with its name and value', (
    WidgetTester tester,
  ) async {
    await show(tester, sample());

    expectNamedFilters(tester, <String, String>{
      'Source': 'All',
      'Control': 'All',
      'Account': 'All',
      'Repository': 'All',
      'State': 'Active',
    });
  });
}
