import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/form.dart';

/// The back button of the browser: it moves to the address before this one.
Future<void> browserBack(
  WidgetTester tester,
  String path, {
  bool settle = true,
}) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', <String, Object?>{
        'location': path,
        'state': null,
      }),
    ),
    (_) {},
  );
  // The progress of a submission never settles.
  await (settle ? tester.pumpAndSettle() : tester.pump());
}

/// Every address the app reports to the browser from now on.
List<Object?> recordHistory(WidgetTester tester) {
  final List<Object?> reported = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.navigation,
    (MethodCall call) async {
      if (call.method == 'routeInformationUpdated') {
        reported.add(call.arguments);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      null,
    ),
  );
  return reported;
}

Future<void> checkovInReview(WidgetTester tester, Harness h) async {
  await open(tester, h);
  await chooseControl(tester, 'SC-AWS-S3-002');
  await fillCheckov(tester);
  await fillEnd(tester);
  await review(tester);
}

void main() {
  for (final (String name, Size size) in <(String, Size)>[
    ('a wide window', web),
    ('a phone', phone),
  ]) {
    testWidgets('SecOps opens the form from the list on $name, also empty', (
      WidgetTester tester,
    ) async {
      await open(tester, secOps(), path: '/exceptions', size: size);
      expect(find.text('There are no active exceptions'), findsOneWidget);
      expect(
        find.byType(FloatingActionButton),
        size == phone ? findsOneWidget : findsNothing,
      );

      await tester.tap(find.text('New exception'));
      await tester.pumpAndSettle();

      expect(find.text('Review exception'), findsOneWidget);
      expect(find.text('Sample data: nothing will be registered'), findsOne);
      expect(find.byType(NavigationBar), findsNothing);
    });
  }

  testWidgets('a reader sees no button, and no access at the address', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()
      ..backend.canViewExceptions = false
      ..backend.exceptionsStatus = 403;
    await open(tester, h, path: '/exceptions', size: phone);
    expect(find.text('New exception'), findsNothing);

    await browserBack(tester, '/exceptions/new');

    expect(find.text('You do not have access to this page'), findsOneWidget);
    expect(find.text('New exception'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('without the rules in the list the form is not available', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()..backend.registration = null;
    await open(tester, h);

    expect(find.text('Not available now'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Go to exceptions'));
    await tester.pumpAndSettle();
    expect(find.text('There are no active exceptions'), findsOneWidget);
  });

  testWidgets('without controls no exception can be written', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()..backend.catalogStatus = 503;
    await open(tester, h);
    expect(
      find.text(
        'The controls are not available now, so an exception cannot be '
        'registered.',
      ),
      findsOneWidget,
    );

    h.backend.catalogStatus = 200;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(field('Control'), findsOneWidget);
  });

  testWidgets('the whole flow works with the keyboard only', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps();
    await open(tester, h);

    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    bool focused(Finder target) {
      final BuildContext? context = FocusManager.instance.primaryFocus?.context;
      return context != null &&
          find
              .descendant(
                of: target,
                matching: find.byElementPredicate((Element e) => e == context),
                matchRoot: true,
              )
              .evaluate()
              .isNotEmpty;
    }

    Future<void> tabTo(Finder target) async {
      for (int i = 0; i < 40 && !focused(target); i++) {
        await key(LogicalKeyboardKey.tab);
      }
      expect(focused(target), isTrue, reason: '$target');
    }

    // The search has the focus; arrows move in the list and Enter takes one.
    tester.testTextInput.enterText('encrypted');
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.arrowDown);
    await key(LogicalKeyboardKey.enter);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Encrypted queues'), findsOneWidget);

    await tabTo(find.widgetWithText(CheckboxListTile, 'Checkov'));
    await key(LogicalKeyboardKey.space);
    expect(field('Repository'), findsOneWidget);

    Future<void> write(String label, String text) async {
      await tabTo(field(label));
      tester.testTextInput.enterText(text);
      await tester.pumpAndSettle();
    }

    await write('Repository', 'sample-org/sample-repository');
    await write('Branch', 'main');
    await tabTo(find.widgetWithText(ChoiceChip, '1 week'));
    await key(LogicalKeyboardKey.space);
    expect(find.textContaining('7 days. Valid through'), findsOneWidget);
    await tabTo(find.byTooltip('Open calendar'));
    await key(LogicalKeyboardKey.enter);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(find.byType(DatePickerDialog), findsNothing);
    await write('Reason', 'Accepted while it is moved');
    await tabTo(find.widgetWithText(FilledButton, 'Review exception'));
    await key(LogicalKeyboardKey.enter);
    expect(find.text('Run simulation'), findsOneWidget);

    await tabTo(find.widgetWithText(FilledButton, 'Run simulation'));
    await key(LogicalKeyboardKey.enter);
    expect(
      find.text('Simulation completed. Nothing was registered.'),
      findsOneWidget,
    );
    expect(h.backend.registrations, hasLength(1));
  });

  testWidgets('errors show under their fields and the first takes the focus', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps(), size: phone);
    await chooseControl(tester, 'SC-AWS-LAMBDA-002');
    expect(find.text('Enter the 12 digits of the account'), findsNothing);
    await type(tester, 'Stack name', 'example-*');
    await type(tester, 'Logical ID', 'Example-Queue');

    await review(tester);

    for (final String error in <String>[
      'Enter the 12 digits of the account',
      'Choose a Region',
      'Wildcards are not allowed here',
      'Use only letters and numbers',
      'Enter a date as YYYY-MM-DD',
      'Write between 10 and 500 characters, in one paragraph',
      '6 fields need attention',
    ]) {
      expect(find.text(error), findsOneWidget, reason: error);
    }
    expect(
      tester.widget<TextField>(field('Account ID')).focusNode!.hasFocus,
      isTrue,
    );

    // From now on they follow the typing.
    await type(tester, 'Account ID', '111111111111');
    expect(find.text('Enter the 12 digits of the account'), findsNothing);
    await type(tester, 'Expiry date', '2027-06-24');
    expect(
      find.text('Choose a date from 25 Dec 2026 to 23 Jun 2027'),
      findsOneWidget,
    );
    await type(tester, 'Reason', 'Accepted by 👩‍💻 team');
    expect(find.textContaining('Combined emoji'), findsOneWidget);
    await type(tester, 'Reason', 'Accepted\u200Bfor now');
    expect(find.textContaining('hidden or control'), findsOneWidget);
    await type(tester, 'Reason', '😀' * 10);
    expect(find.text('10 / 500'), findsOneWidget);
  });

  testWidgets('the scope asks what the control needs', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());
    expect(find.text('Choose a control from the list'), findsNothing);
    await review(tester);
    expect(find.text('Choose a control from the list'), findsOneWidget);

    await chooseControl(tester, 'SC-AWS-TAG-001');
    expect(
      find.text('Engine: Hook. Checkov does not check this control.'),
      findsOneWidget,
    );
    expect(find.text('Whole stack'), findsOneWidget);
    expect(field('Logical ID'), findsNothing);
    await type(
      tester,
      'Stack name',
      'StackSet-example-0a1b2c3d-1111-2222-3333-444455556666',
    );
    expect(
      find.text('The random ending was removed: StackSet-example'),
      findsOneWidget,
    );

    await press(tester, find.byTooltip('Choose another control'));
    await chooseControl(tester, 'SC-AWS-SQS-001');
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    expect(field('Stack name'), findsNothing);
    expect(field('Repository'), findsNothing);
    await review(tester);
    expect(find.text('Choose at least one engine'), findsOneWidget);
  });

  testWidgets('an engine that is down leaves the other one', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()
      ..backend.registration = registrationRules(hook: 'unavailable');
    await open(tester, h);
    await chooseControl(tester, 'SC-AWS-SQS-001');

    expect(find.text('Not available now'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Hook'),
          )
          .onChanged,
      isNull,
    );

    await press(tester, find.byTooltip('Choose another control'));
    await chooseControl(tester, 'SC-AWS-TAG-001');
    expect(find.text('Hook: Not available now'), findsOneWidget);
    expect(field('Account ID'), findsNothing);
  });

  testWidgets('the calendar offers only the days the server allows', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());
    await chooseControl(tester, 'SC-AWS-S3-002');
    expect(
      find.text('Last date allowed: 23 Jun 2027 (180 days)'),
      findsOneWidget,
    );
    expect(find.text('180 days, the maximum'), findsOneWidget);
    expect(find.text('6 months'), findsNothing);
    expect(find.text('1 year'), findsNothing);

    await press(tester, find.byTooltip('Open calendar'));
    final DatePickerDialog dialog = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(dialog.firstDate, DateTime(2026, 12, 25));
    expect(dialog.lastDate, DateTime(2027, 6, 23));
    expect(dialog.initialDate, isNull);
    await tester.tap(find.text('28'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      find.text('3 days. Valid through the end of 28 Dec 2026 (UTC)'),
      findsOneWidget,
    );
  });

  testWidgets('a limit of 365 days brings 6 months and 1 year', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()
      ..backend.registration = registrationRules(maxDays: 365);
    await open(tester, h);
    await chooseControl(tester, 'SC-AWS-S3-002');

    expect(find.text('6 months'), findsOneWidget);
    expect(find.text('1 year'), findsOneWidget);
    expect(find.textContaining('the maximum'), findsNothing);
  });

  testWidgets('the review shows both parts and sends nothing yet', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps(sampleData: false)
      ..backend.exceptions = <Object?>[];
    await open(tester, h);
    await chooseControl(tester, 'SC-AWS-SQS-001');
    await press(tester, find.widgetWithText(CheckboxListTile, 'Hook'));
    await press(tester, find.widgetWithText(CheckboxListTile, 'Checkov'));
    await fillHook(tester);
    await fillCheckov(tester, branch: '*', resource: '');
    expect(
      find.text('This covers every resource of the repository.'),
      findsOneWidget,
    );
    await fillEnd(tester);
    await review(tester);

    for (final String text in <String>[
      'Review exception',
      'SC-AWS-SQS-001  Encrypted queues',
      '25 Jan 2027 (UTC), 31 days',
      'Accepted while it is moved',
      '111111111111',
      'us-east-2',
      'example-stack',
      'ExampleQueue',
      'sample-org/sample-repository',
      'All resources',
      'This covers every branch of the repository.',
      'This covers every resource of the repository.',
      'It applies as soon as it is registered. No second person approves it.',
      'It will not be in force yet. You take the entry to the rules '
          'repository.',
      'Register and prepare entry',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('Sample data'), findsNothing);
    expect(h.backend.registrations, isEmpty);

    await tester.tap(find.text('Back to edit'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field('Account ID')).controller!.text,
      '111111111111',
    );
    expect(
      tester.widget<TextField>(field('Reason')).controller!.text,
      'Accepted while it is moved',
    );
  });

  testWidgets('an active duplicate is named and nothing goes on', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()
      ..backend.exceptions = <Object?>[
        <String, Object?>{
          'source': 'checkov',
          'control_id': 'SC-AWS-S3-002',
          'repo': 'sample-org/sample-repository',
          'branch': 'main',
          'resource': 'AWS::SQS::Queue.ExampleQueue',
          'expires_on': '2027-03-01',
        },
      ];
    await checkovInReview(tester, h);

    expect(
      find.text(
        'An active exception already exists. It expires on 1 Mar 2027.',
      ),
      findsOneWidget,
    );
    expect(find.text('Run simulation'), findsNothing);
  });

  testWidgets('the review says when duplicates could not be checked', (
    WidgetTester tester,
  ) async {
    final Harness down = secOps(sampleData: false)
      ..backend.checkovExceptionsAvailable = false;
    await checkovInReview(tester, down);

    expect(
      find.text(
        'The Checkov copy is not available. Duplicates could not be checked.',
      ),
      findsOneWidget,
    );
    expect(find.text('Prepare entry'), findsOneWidget);
  });

  testWidgets('a second press while sending sends nothing', (
    WidgetTester tester,
  ) async {
    final Completer<void> gate = Completer<void>();
    final Harness h = secOps(sampleData: false)
      ..backend.register = (_) async {
        await gate.future;
        return http.Response('{}', 500);
      };
    await checkovInReview(tester, h);

    await tester.tap(find.text('Prepare entry'));
    await tester.pump();
    await tester.tap(find.text('Preparing…'), warnIfMissed: false);
    await tester.pump();
    // Leaving is refused while the answer is on its way.
    await browserBack(tester, '/exceptions', settle: false);
    expect(find.text('Preparing…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();

    expect(h.backend.registrations, hasLength(1));
    expect(find.text('Checkov: Not prepared'), findsOneWidget);
    expect(find.textContaining('Registered'), findsNothing);
  });

  testWidgets('a refusal for access shows the page without access', (
    WidgetTester tester,
  ) async {
    final Harness h = secOps()
      ..backend.register = (_) async =>
          http.Response('{"code":"forbidden","reference":"ref-1234"}', 403);
    await checkovInReview(tester, h);
    await press(tester, find.text('Run simulation'));

    expect(find.text('You do not have access to this page'), findsOneWidget);
  });

  testWidgets('the back of the browser goes from the review to the form, '
      'and from the form asks', (WidgetTester tester) async {
    final Harness h = secOps();
    await checkovInReview(tester, h);

    final List<Object?> history = recordHistory(tester);
    await browserBack(tester, '/exceptions');
    expect(find.text('Discard this exception?'), findsNothing);
    expect(field('Repository'), findsOneWidget);
    expect('${history.last}', contains('/exceptions/new'));

    await browserBack(tester, '/exceptions');
    expect(find.text('Discard this exception?'), findsOneWidget);
    expect(find.text('Your changes will be lost.'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field('Branch')).controller!.text, 'main');

    await browserBack(tester, '/exceptions');
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('There are no active exceptions'), findsOneWidget);
    expect(h.backend.registrations, isEmpty);
  });

  testWidgets('Cancel and the menu ask only when there is data', (
    WidgetTester tester,
  ) async {
    await open(tester, secOps());
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('There are no active exceptions'), findsOneWidget);

    await tester.tap(find.text('New exception'));
    await tester.pumpAndSettle();
    await chooseControl(tester, 'SC-AWS-S3-002');
    await fillCheckov(tester);
    await fillEnd(tester);
    await review(tester);
    await tester.tap(find.text('Controls'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this exception?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field('Repository'), findsOneWidget);
  });

  testWidgets('no value reaches the address, the history or the storage, and '
      'the form opens empty again', (WidgetTester tester) async {
    final Harness h = secOps();
    final List<Object?> history = recordHistory(tester);
    await open(tester, h);
    await chooseControl(tester, 'SC-AWS-S3-002');
    await fillCheckov(tester);
    await fillEnd(tester);
    await review(tester);
    await press(tester, find.text('Run simulation'));

    for (final String value in <String>[
      'S3-002',
      'sample-org',
      'ExampleQueue',
      'Accepted',
      '2027-01-25',
    ]) {
      expect('$history', isNot(contains(value)));
      expect('${h.browser.location}', isNot(contains(value)));
      expect(h.browser.pending ?? '', isNot(contains(value)));
      expect(h.browser.lastTool ?? '', isNot(contains(value)));
    }
    await tester.tap(find.text('Go to exceptions'));
    await tester.pumpAndSettle();
    expect(find.text('There are no active exceptions'), findsOneWidget);
    await tester.tap(find.text('New exception'));
    await tester.pumpAndSettle();
    expect(field('Control'), findsOneWidget);
    expect(
      tester.widget<TextField>(field('Expiry date')).controller!.text,
      isEmpty,
    );
  });

  testWidgets('an address with values is cleaned', (WidgetTester tester) async {
    final Harness h = secOps();
    await open(tester, h, path: '/exceptions');
    final List<Object?> history = recordHistory(tester);

    await browserBack(tester, '/exceptions/new?account=111111111111');

    expect(field('Control'), findsOneWidget);
    expect('${history.last}', isNot(contains('111111111111')));
  });

  testWidgets('the data goes with the session', (WidgetTester tester) async {
    final Harness h = secOps();
    await checkovInReview(tester, h);
    h.backend.refreshStatus = 400;
    h.now = h.now.add(const Duration(hours: 1));

    await tester.tap(find.text('Run simulation'));
    await tester.pump(const Duration(seconds: 1));

    expect(h.backend.registrations, isEmpty);
    expect(find.text('sample-org/sample-repository'), findsNothing);
  });

  for (final Size size in <Size>[const Size(360, 640), web]) {
    testWidgets('text at 200 % fits at ${size.width}', (
      WidgetTester tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, secOps(), size: size);
      await chooseControl(tester, 'SC-AWS-SQS-001');
      await press(tester, find.widgetWithText(CheckboxListTile, 'Hook'));
      await press(tester, find.widgetWithText(CheckboxListTile, 'Checkov'));
      await review(tester);
      expect(tester.takeException(), isNull);
      await fillHook(tester);
      await fillCheckov(tester, branch: '*', resource: '');
      await fillEnd(tester);
      await review(tester);
      expect(find.text('Run simulation'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await press(tester, find.text('Run simulation'));
      expect(tester.takeException(), isNull);
    });
  }
}
