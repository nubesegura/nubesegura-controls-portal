import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:controls_portal/api/api_client.dart';
import 'package:controls_portal/api/load_controller.dart';
import 'package:controls_portal/api/models.dart';
import 'package:controls_portal/api/registration.dart';
import 'package:controls_portal/api/registration_form.dart';
import 'package:controls_portal/api/registration_outcome.dart';
import 'package:controls_portal/session/return_address.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fakes.dart';

/// The cases the server tests read too.
final Map<String, Object?> cases = jsonDecode(
  File('../../tests/cases/registration.json').readAsStringSync(),
) as Map<String, Object?>;

Map<String, Object?> object(Object? value) => value! as Map<String, Object?>;

Iterable<Map<String, Object?>> group(String name) =>
    (cases[name]! as List<Object?>).map(object);

final Map<String, Object?> context = object(cases['context']);

/// The body of a case: its base with the changes.
Map<String, Object?> bodyOf(Map<String, Object?> one) {
  final Map<String, Object?> body = <String, Object?>{
    ...object(object(cases['bases'])[one['base']]),
    ...?one['set'] as Map<String, Object?>?,
  };
  (one['remove'] as List<Object?>?)?.forEach(body.remove);
  return body;
}

RegistrationRules rulesOn(String today, int maxDays) =>
    RegistrationRules.fromJson(
      registrationRules(today: today, maxDays: maxDays),
    )!;

/// A form on a signed-in session, with its list and catalog loaded.
Future<(Harness, RegistrationForm)> openForm({
  void Function(FakeBackend backend)? prepare,
}) async {
  final Harness h = Harness();
  h.backend
    ..registration = registrationRules()
    ..exceptions = <Object?>[]
    ..leftOut = 0
    ..controls = <Object?>[
      for (final Object? control in context['controls']! as List<Object?>)
        formControl(
          object(control)['id']! as String,
          (object(control)['engines']! as List<Object?>).cast<String>(),
          regions: (object(control)['regions']! as List<Object?>)
              .cast<String>(),
        ),
    ];
  prepare?.call(h.backend);
  await h.signedIn('/exceptions');
  final LoadController<Catalog> catalog = LoadController<Catalog>(
    h.api.catalog,
  );
  await catalog.load();
  final RegistrationForm form = RegistrationForm(
    api: h.api,
    catalog: catalog,
    sampleBuild: false,
    onUnsent: (_) {},
  )..open();
  await pumpEventQueue();
  return (h, form);
}

void fill(RegistrationForm form, Map<String, Object?> body) {
  form.selectControl(body['control_id'] as String?);
  if (Engine.named(body['engine']! as String) case final Engine engine
      when form.choosesEngines) {
    form.chooseEngine(engine, chosen: true);
  }
  for (final Field field in Field.values) {
    if (field == Field.controlId || field == Field.engine) continue;
    if (body[field.wire] case final String value) form.set(field, value);
  }
}

/// A form in review with a valid hook or Checkov case.
Future<(Harness, RegistrationForm)> inReview(
  String base, {
  void Function(FakeBackend backend)? prepare,
}) async {
  final (Harness h, RegistrationForm form) = await openForm(prepare: prepare);
  fill(form, object(object(cases['bases'])[base]));
  expect(await form.review(), isTrue);
  return (h, form);
}

