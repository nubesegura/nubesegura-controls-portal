import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:controls_portal/api/api_client.dart';
import 'package:controls_portal/app/app.dart';
import 'package:controls_portal/config/app_config.dart';
import 'package:controls_portal/session/browser.dart';
import 'package:controls_portal/session/session.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const String site = 'https://portal.example.com';
const String registrationsPath = '/api/exception-registrations';

/// The rules of the form as the server sends them on [today].
Map<String, Object?> registrationRules({
  String today = '2026-12-25',
  int maxDays = 180,
  List<String> stackControls = const <String>[
    'SC-AWS-TAG-001',
    'SC-AWS-TAG-002',
  ],
  String hook = 'available',
  String checkov = 'available',
}) => <String, Object?>{
  'first_date': today,
  'last_date': DateTime.parse('${today}T00:00:00Z')
      .add(Duration(days: maxDays))
      .toIso8601String()
      .substring(0, 10),
  'max_days': maxDays,
  'stack_controls': stackControls,
  'engines': <String, String>{'hook': hook, 'checkov': checkov},
};

/// A control of the catalog, as far as the form reads it.
Map<String, Object?> formControl(
  String id,
  List<String> engines, {
  String title = 'Example control',
  List<String> regions = const <String>['us-east-2'],
}) => <String, Object?>{
  'id': id,
  'title': title,
  'description': 'What it checks.',
  'prevents': 'What it avoids.',
  'engines': engines,
  'environments': <String>['dev', 'prod'],
  'regions': engines.contains('hook') ? regions : <String>[],
  'resources': <String, Object?>{},
  'examples': <String, Object?>{},
  'security_hub': null,
};

/// A Google Cloud control as the publisher builds it: no Security Hub, Terraform
/// only, and a conforming example of another resource type.
Map<String, Object?> googleControl(
  String id, {
  String title = 'Example control',
  String? severity,
}) => <String, Object?>{
  ...formControl(id, <String>['checkov'], title: title),
  'severity': ?severity,
  'resources': <String, Object?>{
    'terraform': <String, Object?>{
      'type': 'google_example_resource',
      'logical_id': 'example',
      'required_properties': <String>[],
    },
  },
  'examples': <String, Object?>{
    'terraform': <String, Object?>{
      'compliant': 'resource "google_example_other" "example" {}',
      'non_compliant': 'resource "google_example_resource" "example" {}',
    },
  },
};

class FakeBrowser implements Browser {
  FakeBrowser([String address = '$site/']) : location = Uri.parse(address);

  @override
  Uri location;
  String? pending;
  Uri? left;
  Uri? opened;
  bool asksBeforeLeaving = false;

  /// Whether it still asked when the page was last left.
  bool? askedWhenLeft;

  @override
  void askBeforeLeaving({required bool ask}) => asksBeforeLeaving = ask;

  @override
  void openTab(Uri address) => opened = address;

  @override
  void replaceAddress(Uri address) => location = address;

  @override
  void leaveTo(Uri address) {
    left = address;
    askedWhenLeft = asksBeforeLeaving;
  }

  @override
  String? readPending() => pending;

  @override
  void writePending(String value) => pending = value;

  @override
  void clearPending() => pending = null;

  String? lastTool;

  @override
  String? readLastTool() => lastTool;

  @override
  void writeLastTool(String tool) => lastTool = tool;

  int announced = 0;
  void Function()? elsewhere;

  @override
  void announceSignOut() => announced++;

  @override
  void onSignOutElsewhere(void Function() listener) => elsewhere = listener;
}

/// Login service and API in memory.
class FakeBackend {
  bool canViewExceptions = false;
  int catalogStatus = 200;
  int exceptionsStatus = 200;
  int refreshStatus = 200;
  bool hookAvailable = true;

  /// The source of the Checkov exceptions, not of its controls.
  bool checkovExceptionsAvailable = true;
  int leftOut = 2;

  /// Replaces the generated exceptions.
  List<Object?>? exceptions;
  String? nonce;
  bool revokeFails = false;
  String? tokenBody;
  Completer<void>? tokenGate;
  int exceptionCount = 1;
  String hookPublishedAt = '2026-01-15T12:00:00Z';
  String checkovPublishedAt = '2026-01-14T09:30:00Z';

