import 'package:controls_portal/api/control_query.dart';
import 'package:controls_portal/api/models.dart';
import 'package:controls_portal/l10n/app_localizations_en.dart';
import 'package:controls_portal/ui/labels.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  final List<Control> samples = sampleControls().map(Control.fromJson).toList();

  List<String> ids(ControlQuery query) =>
      query.apply(samples).map((Control control) => control.id).toList()
        ..sort();

  test('the search reads ID, title, description and Security Hub control', () {
    expect(ids(const ControlQuery(text: 'lambda-002')), <String>[
      'SC-AWS-LAMBDA-002',
    ]);
    expect(ids(const ControlQuery(text: 'BLOCK PUBLIC')), <String>[
      'SC-AWS-S3-001',
    ]);
    expect(ids(const ControlQuery(text: 'availability zones')), <String>[
      'SC-AWS-LAMBDA-002',
    ]);
    expect(ids(const ControlQuery(text: 's3.14')), <String>['SC-AWS-S3-002']);
  });

  test('every selected filter must be met', () {
    expect(ids(const ControlQuery(service: 'S3', engine: 'hook')), <String>[
      'SC-AWS-S3-001',
    ]);
    expect(
      ids(const ControlQuery(severity: ControlQuery.noEquivalent)),
      <String>['SC-AWS-TAG-001'],
    );
    expect(ids(const ControlQuery(environment: 'prod')), hasLength(4));
    expect(ids(const ControlQuery(service: 'S3', severity: 'MEDIUM')), isEmpty);
  });

  test('a control only in dev is left out of prod', () {
    const Control devOnly = Control(
      id: 'SC-AWS-S3-009',
      title: 'Sample',
      engines: <String>['hook'],
      environments: <String>['dev'],
    );

    expect(
      const ControlQuery(environment: 'prod').apply(<Control>[devOnly]),
      isEmpty,
    );
    expect(
      const ControlQuery(environment: 'dev').apply(<Control>[devOnly]),
      hasLength(1),
    );
  });

  test('the query goes to the address and comes back', () {
    const ControlQuery query = ControlQuery(
      text: 'a & b',
      service: 'S3',
      environment: 'prod',
    );
    final ControlQuery read = ControlQuery.fromUri(Uri.parse(query.location()));

    expect(read.location(), query.location());
    expect(read.text, 'a & b');
    expect(read.filterCount, 2);
    expect(const ControlQuery().location(), '/controls');
    expect(
      const ControlQuery(engine: 'hook').location('SC-AWS-S3-001'),
      '/controls/SC-AWS-S3-001?engine=hook',
    );
  });

  test('300 controls are filtered in 500 ms or less', () {
    final List<Control> many = <Control>[
      for (int i = 0; i < 300; i++)
        Control(
          id: 'SC-AWS-S3-${'$i'.padLeft(3, '0')}',
          title: 'Sample control $i',
          description: 'A long description of what is checked. ' * 10,
          engines: const <String>['hook'],
        ),
    ];
    final Stopwatch watch = Stopwatch()..start();

    final List<Control> found = const ControlQuery(
      text: 'sample control 29',
      service: 'S3',
    ).apply(many);

    expect(watch.elapsedMilliseconds, lessThan(500));
    expect(found, hasLength(11));
  });

  test('the resource types of a control, or that it is Terraform only', () {
    final AppLocalizationsEn l10n = AppLocalizationsEn();
    Map<String, Object?> record(Map<String, Object?> resources) =>
        <String, Object?>{
          ...sampleControls().first! as Map<String, Object?>,
          'resources': resources,
        };
    final Object terraform = <String, Object?>{
      'type': 'aws_default_security_group',
      'logical_id': 'example',
      'required_properties': <String>[],
    };

    for (final Map<String, Object?> resources in <Map<String, Object?>>[
      <String, Object?>{'terraform': terraform},
      <String, Object?>{'terraform': terraform, 'cloudformation': null},
    ]) {
      final Control control = Control.fromJson(record(resources));
      expect(resourceTypesLabel(l10n, control), 'Terraform only');
    }
    const Control several = Control(
      id: 'SC-AWS-S3-009',
      title: 'Sample',
      engines: <String>['hook'],
      cloudFormationTypes: <String>['AWS::S3::Bucket', 'AWS::S3::BucketPolicy'],
    );
    expect(
      resourceTypesLabel(l10n, several),
      'AWS::S3::Bucket, AWS::S3::BucketPolicy',
    );
    expect(several.service, 'S3');
  });
}
