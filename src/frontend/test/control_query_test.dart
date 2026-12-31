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

  group('resource type and platform', () {
    Control control(String id, {String? cfn, String? terraform}) => Control(
      id: id,
      title: 'Example control',
      engines: const <String>['checkov'],
      cloudFormationTypes: <String>[?cfn],
      resources: <String, ToolResource>{
        if (terraform != null)
          'terraform': ToolResource(
            type: terraform,
            logicalId: 'example',
            requiredProperties: const <String>[],
          ),
      },
    );
    final List<Control> mixed = <Control>[
      control('SC-AWS-S3-001', cfn: 'AWS::S3::Bucket', terraform: 'aws_s3'),
      control('SC-AWS-S3-002', cfn: 'AWS::S3::Bucket'),
      control('SC-AWS-EC2-001', terraform: 'aws_default_security_group'),
      control('SC-AWS-DEMO-001', cfn: 'AWS::IAM::Role'),
      control('SC-GCP-DEMO-001', terraform: 'google_example_resource'),
      control('SC-GCP-OTHER-002', terraform: 'google_other_resource'),
      control('SC-AWS-TAG-001'),
    ];

    test(
      'the filter takes the CloudFormation type, else the Terraform one',
      () {
        List<String> found(String type) => <String>[
          for (final Control match in ControlQuery(
            resourceType: type,
          ).apply(mixed))
            match.id,
        ];

        expect(found('AWS::S3::Bucket'), <String>[
          'SC-AWS-S3-001',
          'SC-AWS-S3-002',
        ]);
        expect(found('aws_default_security_group'), <String>['SC-AWS-EC2-001']);
        expect(found('aws_s3'), isEmpty);
      },
    );

    test('the resource type goes to the address and comes back', () {
      const ControlQuery query = ControlQuery(
        service: 'S3',
        resourceType: 'AWS::S3::Bucket',
      );
      final ControlQuery read = ControlQuery.fromUri(
        Uri.parse(query.location()),
      );

      expect(read.resourceType, 'AWS::S3::Bucket');
      expect(read.location(), query.location());
      expect(read.filterCount, 2);
      expect(
        read.withText('a').withEngine('hook').resourceType,
        'AWS::S3::Bucket',
      );
    });

    test('services follow the platform, and types also the service', () {
      expect(const ControlQuery().services(mixed), <String>[
        'DEMO',
        'EC2',
        'OTHER',
        'S3',
        'TAG',
      ]);
      expect(const ControlQuery(cloud: 'GCP').services(mixed), <String>[
        'DEMO',
        'OTHER',
      ]);
      expect(const ControlQuery(service: 'DEMO').resourceTypes(mixed), <String>[
        'AWS::IAM::Role',
        'google_example_resource',
      ]);
      expect(const ControlQuery(cloud: 'AWS').resourceTypes(mixed), <String>[
        'AWS::IAM::Role',
        'AWS::S3::Bucket',
        'aws_default_security_group',
      ]);
    });

    test('a change of platform or service clears what depends on it', () {
      const ControlQuery query = ControlQuery(
        cloud: 'AWS',
        service: 'S3',
        resourceType: 'AWS::S3::Bucket',
      );

      expect(query.withCloud('GCP').service, isNull);
      expect(query.withCloud('GCP').resourceType, isNull);
      expect(query.withService('DEMO').cloud, 'AWS');
      expect(query.withService('DEMO').resourceType, isNull);
      expect(query.withResourceType(null).service, 'S3');
    });

    test('choosing the selected platform or service again clears nothing', () {
      const ControlQuery query = ControlQuery(
        cloud: 'AWS',
        service: 'S3',
        resourceType: 'AWS::S3::Bucket',
      );

      expect(query.withCloud('AWS'), same(query));
      expect(query.withService('S3'), same(query));
    });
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