void main() {
  test('the shared requests', () async {
    for (final Map<String, Object?> one in group('requests')) {
      if (one['server_only'] == true) continue;
      final Map<String, Object?> body = bodyOf(one);
      final (_, RegistrationForm form) = await openForm();
      fill(form, body);
      final String name = one['name']! as String;

      expect(
        <String>{
          for (final MapEntry<Field, Problem> p in form.problems.entries)
            '${p.key.wire}:${p.value.wire}',
        },
        <String>{
          for (final Object? error in one['errors']! as List<Object?>)
            '${object(error)['field']}:${object(error)['problem']}',
        },
        reason: name,
      );
      if ((one['errors']! as List<Object?>).isNotEmpty) continue;
      final Map<String, String> sent = requestBody(
        Engine.named(body['engine']! as String)!,
        body['control_id']! as String,
        <Field, String>{
          for (final Field field in Field.values) field: form.value(field),
        },
      );
      expect(sent, <String, Object?>{
        ...body,
        ...?one['normalized'] as Map<String, Object?>?,
      }, reason: name);
      if (one['warnings'] case final List<Object?> warnings
          when body['engine'] == 'checkov') {
        expect(
          <String>[
            for (final ScopeWarning w in scopeWarnings(<Field, String>{
              Field.branch: form.value(Field.branch),
              Field.resource: form.value(Field.resource),
            }))
              w == ScopeWarning.everyBranch ? 'every_branch' : 'every_resource',
          ],
          warnings,
          reason: name,
        );
      }
    }
  });

  test('the shared StackSet names', () {
    for (final Map<String, Object?> one in group('stack_names')) {
      final String sent = one['sent']! as String;
      final Problem? problem = scopeProblems(
        Engine.hook,
        <Field, String>{Field.stackName: sent},
        regions: const <String>[],
        wholeStack: true,
      )[Field.stackName];

      expect(problem?.wire, one['problem'], reason: '${one['name']}');
      if (one['stored'] != null) {
        expect(storedStackName(sent), one['stored'], reason: '${one['name']}');
      }
    }
  });

  test('the shared dates', () {
    for (final Map<String, Object?> one in group('dates')) {
      final RegistrationRules rules = rulesOn(
        one['today']! as String,
        one['max_days']! as int,
      );
      final String value = one['value']! as String;

      expect(
        dateProblem(value, rules)?.wire,
        one['problem'],
        reason: '${one['name']}',
      );
      if (one['days'] != null) {
        expect(
          daysCovered(value, rules),
          one['days'],
          reason: '${one['name']}',
        );
      }
    }
  });

  test('the shared quick durations, also on the last day of a month', () {
    const Map<QuickDuration, String> names = <QuickDuration, String>{
      QuickDuration.week: '1_week',
      QuickDuration.month: '1_month',
      QuickDuration.threeMonths: '3_months',
      QuickDuration.sixMonths: '6_months',
      QuickDuration.year: '1_year',
      QuickDuration.maximum: 'maximum',
    };
    for (final Map<String, Object?> one in group('durations')) {
      final Map<QuickDuration, String> offered = quickDurations(
        rulesOn(one['today']! as String, one['max_days']! as int),
      );

      expect(
        <Object?>[
          for (final MapEntry<QuickDuration, String> e in offered.entries)
            <String, String>{'duration': names[e.key]!, 'date': e.value},
        ],
        one['offered'],
        reason: '${one['name']}',
      );
    }
  });

  test('the shared duplicates', () {
    for (final Map<String, Object?> one in group('duplicates')) {
      final Map<String, Object?> body = bodyOf(one);
      final (Match match, String? expiresOn) = matchExceptions(
        body.cast<String, String>(),
        <ExceptionEntry>[ExceptionEntry.fromJson(one['existing'])],
        context['today']! as String,
      );

      expect(
        match,
        const <String, Match>{
          'new': Match.fresh,
          'duplicate': Match.duplicate,
          'replaces_expired': Match.replacesExpired,
        }[one['result']],
        reason: '${one['name']}',
      );
      expect(expiresOn, one['expires_on'], reason: '${one['name']}');
    }
  });

  test('without the new fields of the list there are no rules', () async {
    for (final Map<String, Object?>? rules in <Map<String, Object?>?>[
      null,
      registrationRules()..remove('last_date'),
      registrationRules()..['first_date'] = 'soon',
    ]) {
      final (_, RegistrationForm form) = await openForm(
        prepare: (FakeBackend b) => b.registration = rules,
      );

      expect(form.rules, isNull);
      expect(await form.review(), isFalse);
      expect(form.step, FormStep.editing);
    }
  });

  test('the date starts empty and a hand change drops the duration', () async {
    final (_, RegistrationForm form) = await openForm();
    expect(form.value(Field.expiresOn), isEmpty);
    expect(form.quick, isNull);
    expect(form.dirty, isFalse);

    form.pick(QuickDuration.month);
    expect(form.value(Field.expiresOn), '2027-01-25');
    expect(form.quick, QuickDuration.month);
    expect(form.dirty, isTrue);

    form.set(Field.expiresOn, '2027-01-26');
    expect(form.quick, isNull);

    form.pick(QuickDuration.year);
    expect(form.value(Field.expiresOn), '2027-01-26');
  });

  test('engines follow the control, its catalog and the server', () async {
    final (_, RegistrationForm form) = await openForm(
      prepare: (FakeBackend b) =>
          b.registration = registrationRules(checkov: 'unavailable'),
    );

    form.selectControl('SC-AWS-SQS-001');
    expect(form.offer(Engine.hook), EngineOffer.available);
    expect(form.offer(Engine.checkov), EngineOffer.unavailable);
    expect(form.engines, isEmpty);

    form.selectControl('SC-AWS-LAMBDA-002');
    expect(form.offer(Engine.checkov), EngineOffer.notChecked);
    expect(form.engines, <Engine>[Engine.hook]);
  });

  test('an engine whose catalog is down is not available', () async {
    final (_, RegistrationForm form) = await openForm(
      prepare: (FakeBackend b) => b.hookAvailable = false,
    );
    form.selectControl('SC-AWS-S3-002');

    expect(form.offer(Engine.hook), EngineOffer.unavailable);
    expect(form.engines, <Engine>[Engine.checkov]);
  });

  test('a change of control or engine drops what no longer applies', () async {
    final (_, RegistrationForm form) = await openForm();
    form.selectControl('SC-AWS-LAMBDA-002');
    form
      ..set(Field.region, 'us-west-2')
      ..set(Field.logicalId, 'ExampleFunction')
      ..set(Field.accountId, '111111111111');

    form.selectControl('SC-AWS-TAG-001');
    expect(form.value(Field.region), isEmpty);
    expect(form.value(Field.logicalId), isEmpty);
    expect(form.value(Field.accountId), '111111111111');

    form.selectControl('SC-AWS-SQS-001');
    form.chooseEngine(Engine.checkov, chosen: true);
    form.set(Field.repo, 'sample-org/sample-repository');
    form.chooseEngine(Engine.checkov, chosen: false);
    expect(form.value(Field.repo), isEmpty);

    form.selectControl('SC-AWS-S3-002');
    expect(form.value(Field.accountId), isEmpty);
    form.selectControl(null);
    expect(form.control, isNull);
  });

  test('a duplicate stops the review: Checkov always, hooks in sample '
      'mode', () async {
    Map<String, Object?> record(String base) => <String, Object?>{
      ...object(object(cases['bases'])[base]),
      'source': base == 'checkov' ? 'checkov' : 'hook',
      'expires_on': '2027-03-01',
    };
    for (final (String base, String mode, bool stops)
        in <(String, String, bool)>[
          ('checkov', 'real', true),
          ('hook_resource', 'sample', true),
          ('hook_resource', 'real', false),
        ]) {
      final (_, RegistrationForm form) = await openForm(
        prepare: (FakeBackend b) => b
          ..dataMode = mode
          ..exceptions = <Object?>[record(base)],
      );
      final Engine engine = base == 'checkov' ? Engine.checkov : Engine.hook;
      fill(form, object(object(cases['bases'])[base]));

      expect(await form.review(), !stops, reason: '$base $mode');
      expect(form.duplicateOf(engine), stops ? '2027-03-01' : null);
    }
  });

  test('a second confirmation sends nothing', () async {
    final Completer<void> gate = Completer<void>();
    final (Harness h, RegistrationForm form) = await inReview(
      'checkov',
      prepare: (FakeBackend b) => b.register = (_) async {
        await gate.future;
        return http.Response('{}', 500);
      },
    );

    final Future<void> first = form.confirm();
    await form.confirm();
    form.edit();
    expect(form.step, FormStep.review);
    gate.complete();
    await first;
    await form.confirm();

    expect(h.backend.registrations, hasLength(1));
    expect(form.step, FormStep.done);
    expect(form.outcomes[Engine.checkov], isA<RegistrationUnconfirmed>());
  });

  test('both engines send one request each with one date and reason', () async {
    final (Harness h, RegistrationForm form) = await openForm();
    fill(form, object(object(cases['bases'])['both_hook']));
    fill(form, object(object(cases['bases'])['both_checkov']));
    expect(await form.review(), isTrue);

    await form.confirm();

    final List<Map<String, Object?>> sent = h.backend.registrations.toList();
    expect(sent.map((Map<String, Object?> b) => b['engine']), <String>[
      'hook',
      'checkov',
    ]);
    expect(
      sent.map((Map<String, Object?> b) => b['expires_on']).toSet(),
      <String>{'2027-01-25'},
    );
    expect(sent.first.containsKey('repo'), isFalse);
    expect(
      h.backend.to(registrationsPath).first.headers['Content-Type'],
      startsWith('application/json'),
    );
    expect(form.dirty, isFalse);
  });

  test('a refusal for access empties the form', () async {
    final (_, RegistrationForm form) = await inReview(
      'checkov',
      prepare: (FakeBackend b) =>
          b.register = (_) async =>
              http.Response('{"code":"forbidden","reference":"ref-1234"}', 403),
    );

    await form.confirm();

    expect(form.denied, isTrue);
    expect(form.value(Field.repo), isEmpty);
  });

  test('nothing is sent when the session is over', () async {
    final (Harness h, RegistrationForm form) = await inReview('checkov');
    h.backend.refreshStatus = 400;
    h.now = h.now.add(const Duration(hours: 1));

    await form.confirm();

    expect(h.backend.registrations, isEmpty);
    expect(form.step, FormStep.review);
  });

  testWidgets('waits longer than the function has to answer', (
    WidgetTester tester,
  ) async {
    final Harness h = Harness();
    h.backend.register = (Map<String, Object?> body) async {
      await Future<void>.delayed(const Duration(seconds: 16));
      return http.Response(
        jsonEncode(<String, Object?>{
          'result': 'simulated',
          'engine': 'hook',
          'control_id': 'SC-AWS-TAG-001',
          'reference': 'ref-1234',
        }),
        200,
      );
    };
    await h.signedIn('/exceptions');
    RegistrationOutcome? outcome;
    unawaited(
      h.api
          .register(<String, String>{
            'engine': 'hook',
            'control_id': 'SC-AWS-TAG-001',
          })
          .then((RegistrationOutcome o) => outcome = o),
    );
    await tester.pump(const Duration(seconds: 17));

    expect(
      ApiClient.registrationTimeout,
      greaterThan(const Duration(seconds: 15)),
    );
    expect(outcome, isA<RegistrationAccepted>());
  });

  test('only the answers of the contract say what happened', () {
    const Map<String, String> hook = <String, String>{
      'engine': 'hook',
      'control_id': 'SC-AWS-TAG-001',
    };
    const Map<String, String> checkov = <String, String>{
      'engine': 'checkov',
      'control_id': 'SC-AWS-S3-002',
    };
    RegistrationOutcome read(
      int status,
      Map<String, Object?> body, [
      Map<String, String> request = hook,
    ]) => RegistrationOutcome.read(
      request,
      status,
      utf8.encode(jsonEncode(body)),
    );

    for (final (int status, String code, RefusalKind kind)
        in <(int, String, RefusalKind)>[
          (400, 'invalid_request', RefusalKind.invalid),
          (403, 'forbidden', RefusalKind.forbidden),
          (409, 'duplicate', RefusalKind.duplicate),
          (503, 'unavailable', RefusalKind.unavailable),
          (413, 'too_large', RefusalKind.tooLarge),
          (404, '', RefusalKind.blocked),
          (405, '', RefusalKind.blocked),
          (411, '', RefusalKind.blocked),
        ]) {
      final RegistrationOutcome outcome = read(status, <String, Object?>{
        'code': code,
      });
      expect((outcome as RegistrationRefused).kind, kind, reason: '$status');
    }
    expect(
      (read(429, <String, Object?>{
        'message': 'Too Many Requests',
      }) as RegistrationRefused).kind,
      RefusalKind.tooManyRequests,
    );
    for (final (int status, Map<String, Object?> body)
        in <(int, Map<String, Object?>)>[
          (403, <String, Object?>{'message': 'blocked country'}),
          (500, <String, Object?>{'code': 'error'}),
          (502, <String, Object?>{'code': 'not_confirmed'}),
          (503, <String, Object?>{}),
          (200, <String, Object?>{'result': 'other'}),
          (
            200,
            <String, Object?>{
              'result': 'registered',
              'engine': 'hook',
              'control_id': 'SC-AWS-TAG-002',
              'reference': 'ref-1234',
            },
          ),
        ]) {
      expect(
        read(status, body),
        isA<RegistrationUnconfirmed>(),
        reason: '$body',
      );
    }
    expect(
      RegistrationOutcome.read(hook, 502, utf8.encode('<html>')),
      isA<RegistrationUnconfirmed>(),
    );
    final RegistrationAccepted prepared = read(200, <String, Object?>{
      'result': 'prepared',
      'engine': 'checkov',
      'control_id': 'SC-AWS-S3-002',
      'reference': 'ref-1234',
      'entry': '- repo: "sample-org/sample-repository"\n',
      'repository_url': 'https://example.com/rules',
    }, checkov) as RegistrationAccepted;
    expect(prepared.result, RegistrationResult.prepared);
    expect(prepared.entry, startsWith('- repo'));
  });

  test('only the form returns to the form after a login', () {
    expect(safeReturnPath('/exceptions/new'), registrationPath);
    expect(safeReturnPath('/exceptions/new?account=1'), registrationPath);
    expect(safeReturnPath('/exceptions/other'), exceptionsPath);
  });
}
