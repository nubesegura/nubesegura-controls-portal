import '../session/return_address.dart';
import 'models.dart';

/// The search and filters of the list, as they are written in the address.
class ControlQuery {
  const ControlQuery({
    this.text = '',
    this.cloud,
    this.service,
    this.resourceType,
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
      resourceType: filter('type'),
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
  final String? resourceType;
  final String? engine;
  final String? environment;
  final String? severity;

  int get filterCount => <String?>[
    cloud,
    service,
    resourceType,
    engine,
    environment,
    severity,
  ].nonNulls.length;

  bool get isEmpty => text.isEmpty && filterCount == 0;

  ControlQuery withText(String value) => ControlQuery(
    text: value,
    cloud: cloud,
    service: service,
    resourceType: resourceType,
    engine: engine,
    environment: environment,
    severity: severity,
  );

  /// A service and a type belong to one platform, so they are cleared.
  ControlQuery withCloud(String? value) => value == cloud
      ? this
      : ControlQuery(
          text: text,
          cloud: value,
          service: null,
          resourceType: null,
          engine: engine,
          environment: environment,
          severity: severity,
        );

  /// A type belongs to one service, so it is cleared.
  ControlQuery withService(String? value) => value == service
      ? this
      : ControlQuery(
          text: text,
          cloud: cloud,
          service: value,
          resourceType: null,
          engine: engine,
          environment: environment,
          severity: severity,
        );

  ControlQuery withResourceType(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    resourceType: value,
    engine: engine,
    environment: environment,
    severity: severity,
  );

  ControlQuery withEngine(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    resourceType: resourceType,
    engine: value,
    environment: environment,
    severity: severity,
  );

  ControlQuery withEnvironment(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    resourceType: resourceType,
    engine: engine,
    environment: value,
    severity: severity,
  );

  ControlQuery withSeverity(String? value) => ControlQuery(
    text: text,
    cloud: cloud,
    service: service,
    resourceType: resourceType,
    engine: engine,
    environment: environment,
    severity: value,
  );

  /// The services of [controls] on the selected platform, sorted.
  List<String> services(List<Control> controls) => <String>{
    for (final Control control in controls)
      if (cloud == null || control.cloud == cloud) control.service,
  }.toList()..sort();

  /// The resource types of [controls] on the selected platform and service,
  /// sorted.
  List<String> resourceTypes(List<Control> controls) => <String>{
    for (final Control control in controls)
      if ((cloud == null || control.cloud == cloud) &&
          (service == null || control.service == service))
        ...control.resourceTypes,
  }.toList()..sort();

  /// The controls that meet the text and every filter, in the given order.
  List<Control> apply(List<Control> controls) {
    final String needle = text.trim().toLowerCase();
    return controls.where((Control control) {
      return (cloud == null || control.cloud == cloud) &&
          (service == null || control.service == service) &&
          (resourceType == null ||
              control.resourceTypes.contains(resourceType)) &&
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
      'type': ?resourceType,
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
