import 'package:controls_portal/ui/exceptions_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

Future<void> open(
  WidgetTester tester,
  Harness h, {
  String path = '/controls',
  Size size = const Size(412, 915),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await h.signedIn(path);
  await tester.pumpWidget(h.app());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a reader has no menu and sees the controls by ID', (
    WidgetTester tester,
  ) async {
    await open(tester, Harness());

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Exceptions'), findsNothing);
    expect(find.text('Sample data'), findsOneWidget);
    expect(find.text('2 records could not be shown'), findsOneWidget);
    expect(find.textContaining('Hook - No equivalent'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('SC-AWS-EKS-002')).dy,
      lessThan(tester.getTopLeft(find.text('SC-AWS-TAG-001')).dy),
    );
  });

  testWidgets('a reader at the exceptions address sees no access', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.exceptionsStatus = 403;
    await open(tester, h, path: '/exceptions');

    expect(find.text('You do not have access to this page'), findsOneWidget);
    expect(find.text('SC-AWS-S3-001'), findsNothing);

    await tester.tap(find.text('Go to controls'));
    await tester.pumpAndSettle();
    expect(find.text('SC-AWS-EKS-002'), findsOneWidget);
  });

  testWidgets('a 403 wins over a menu that offers the exceptions', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()
      ..backend.canViewExceptions = true
      ..backend.exceptionsStatus = 403;
    await open(tester, h, path: '/exceptions', size: const Size(1280, 800));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('You do not have access to this page'), findsOneWidget);
  });

  testWidgets('a user without a group gets the message and can sign out', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.catalogStatus = 403;
    await open(tester, h);

    expect(
      find.text('Your user has no access to this portal. Contact SecOps.'),
      findsOneWidget,
    );
    expect(find.text('Go to controls'), findsNothing);
    await tester.tap(find.text('Sign out'));
    await tester.pump(const Duration(seconds: 1));
    expect(h.browser.left!.path, '/logout');
  });

  testWidgets('SecOps moves between the two destinations', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.canViewExceptions = true;
    await open(tester, h);

    await tester.tap(find.text('Exceptions'));
    await tester.pumpAndSettle();
    expect(find.text('2 Jan 2030 UTC'), findsOneWidget);
    await tester.tap(find.text('Controls').last);
    await tester.pumpAndSettle();
    expect(find.text('SC-AWS-EKS-002'), findsOneWidget);
    expect(h.backend.to('/api/catalog'), hasLength(1));
  });

  testWidgets('a source that does not answer is named', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.hookAvailable = false;
    await open(tester, h, path: '/exceptions');

    expect(
      find.text(
        'Hook exceptions are not available now. The list is incomplete.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('errors are general and can be retried', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.catalogStatus = 429;
    await open(tester, h);
    expect(
      find.text('Too many requests. Try again in a moment.'),
      findsOneWidget,
    );

    h.backend.catalogStatus = 503;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(
      find.text('Something went wrong. Reference: ref-1234'),
      findsOneWidget,
    );

    h.backend.catalogStatus = 200;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('SC-AWS-EKS-002'), findsOneWidget);
  });

  testWidgets('the account menu shows the user and signs out', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness();
    await open(tester, h);

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('sample.user'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pump(const Duration(seconds: 1));
    expect(h.browser.left!.path, '/logout');
  });

  testWidgets('screens without a session offer to sign in', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness(address: '$site/#/signed-out');
    h.browser.pending = '{"return":"/signed-out"}';
    await h.session.start();
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    expect(find.text('You are signed out.'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(h.browser.left!.path, '/oauth2/authorize');
  });

  const String row = 'SC-AWS-S3-001';

  Future<Harness> exceptions(WidgetTester tester) async {
    final Harness h = Harness()..backend.canViewExceptions = true;
    await open(tester, h, path: '/exceptions');
    expect(find.text(row), findsOneWidget);
    return h;
  }

  final Map<String, void Function(Harness)> endings =
      <String, void Function(Harness)>{
        'sign out': (Harness h) => h.session.signOut(),
        'a rejected token': (Harness h) => h.session.reject(),
        'a sign out elsewhere': (Harness h) => h.browser.elsewhere!(),
      };
  for (final MapEntry<String, void Function(Harness)> end in endings.entries) {
    testWidgets('the exception rows leave with ${end.key}', (
      WidgetTester tester,
    ) async {
      final Harness h = await exceptions(tester);
      end.value(h);
      await tester.pump(const Duration(seconds: 1));

      expect(find.text(row), findsNothing);
    });
  }

  testWidgets('withdrawn access removes the rows without any action', (
    WidgetTester tester,
  ) async {
    final Harness h = await exceptions(tester);
    h.backend.exceptionsStatus = 403;
    h.now = h.now.add(exceptionsRecheck);
    await tester.pump(exceptionsRecheck);
    await tester.pumpAndSettle();

    expect(find.text(row), findsNothing);
    expect(find.text('You do not have access to this page'), findsOneWidget);
  });

  testWidgets('a session that cannot be renewed ends without a login', (
    WidgetTester tester,
  ) async {
    final Harness h = await exceptions(tester);
    final Uri left = h.browser.left!;
    h.backend.refreshStatus = 400;
    h.now = h.now.add(exceptionsRecheck);
    await tester.pump(exceptionsRecheck);
    await tester.pumpAndSettle();

    expect(find.text(row), findsNothing);
    expect(
      find.text('Your session ended. Sign in to continue.'),
      findsOneWidget,
    );
    expect(h.browser.left, left);
    await tester.tap(find.text('Sign in'));
    expect(h.browser.pending, contains('"return":"/exceptions"'));
  });

  testWidgets('the exceptions are checked when the tab is shown again', (
    WidgetTester tester,
  ) async {
    final Harness h = await exceptions(tester);
    h.backend.exceptionsStatus = 403;
    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(find.text(row), findsNothing);
  });

  testWidgets('a long list scrolls with the keyboard alone', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness()..backend.exceptionCount = 60;
    await open(tester, h, path: '/exceptions');

    for (int press = 0; press < 5; press++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
    }

    expect(find.text(row), findsNothing);
  });

  testWidgets('addresses typed with a session are cleaned', (
    WidgetTester tester,
  ) async {
    await exceptions(tester);
    final GoRouter router = GoRouter.of(tester.element(find.text(row)));

    router.go('/exceptions?account=1111');
    await tester.pumpAndSettle();
    expect('${router.state.uri}', '/exceptions');
  });

  testWidgets('each screen names the browser tab', (WidgetTester tester) async {
    await exceptions(tester);

    final Iterable<Title> titles = tester.widgetList<Title>(find.byType(Title));
    expect(titles.last.title, 'Exceptions - Controls portal');
  });
}
