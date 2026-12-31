import 'package:intl/intl.dart';

import '../api/models.dart';
import '../l10n/app_localizations.dart';

/// The words of the portal for the values of the contract.
String engineLabel(AppLocalizations l10n, String engine) => switch (engine) {
  'hook' => l10n.engineHook,
  'checkov' => l10n.engineCheckov,
  _ => engine,
};

String enginesLabel(AppLocalizations l10n, List<String> engines) =>
    engines.map((String engine) => engineLabel(l10n, engine)).join(', ');

String cloudLabel(AppLocalizations l10n, String cloud) => switch (cloud) {
  'GCP' => l10n.cloudGoogle,
  _ => l10n.cloudAws,
};

String severityLabel(AppLocalizations l10n, String? severity) =>
    switch (severity) {
      'INFORMATIONAL' => l10n.severityInformational,
      'LOW' => l10n.severityLow,
      'MEDIUM' => l10n.severityMedium,
      'HIGH' => l10n.severityHigh,
      'CRITICAL' => l10n.severityCritical,
      null => l10n.noEquivalent,
      _ => severity,
    };

/// A missing mode is never read as a warning.
String modeLabel(AppLocalizations l10n, String? mode) => switch (mode) {
  'WARN' => l10n.modeWarns,
  'FAIL' => l10n.modeBlocks,
  _ => l10n.modeNotPublished,
};

/// Every CloudFormation type of a control; null when there is nothing to say.
String? resourceTypesLabel(AppLocalizations l10n, Control control) {
  if (control.cloudFormationTypes.isNotEmpty) {
    return control.cloudFormationTypes.join(', ');
  }
  return control.resources.containsKey('terraform') ? l10n.terraformOnly : null;
}

/// The resource of an exception: what it names, or what naming none means.
String exceptionResourceLabel(AppLocalizations l10n, ExceptionEntry entry) {
  if (entry.source == 'checkov') return entry.resource ?? l10n.allResources;
  if (entry.wholeStack) return l10n.wholeStack;
  return entry.logicalId ?? l10n.modeNotPublished;
}

/// A date with its year and time, so an old publication never looks recent.
String dateTimeLabel(DateTime date) => DateFormat('d MMM y HH:mm').format(date);

/// When the data of the exceptions is from: hooks are read live, the Checkov
/// file is a copy. A source that did not answer is not mentioned.
String? exceptionDatesLabel(AppLocalizations l10n, List<DataSource> sources) {
  final String dates = <String>[
    for (final DataSource source in sources)
      if (source.available)
        if (source.name == 'hook')
          l10n.hooksLive
        else if (source.publishedAt case final DateTime date)
          l10n.checkovCopy(dateTimeLabel(date))
        else
          l10n.checkovCopyUndated,
  ].join(' - ');
  return dates.isEmpty ? null : dates;
}

/// The last publication of each source, in UTC; null when no date is known.
String? publicationLabel(AppLocalizations l10n, List<DataSource> sources) {
  final String dates = <String>[
    for (final DataSource source in sources)
      if (source.publishedAt case final DateTime date)
        l10n.sourceDate(engineLabel(l10n, source.name), dateTimeLabel(date)),
  ].join(' - ');
  return dates.isEmpty ? null : l10n.updated(dates);
}
