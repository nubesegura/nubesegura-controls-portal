/// Drives the form of a new exception on screen.
library;

import 'dart:convert';

import 'package:controls_portal/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const Size phone = Size(412, 915);
const Size web = Size(1280, 800);

/// Fake controls: one per engine and one with both.
final List<Object?> formControls = <Object?>[
  formControl(
    'SC-AWS-LAMBDA-002',
    <String>['hook'],
    title: 'Functions in two zones',
    regions: <String>['us-east-1', 'us-east-2'],
  ),
  formControl('SC-AWS-S3-002', <String>['checkov'], title: 'Encrypted buckets'),
  formControl('SC-AWS-SQS-001', <String>[
    'hook',
    'checkov',
  ], title: 'Encrypted queues'),
  formControl('SC-AWS-TAG-001', <String>['hook'], title: 'Required tags'),
];

Harness secOps({bool sampleData = true}) {
  final Harness h = Harness(sampleData: sampleData)
    ..now = DateTime.utc(2026, 12, 25, 12);
  h.backend
    ..canViewExceptions = true
    ..controls = formControls
    ..exceptions = <Object?>[]
    ..leftOut = 0
    ..registration = registrationRules()
    ..dataMode = sampleData ? 'sample' : 'real';
  return h;
}

Future<void> open(
  WidgetTester tester,
  Harness h, {
  String path = '/exceptions/new',
  Size size = web,
  ThemeMode mode = ThemeMode.system,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await h.signedIn(path);
  await tester.pumpWidget(h.app(mode));
  await tester.pumpAndSettle();
}

AppLocalizations words(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).first));

Finder field(String label) => find.widgetWithText(TextField, label);

/// Scrolls to it first, as a user would.
Future<void> press(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await tester.pumpAndSettle();
}

Future<void> chooseControl(WidgetTester tester, String id) async {
  await type(tester, 'Control', id);
  await press(tester, find.textContaining('$id  '));
}

Future<void> pressRegion(WidgetTester tester, String region) =>
    press(tester, find.widgetWithText(CheckboxListTile, region));

Future<void> addAccount(WidgetTester tester, String account) async {
  await type(tester, 'Account ID', account);
  await press(tester, find.widgetWithText(OutlinedButton, 'Add'));
}

Future<void> fillHook(WidgetTester tester, {bool region = true}) async {
  await type(tester, 'Account ID', '111111111111');
  if (region) await pressRegion(tester, 'us-east-2');
  await type(tester, 'Stack name', 'example-stack');
  if (field('Logical ID').evaluate().isNotEmpty) {
    await type(tester, 'Logical ID', 'ExampleQueue');
  }
}

Future<void> fillCheckov(
  WidgetTester tester, {
  String branch = 'main',
  String resource = 'AWS::SQS::Queue.ExampleQueue',
}) async {
  await type(tester, 'Repository', 'sample-org/sample-repository');
  await type(tester, 'Branch', branch);
  if (resource.isNotEmpty) {
    await type(tester, 'Resource (optional)', resource);
  }
}

Future<void> fillEnd(WidgetTester tester) async {
  await press(tester, find.text('1 month'));
  await type(tester, 'Reason', 'Accepted while it is moved');
}

Future<void> review(WidgetTester tester) =>
    press(tester, find.widgetWithText(FilledButton, 'Review exception'));

/// The entry the server answers: quotes and backslashes escaped, to be copied
/// as it is.
const String sentEntry =
    '- repo: "sample-org/sample-repository"\n'
    '  branch: "main"\n'
    '  control: "SC-AWS-SQS-001"\n'
    '  reason: "Accepted while it is \\"moved\\""\n'
    '  expires: "2027-01-25"\n';
const String rulesRepository = 'https://github.com/sample-org/rules';

http.Response answer(int status, Map<String, Object?> body) => http.Response(
  jsonEncode(<String, Object?>{'reference': 'ref-1234', ...body}),
  status,
);

http.Response accepted(Map<String, Object?> request, String result) =>
    answer(200, <String, Object?>{
      'result': result,
      'engine': request['engine'],
      'control_id': request['control_id'],
      'expires_on': request['expires_on'],
      if (result == 'prepared') ...<String, Object?>{
        'entry': sentEntry,
        'repository_url': rulesRepository,
      },
    });

/// The real server when both engines work.
http.Response succeeded(Map<String, Object?> request) =>
    accepted(request, request['engine'] == 'hook' ? 'registered' : 'prepared');

/// Fills the form for [engines] of the control with both, and confirms.
Future<void> submit(
  WidgetTester tester,
  Harness h, {
  List<String> engines = const <String>['Hook', 'Checkov'],
  Size size = web,
  ThemeMode mode = ThemeMode.system,
}) async {
  await open(tester, h, size: size, mode: mode);
  await chooseControl(tester, 'SC-AWS-SQS-001');
  for (final String engine in engines) {
    await press(tester, find.widgetWithText(CheckboxListTile, engine));
  }
  if (engines.contains('Hook')) await fillHook(tester);
  if (engines.contains('Checkov')) await fillCheckov(tester);
  await fillEnd(tester);
  await review(tester);
  await press(tester, find.byType(FilledButton).last);
}
