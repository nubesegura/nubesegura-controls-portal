/// Answers of the API, limited to what the current screens show.
library;

import 'registration.dart';

class DataSource {
  const DataSource({
    required this.name,
    required this.available,
    required this.recordsLeftOut,
    this.publishedAt,
  });

  factory DataSource.fromJson(Object? json) {
    if (json case {
      'source': final String name,
      'status': final String status,
      'records_left_out': final int leftOut,
    }) {
      final Object? publishedAt = json['published_at'];
      return DataSource(
        publishedAt: publishedAt is String
            ? DateTime.tryParse(publishedAt)?.toUtc()
            : null,
        name: name,
        available: status == 'available',
        recordsLeftOut: leftOut,
      );
    }
    throw const FormatException('invalid source');
  }

  /// `hook` or `checkov`.
  final String name;
  final bool available;
  final int recordsLeftOut;

  /// When the source published its records, in UTC.
  final DateTime? publishedAt;
}

/// What a control checks in one tool.
class ToolResource {
  const ToolResource({
    required this.type,
    required this.logicalId,
    required this.requiredProperties,
  });

  final String type;
  final String logicalId;
  final List<String> requiredProperties;
}

/// The two snippets of one tool; a record can lack either.
class ToolExample {
  const ToolExample({this.compliant, this.nonCompliant});

  final String? compliant;
  final String? nonCompliant;
}

class Control {
  const Control({
    required this.id,
    required this.title,
    required this.engines,
    this.description = '',
    this.prevents = '',
    this.environments = const <String>[],
    this.regions = const <String>[],
    this.modes = const <String, String>{},
    this.securityHubControl,
    this.severity,
    this.cloudFormationTypes = const <String>[],
    this.resources = const <String, ToolResource>{},
    this.examples = const <String, ToolExample>{},
  });

  factory Control.fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'title': final String title,
      'description': final String description,
      'prevents': final String prevents,
      'engines': final List<Object?> engines,
      'environments': final List<Object?> environments,
      'regions': final List<Object?> regions,
      'security_hub': final Object? securityHub,
      'resources': final Map<String, Object?> resources,
      'examples': final Map<String, Object?> examples,
    }) {
      final Map<String, ToolResource> parsed = <String, ToolResource>{
        for (final MapEntry<String, Object?> entry in resources.entries)
          if (entry.value case {
            'type': final String type,
            'logical_id': final String logicalId,
            'required_properties': final List<Object?> properties,
          })
            entry.key: ToolResource(
              type: type,
              logicalId: logicalId,
              requiredProperties: properties.whereType<String>().toList(),
            ),
      };
      return Control(
        id: id,
        title: title,
        description: description,
        prevents: prevents,
        engines: engines.whereType<String>().toList(),
        environments: environments.whereType<String>().toList(),
        regions: regions.whereType<String>().toList(),
        modes: switch (json['mode']) {
          final Map<String, Object?> modes => <String, String>{
            for (final MapEntry<String, Object?> entry in modes.entries)
              if (entry.value case final String mode) entry.key: mode,
          },
          _ => const <String, String>{},
        },
        securityHubControl: switch (securityHub) {
          {'control': final String control} => control,
          _ => null,
        },
        severity: switch (securityHub) {
          {'severity': final String severity} => severity,
          // Its own severity, when there is no Security Hub equivalent.
          _ => switch (json['severity']) {
            final String severity => severity,
            _ => null,
          },
        },
        cloudFormationTypes: <String>[?parsed['cloudformation']?.type],
        resources: parsed,
        examples: <String, ToolExample>{
          for (final MapEntry<String, Object?> entry in examples.entries)
            if (entry.value case final Map<String, Object?> snippets)
              entry.key: ToolExample(
                compliant: switch (snippets['compliant']) {
                  final String text => text,
                  _ => null,
                },
                nonCompliant: switch (snippets['non_compliant']) {
                  final String text => text,
                  _ => null,
                },
              ),
        },
      );
    }
    throw const FormatException('invalid control');
  }

  final String id;
  final String title;
  final String description;
  final String prevents;
  final List<String> engines;
  final List<String> environments;
  final List<String> regions;

  /// Environment to `WARN` or `FAIL`; a missing one is not published.
  final Map<String, String> modes;
  final String? securityHubControl;

  /// The Security Hub one, else the own one; null when there is none.
  final String? severity;

  /// Empty for a control that only checks Terraform.
  final List<String> cloudFormationTypes;

  /// By tool: `cloudformation` or `terraform`.
  final Map<String, ToolResource> resources;
  final Map<String, ToolExample> examples;

  /// The types the list is filtered by: the CloudFormation ones, else the
  /// Terraform one.
  List<String> get resourceTypes => cloudFormationTypes.isNotEmpty
      ? cloudFormationTypes
      : <String>[?resources['terraform']?.type];

  /// `AWS` or `GCP`, the `<CLOUD>` part of `SC-<CLOUD>-<SERVICE>-NNN`.
  String get cloud => id.startsWith('SC-GCP-') ? 'GCP' : 'AWS';

  /// The engines that can take an exception: hooks exist only in AWS.
  List<String> get exceptionEngines => <String>[
    for (final String engine in engines)
      if (engine != 'hook' || cloud != 'GCP') engine,
  ];

  /// The `<SERVICE>` part of the ID.
  String get service {
    final List<String> parts = id.split('-');
    return parts.length == 4 ? parts[2] : '';
  }
}

