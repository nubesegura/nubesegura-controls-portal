import '../session/return_address.dart';
import 'models.dart';

/// The search and filters of the list, as they are written in the address.
class ControlQuery {
  const ControlQuery({
    this.text = '',
    this.cloud,
    this.service,
    this.engine,
    this.environment,
    this.severity,
  });

  factory ControlQuery.fromUri(Uri uri) {
    final Map<String, String> values = uri.queryParameters;
    String? filter(String key) {
      final String? value = values[key];
      return value == null || value.isEmpty ? null : value;
    }

    return ControlQuery(
      text: values['q'] ?? '',
      cloud: filter('cloud'),
      service: filter('service'),
      engine: filter('engine'),
      environment: filter('env'),
      severity: filter('severity'),
    );
  }

  /// The severity filter of the controls without a Security Hub equivalent.
  static const String noEquivalent = 'NONE';

  final String text;
  final String? cloud;
  final String? service;
  final String? engine;
  final String? environment;
  final String? severity;

  int get filterCount =>
      <String?>[cloud, service, engine, environment, severity].nonNulls.length;

  bool get isEmpty => text.isEmpty && filterCount == 0;

  ControlQuery withText(String value) => ControlQuery(
    text: value,
    cloud: cloud,
    service: service,
    engine: engine,
    environment: environment,
    severity: severity,
  );

  ControlQuery withCloud(String? value) => ControlQuery(
    text: text,
    cloud: value,
    service: service,
    engine: engine,
    environment: environment,
    severity: severity,
  );

  ControlQuery withService(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: value,
    engine: engine,
    environment: environment,
    severity: severity,
  );

  ControlQuery withEngine(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    engine: value,
    environment: environment,
    severity: severity,
  );

  ControlQuery withEnvironment(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    engine: engine,
    environment: value,
    severity: severity,
  );

  ControlQuery withSeverity(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    engine: engine,
    environment: environment,
    severity: value,
  );

  /// The controls that meet the text and every filter, in the given order.
  List<Control> apply(List<Control> controls) {
    final String needle = text.trim().toLowerCase();
    return controls.where((Control control) {
      return (cloud == null || control.cloud == cloud) &&
          (service == null || control.service == service) &&
          (engine == null || control.engines.contains(engine)) &&
          (environment == null || control.environments.contains(environment)) &&
          (severity == null ||
              (control.severity ?? noEquivalent) == severity) &&
          (needle.isEmpty ||
              <String?>[
                control.id,
                control.title,
                control.description,
                control.securityHubControl,
              ].nonNulls.any(
                (String field) => field.toLowerCase().contains(needle),
              ));
    }).toList();
  }

  /// The address of the list, or of the card of [id], with this query.
  String location([String? id]) {
    final Map<String, String> values = <String, String>{
      if (text.isNotEmpty) 'q': text,
      'cloud': ?cloud,
      'service': ?service,
      'engine': ?engine,
      'env': ?environment,
      'severity': ?severity,
    };
    return Uri(
      path: id == null ? controlsPath : '$controlsPath/$id',
      queryParameters: values.isEmpty ? null : values,
    ).toString();
  }
}