  /// The rules of the form; absent from the list when null.
  Map<String, Object?>? registration;
  String dataMode = 'sample';

  /// Answers a registration; by default, a simulation.
  Future<http.Response> Function(Map<String, Object?> body)? register;

  /// The bodies of the registrations received.
  Iterable<Map<String, Object?>> get registrations =>
      to(registrationsPath)
          .map((http.Request r) => jsonDecode(r.body) as Map<String, Object?>);

  /// Replaces the two controls of the catalog.
  List<Object?>? controls;
  final List<http.Request> requests = <http.Request>[];
  int issued = 0;

  late final http.Client client = MockClient(_handle);

  Iterable<http.Request> to(String path) =>
      requests.where((http.Request r) => r.url.path == path);

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    switch (request.url.path) {
      case '/oauth2/revoke':
        if (revokeFails) throw http.ClientException('offline');
        return http.Response('', 200);
      case '/oauth2/token':
        await tokenGate?.future;
        if (tokenBody != null) return http.Response(tokenBody!, 200);
        final bool refresh =
            request.bodyFields['grant_type'] == 'refresh_token';
        if (refresh && refreshStatus != 200) {
          return http.Response('{}', refreshStatus);
        }
        issued++;
        final String claims = base64Url.encode(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'nonce': nonce,
              'cognito:username': 'IdentityCenter_sample.user',
              'n': issued,
            }),
          ),
        );
        return _json(<String, Object?>{
          'id_token': 'header.$claims.signature',
          'expires_in': 300,
          if (!refresh) 'refresh_token': 'refresh-1',
        });
      case '/api/catalog':
        if (catalogStatus != 200) return _failure(catalogStatus);
        return _json(<String, Object?>{
          'data_mode': dataMode,
          'can_view_exceptions': canViewExceptions,
          'sources': _sources(),
          'controls':
              controls ??
              <Object?>[
                _control('SC-AWS-TAG-001', 'Required tags', null),
                _control('SC-AWS-EKS-002', 'Supported version', 'HIGH'),
              ],
        });
      case '/api/exceptions':
        if (exceptionsStatus != 200) return _failure(exceptionsStatus);
        return _json(<String, Object?>{
          'data_mode': dataMode,
          'registration': ?registration,
          'sources': _sources(checkov: checkovExceptionsAvailable),
          'exceptions':
              exceptions ??
              <Object?>[
                for (int i = 1; i <= exceptionCount; i++)
                  <String, Object?>{
                    'source': 'checkov',
                    'control_id': 'SC-AWS-S3-${'$i'.padLeft(3, '0')}',
                    'expires_on': '2030-01-02',
                  },
              ],
        });
      case registrationsPath:
        final Map<String, Object?> body =
            jsonDecode(request.body) as Map<String, Object?>;
        return await register?.call(body) ??
            _json(<String, Object?>{
              'result': 'simulated',
              'engine': body['engine'],
              'control_id': body['control_id'],
              'expires_on': body['expires_on'],
              'reference': 'ref-1234',
            });
      default:
        return http.Response('', 200);
    }
  }

  List<Object?> _sources({bool checkov = true}) => <Object?>[
    <String, Object?>{
      'source': 'hook',
      'status': hookAvailable ? 'available' : 'unavailable',
      'records_left_out': hookAvailable ? leftOut : 0,
      'published_at': hookPublishedAt,
    },
    // The samples have both engines.
    if (controls != null || exceptions != null)
      <String, Object?>{
        'source': 'checkov',
        'status': checkov ? 'available' : 'unavailable',
        'records_left_out': 0,
        'published_at': checkovPublishedAt,
      },
  ];

  Map<String, Object?> _control(String id, String title, String? severity) =>
      <String, Object?>{
        'id': id,
        'title': title,
        'description': 'What it checks.',
        'prevents': 'What it avoids.',
        'engines': <String>['hook'],
        'environments': <String>['dev', 'prod'],
        'regions': <String>['us-east-2'],
        'resources': <String, Object?>{},
        'examples': <String, Object?>{},
        'security_hub': severity == null
            ? null
            : <String, String>{'control': 'X.1', 'severity': severity},
      };

  http.Response _json(Object body) => http.Response(jsonEncode(body), 200);

  http.Response _failure(int status) => http.Response(
    jsonEncode(<String, String>{'code': 'error', 'reference': 'ref-1234'}),
    status,
  );
}

