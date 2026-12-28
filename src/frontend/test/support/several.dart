/// Submissions of several accounts and Regions.
library;

import 'package:controls_portal/api/load_controller.dart';
import 'package:controls_portal/api/models.dart';
import 'package:controls_portal/api/registration.dart';
import 'package:controls_portal/api/registration_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'form.dart';

String account(int i) => i < 10 ? '$i' * 12 : '$i'.padLeft(12, '0');

/// The real server, which accepts everything.
Harness serving() =>
    secOps(sampleData: false)
      ..backend.register = (Map<String, Object?> request) async =>
          succeeded(request);

/// The account of each request received, in order.
Iterable<Object?> sentAccounts(Harness h) => h.backend.registrations.map(
  (Map<String, Object?> b) => b['account_id'] ?? b['engine'],
);

Map<String, Object?> duplicateEntry(String account, String region) =>
    <String, Object?>{
      'source': 'hook',
      'control_id': 'SC-AWS-LAMBDA-002',
      'account_id': account,
      'region': region,
      'stack_name': 'example-stack',
      'logical_id': 'ExampleFunction',
      'expires_on': '2027-03-01',
    };

/// A form filled for [accounts] x [regions], in review unless said otherwise.
Future<(Harness, RegistrationForm)> severalForm({
  required int accounts,
  List<String> regions = const <String>['us-east-2'],
  bool checkov = false,
  bool sample = false,
  int duplicates = 0,
  bool review = true,
}) async {
  final Harness h = serving();
  h.backend
    ..dataMode = sample ? 'sample' : 'real'
    ..controls = <Object?>[
      formControl(
        'SC-AWS-LAMBDA-002',
        <String>['hook', if (checkov) 'checkov'],
        regions: <String>['us-east-1', 'us-east-2', 'us-west-2'],
      ),
      formControl('SC-AWS-TAG-001', <String>['hook']),
      formControl('SC-AWS-S3-002', <String>['checkov']),
    ]
    ..exceptions = <Object?>[
      for (int i = 1; i <= duplicates; i++)
        duplicateEntry(account(i), 'us-east-2'),
    ];
  await h.signedIn('/exceptions');
  final LoadController<Catalog> catalog = LoadController<Catalog>(
    h.api.catalog,
  );
  await catalog.load();
  final RegistrationForm form = RegistrationForm(
    api: h.api,
    catalog: catalog,
    sampleBuild: sample,
    onUnsent: (_) {},
  )..open();
  await pumpEventQueue();
  form.selectControl('SC-AWS-LAMBDA-002');
  if (checkov) {
    form
      ..chooseEngine(Engine.hook, chosen: true)
      ..chooseEngine(Engine.checkov, chosen: true)
      ..set(Field.repo, 'sample-org/sample-repository')
      ..set(Field.branch, 'main');
  }
  for (int i = 1; i <= accounts; i++) {
    form
      ..set(Field.accountId, account(i))
      ..addAccount();
  }
  for (final String region in regions) {
    form.chooseRegion(region, chosen: true);
  }
  form
    ..set(Field.stackName, 'example-stack')
    ..set(Field.logicalId, 'ExampleFunction')
    ..pick(QuickDuration.month)
    ..set(Field.reason, 'Accepted while it is moved');
  if (review) expect(await form.review(), isTrue);
  return (h, form);
}

/// Two accounts and two Regions on screen, up to the review; the second
/// account is left in its field.
Future<void> severalToReview(
  WidgetTester tester,
  Harness h, {
  bool checkov = false,
  Size size = web,
  ThemeMode mode = ThemeMode.system,
}) async {
  if (checkov) {
    h.backend.controls = <Object?>[
      formControl(
        'SC-AWS-SQS-001',
        <String>['hook', 'checkov'],
        title: 'Encrypted queues',
        regions: <String>['us-east-1', 'us-east-2'],
      ),
    ];
  }
  await open(tester, h, size: size, mode: mode);
  await severalFilled(tester, checkov: checkov);
  await review(tester);
}

Future<void> severalFilled(WidgetTester tester, {bool checkov = false}) async {
  await chooseControl(tester, checkov ? 'SC-AWS-SQS-001' : 'SC-AWS-LAMBDA-002');
  if (checkov) {
    await press(tester, find.widgetWithText(CheckboxListTile, 'Hook'));
    await press(tester, find.widgetWithText(CheckboxListTile, 'Checkov'));
  }
  await addAccount(tester, account(1));
  await type(tester, 'Account ID', account(2));
  await pressRegion(tester, 'us-east-1');
  await pressRegion(tester, 'us-east-2');
  await type(tester, 'Stack name', 'example-stack');
  await type(tester, 'Logical ID', 'ExampleFunction');
  if (checkov) await fillCheckov(tester);
  await fillEnd(tester);
}
