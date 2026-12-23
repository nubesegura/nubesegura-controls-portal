import 'package:controls_portal/api/exception_query.dart';
import 'package:controls_portal/api/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  final DateTime now = DateTime.utc(2026, 1, 1, 12);

  ExceptionEntry until(String date) => ExceptionEntry(
    source: 'checkov',
    controlId: 'SC-AWS-S3-001',
    expiresOn: date,
  );

  test('the expiry day counts until it ends in UTC', () {
    final ExceptionEntry entry = until('2026-01-01');

    final DateTime lastMinute = DateTime.utc(2026, 1, 1, 23, 59);
    expect(daysLeft(entry, lastMinute), 0);
    expect(isExpired(entry, lastMinute), isFalse);
    expect(expiresSoon(entry, lastMinute), isTrue);
    expect(isExpired(entry, DateTime.utc(2026, 1, 2)), isTrue);
    expect(expiresSoon(entry, DateTime.utc(2026, 1, 2)), isFalse);
  });

  test('30 days or less expires soon, 31 does not', () {
    expect(daysLeft(until('2026-01-31'), now), 30);
    expect(expiresSoon(until('2026-01-31'), now), isTrue);
    expect(expiresSoon(until('2026-02-01'), now), isFalse);
  });

  final List<ExceptionEntry> entries = sampleExceptions(now)
      .map(ExceptionEntry.fromJson)
      .toList();

  List<String> ids(ExceptionQuery query) => <String>[
    for (final ExceptionEntry entry in query.apply(entries, now))
      entry.controlId,
  ];

  test('expired ones only show with their state', () {
    expect(ids(const ExceptionQuery()), hasLength(5));
    expect(ids(const ExceptionQuery(state: ExceptionState.expired)), <String>[
      'SC-AWS-S3-001',
    ]);
  });

  test('every filter and the text must be met', () {
    const ExceptionQuery query = ExceptionQuery();

    expect(ids(query.withSource('checkov')), hasLength(3));
    expect(ids(query.withAccount('111111111111')), <String>['SC-AWS-TAG-001']);
    expect(ids(query.withControl('SC-AWS-S3-002')), <String>['SC-AWS-S3-002']);
    expect(
      ids(query.withRepository('sample-org/sample-repository')),
      hasLength(3),
    );
    expect(ids(query.withText('examplefunction')), <String>[
      'SC-AWS-LAMBDA-002',
    ]);
    expect(
      ids(query.withText('examplefunction').withSource('checkov')),
      isEmpty,
    );
    expect(query.withText('a').withSource('hook').filterCount, 1);
  });
}