/// The records of `samples/exceptions`, with dates from [now] as the server
/// computes them.
List<Object?> sampleExceptions(DateTime now) => <Object?>[
  for (final String source in <String>['hook', 'checkov'])
    for (final Object? record
        in (jsonDecode(
              File('../../samples/exceptions/exceptions-$source.json')
                  .readAsStringSync(),
            ) as Map<String, Object?>)['records']!
            as List<Object?>)
      <String, Object?>{
        ...record! as Map<String, Object?>,
        'expires_on': now
            .add(
              Duration(
                days:
                    (record as Map<String, Object?>)['expires_in_days']! as int,
              ),
            )
            .toIso8601String()
            .substring(0, 10),
      }..remove('expires_in_days'),
];

/// The controls of `samples/catalog`, merged by ID as the server does.
List<Object?> sampleControls() {
  final Map<Object?, Map<String, Object?>> byId =
      <Object?, Map<String, Object?>>{};
  for (final String source in <String>['hook', 'checkov']) {
    final Map<String, Object?> document = jsonDecode(
      File('../../samples/catalog/catalog-$source.json').readAsStringSync(),
    ) as Map<String, Object?>;
    for (final Object? record in document['records']! as List<Object?>) {
      final Map<String, Object?> fields = record! as Map<String, Object?>;
      final Map<String, Object?>? first = byId[fields['id']];
      byId[fields['id']] = first == null
          ? fields
          : <String, Object?>{
              ...first,
              'engines': <Object?>[
                ...first['engines']! as List<Object?>,
                ...fields['engines']! as List<Object?>,
              ],
            };
    }
  }
  return byId.values.toList();
}

/// The text is shown in full and on screen: all the lines it needs at the width
/// it is given, none of them dropped or clipped.
void expectShownWhole(WidgetTester tester, Finder text) {
  final RenderParagraph shown = tester.renderObject<RenderParagraph>(text);
  final TextPainter needed = TextPainter(
    text: shown.text,
    textDirection: shown.textDirection,
    textScaler: shown.textScaler,
  )..layout(maxWidth: shown.constraints.maxWidth);
  addTearDown(needed.dispose);
  expect(shown.size.height, greaterThanOrEqualTo(needed.height));
  final Rect screen = Offset.zero & tester.view.physicalSize;
  expect(screen.expandToInclude(tester.getRect(text)), screen);
}

class Harness {
  Harness({String address = '$site/', this.sampleData = true})
    : browser = FakeBrowser(address);

  /// What the configuration of the site says of its data.
  final bool sampleData;

  final FakeBrowser browser;
  final FakeBackend backend = FakeBackend();
  DateTime now = DateTime.utc(2026, 1, 1);

  late final Session session = Session(
    config: AppConfig(
      loginBase: Uri.parse('https://login.example.com'),
      clientId: 'example-client',
      sampleData: sampleData,
    ),
    browser: browser,
    client: backend.client,
    now: () => now,
  );

  late final ApiClient api = ApiClient(
    session: session,
    client: backend.client,
  );

  Widget app([ThemeMode mode = ThemeMode.system]) =>
      PortalApp(session: session, api: api, themeMode: mode);

  /// Comes back from the login to the pending screen, as the browser would.
  Future<void> completeLogin() async {
    final Uri authorize = browser.left!;
    backend.nonce = authorize.queryParameters['nonce'];
    browser.location = Uri.parse(
      '$site/?code=abc&state=${authorize.queryParameters['state']}',
    );
    await session.start();
  }

  Future<void> signedIn([String fragment = '/controls']) async {
    browser.location = Uri.parse('$site/#$fragment');
    await session.start();
    await completeLogin();
  }
}
