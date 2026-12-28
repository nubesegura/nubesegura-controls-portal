import '../api/models.dart';
import '../api/registration.dart';
import '../l10n/app_localizations.dart';
import 'registration_page.dart';

/// What is said next to a field, for the page and for the server.
String problemText(
  AppLocalizations l10n,
  Field field,
  Problem problem,
  RegistrationRules rules,
) {
  if (problem == Problem.wildcard) return l10n.errorWildcard;
  final bool empty = problem == Problem.required;
  return switch (field) {
    Field.controlId => l10n.errorControl,
    Field.engine => l10n.errorEngine,
    Field.accountId => empty ? l10n.errorAccountRequired : l10n.errorAccount,
    Field.region => l10n.errorRegion,
    Field.stackName => empty ? l10n.errorStackName : l10n.errorStackCharacters,
    Field.logicalId => switch (problem) {
      Problem.required => l10n.errorLogicalId,
      Problem.notAllowed => l10n.errorLogicalNotAllowed,
      _ => l10n.errorLogicalCharacters,
    },
    Field.repo => l10n.errorRepository,
    Field.branch => l10n.errorBranch,
    Field.resource => l10n.errorResource,
    Field.expiresOn => switch (problem) {
      Problem.beforeFirstDate || Problem.afterLastDate => l10n.errorDateRange(
        longDate(rules.firstDate),
        longDate(rules.lastDate),
      ),
      _ => l10n.errorDate,
    },
    Field.reason => switch (problem) {
      Problem.hiddenCharacter => l10n.errorReasonHidden,
      Problem.combinedEmoji => l10n.errorReasonEmoji,
      _ => l10n.errorReason,
    },
  };
}

/// The label of the field on the form.
String fieldName(AppLocalizations l10n, Field field) => switch (field) {
  Field.controlId => l10n.control,
  Field.engine => l10n.engine,
  Field.accountId => l10n.accountId,
  Field.region => l10n.region,
  Field.stackName => l10n.stackName,
  Field.logicalId => l10n.logicalId,
  Field.repo => l10n.repository,
  Field.branch => l10n.branch,
  Field.resource => l10n.resource,
  Field.expiresOn => l10n.expiryDate,
  Field.reason => l10n.reason,
};