/// One accepted exception. A field the record lacks stays null, and is shown
/// as not published.
class ExceptionEntry {
  const ExceptionEntry({
    required this.source,
    required this.controlId,
    required this.expiresOn,
    this.reason,
    this.accountId,
    this.region,
    this.stackName,
    this.scope,
    this.logicalId,
    this.createdAt,
    this.createdBy,
    this.repository,
    this.branch,
    this.resource,
  });

  factory ExceptionEntry.fromJson(Object? json) {
    if (json case {
      'source': final String source,
      'control_id': final String controlId,
      'expires_on': final String expiresOn,
    }) {
      String? text(String key) => switch (json[key]) {
        final String value when value.isNotEmpty => value,
        _ => null,
      };
      // Fails here, and not while a row is drawn.
      DateTime.parse(expiresOn);
      return ExceptionEntry(
        source: source,
        controlId: controlId,
        expiresOn: expiresOn,
        reason: text('reason'),
        accountId: text('account_id'),
        region: text('region'),
        stackName: text('stack_name'),
        scope: text('scope'),
        logicalId: text('logical_id'),
        createdAt: DateTime.tryParse(text('created_at') ?? '')?.toUtc(),
        createdBy: text('created_by'),
        repository: text('repo'),
        branch: text('branch'),
        resource: text('resource'),
      );
    }
    throw const FormatException('invalid exception');
  }

  final String source;
  final String controlId;

  /// A date as `yyyy-mm-dd`.
  final String expiresOn;
  final String? reason;

  /// Hook only, with [region], [stackName], [scope], [logicalId] and the
  /// creation.
  final String? accountId;
  final String? region;
  final String? stackName;

  /// `resource` or `stack`.
  final String? scope;
  final String? logicalId;
  final DateTime? createdAt;
  final String? createdBy;

  /// Checkov only, with [branch] and [resource].
  final String? repository;
  final String? branch;

  /// Null when the exception names none: it covers all resources.
  final String? resource;

  bool get wholeStack => scope == 'stack';

  /// Tells the same record apart after the list is read again.
  Object get identity => (
    source,
    controlId,
    expiresOn,
    accountId,
    region,
    stackName,
    scope,
    logicalId,
    repository,
    branch,
    resource,
  );
}

class Catalog {
  const Catalog({
    required this.sample,
    required this.canViewExceptions,
    required this.sources,
    required this.controls,
  });

  factory Catalog.fromJson(Object? json) {
    if (json case {
      'data_mode': final String dataMode,
      'can_view_exceptions': final bool canViewExceptions,
      'sources': final List<Object?> sources,
      'controls': final List<Object?> controls,
    }) {
      return Catalog(
        sample: dataMode != 'real',
        canViewExceptions: canViewExceptions,
        sources: sources.map(DataSource.fromJson).toList(),
        controls: controls.map(Control.fromJson).toList()
          ..sort((Control a, Control b) => a.id.compareTo(b.id)),
      );
    }
    throw const FormatException('invalid catalog');
  }

  final bool sample;
  final bool canViewExceptions;
  final List<DataSource> sources;
  final List<Control> controls;
}

/// What the server says the form of a new exception needs.
class RegistrationRules {
  const RegistrationRules({
    required this.firstDate,
    required this.lastDate,
    required this.maxDays,
    required this.stackControls,
    required this.engines,
  });

  /// Null when a field is missing or unreadable: the form is then not
  /// available.
  static RegistrationRules? fromJson(Object? json) {
    if (json
        case {
          'first_date': final String first,
          'last_date': final String last,
          'max_days': final int maxDays,
          'stack_controls': final List<Object?> stackControls,
          'engines': {
            'hook': final String hook,
            'checkov': final String checkov,
          },
        }
        when parseDay(first) != null && parseDay(last) != null) {
      return RegistrationRules(
        firstDate: first,
        lastDate: last,
        maxDays: maxDays,
        stackControls: stackControls.whereType<String>().toSet(),
        engines: <Engine>{
          if (hook == 'available') Engine.hook,
          if (checkov == 'available') Engine.checkov,
        },
      );
    }
    return null;
  }

  /// Today in UTC on the server, and the last expiry date allowed, both as
  /// `yyyy-mm-dd`.
  final String firstDate;
  final String lastDate;
  final int maxDays;

  /// Controls evaluated per stack.
  final Set<String> stackControls;

  /// The engines that accept registrations now.
  final Set<Engine> engines;
}

class ExceptionList {
  const ExceptionList({
    required this.sources,
    required this.entries,
    this.sample = false,
    this.registration,
  });

  factory ExceptionList.fromJson(Object? json) {
    if (json case {
      'sources': final List<Object?> sources,
      'exceptions': final List<Object?> entries,
    }) {
      return ExceptionList(
        sample: json['data_mode'] == 'sample',
        registration: RegistrationRules.fromJson(json['registration']),
        sources: sources.map(DataSource.fromJson).toList(),
        entries: entries.map(ExceptionEntry.fromJson).toList()
          // Nearest expiry first, and by control on the same day.
          ..sort((ExceptionEntry a, ExceptionEntry b) {
            final int byDay = a.expiresOn.compareTo(b.expiresOn);
            return byDay != 0 ? byDay : a.controlId.compareTo(b.controlId);
          }),
      );
    }
    throw const FormatException('invalid exceptions');
  }

  final List<DataSource> sources;

  /// Nearest expiry first.
  final List<ExceptionEntry> entries;
  final bool sample;
  final RegistrationRules? registration;
}
