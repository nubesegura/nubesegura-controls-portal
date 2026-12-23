// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Controls portal';

  @override
  String get navControls => 'Controls';

  @override
  String get navExceptions => 'Exceptions';

  @override
  String get account => 'Account';

  @override
  String get signOut => 'Sign out';

  @override
  String get signIn => 'Sign in';

  @override
  String get sampleData => 'Sample data';

  @override
  String get loading => 'Loading';

  @override
  String get signedOutMessage => 'You are signed out.';

  @override
  String get sessionEndedMessage => 'Your session ended. Sign in to continue.';

  @override
  String get loginFailedMessage => 'Login failed. Try again.';

  @override
  String get noGroupMessage =>
      'Your user has no access to this portal. Contact SecOps.';

  @override
  String get noAccessMessage => 'You do not have access to this page';

  @override
  String get goToControls => 'Go to controls';

  @override
  String get tooManyRequests => 'Too many requests. Try again in a moment.';

  @override
  String get unexpectedError => 'Something went wrong.';

  @override
  String unexpectedErrorReference(String reference) {
    return 'Something went wrong. Reference: $reference';
  }

  @override
  String get tryAgain => 'Try again';

  @override
  String get engineHook => 'Hook';

  @override
  String get engineCheckov => 'Checkov';

  @override
  String get noEquivalent => 'No equivalent';

  @override
  String get severityInformational => 'Informational';

  @override
  String get severityLow => 'Low';

  @override
  String get severityMedium => 'Medium';

  @override
  String get severityHigh => 'High';

  @override
  String get severityCritical => 'Critical';

  @override
  String get noControls => 'There are no published controls';

  @override
  String get noExceptions => 'There are no active exceptions';

  @override
  String get hookControlsUnavailable =>
      'Hook controls are not available now. The list is incomplete.';

  @override
  String get checkovControlsUnavailable =>
      'Checkov controls are not available now. The list is incomplete.';

  @override
  String get hookExceptionsUnavailable =>
      'Hook exceptions are not available now. The list is incomplete.';

  @override
  String get checkovExceptionsUnavailable =>
      'Checkov exceptions are not available now. The list is incomplete.';

  @override
  String recordsLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records could not be shown',
      one: '1 record could not be shown',
    );
    return '$_temp0';
  }

  @override
  String get search => 'Search by code, title or Security Hub control';

  @override
  String get searchLabel => 'Search';

  @override
  String get copyCompliant => 'Copy compliant example';

  @override
  String get copyNonCompliant => 'Copy non-compliant example';

  @override
  String get filters => 'Filters';

  @override
  String filtersActive(int count) {
    return 'Filters ($count)';
  }

  @override
  String get service => 'Service';

  @override
  String get engine => 'Engine';

  @override
  String get environment => 'Environment';

  @override
  String get severity => 'Severity';

  @override
  String get allValues => 'All';

  @override
  String get clear => 'Clear';

  @override
  String get code => 'Code';

  @override
  String get title => 'Title';

  @override
  String get noMatches => 'No controls match. Clear the search and filters.';

  @override
  String updated(String sources) {
    return 'Updated: $sources';
  }

  @override
  String sourceDate(String source, String date) {
    return '$source $date UTC';
  }

  @override
  String get terraformOnly => 'Terraform only';

  @override
  String get modeWarns => 'Warns';

  @override
  String get modeBlocks => 'Blocks';

  @override
  String get modeNotPublished => 'Not published';

  @override
  String modeOf(String environment, String mode) {
    return '$environment: $mode';
  }

  @override
  String securityHub(String control, String severity) {
    return 'Security Hub $control - $severity';
  }

  @override
  String get whatItIs => 'What it is';

  @override
  String get whatItPrevents => 'What it prevents';

  @override
  String get regions => 'Regions';

  @override
  String get environments => 'Environments';

  @override
  String get resourceType => 'Resource type';

  @override
  String get resource => 'Resource';

  @override
  String get logicalId => 'Logical ID';

  @override
  String get requiredProperties => 'Required';

  @override
  String get cloudFormation => 'CloudFormation';

  @override
  String get terraform => 'Terraform';

  @override
  String get compliant => 'Compliant';

  @override
  String get nonCompliant => 'Non-compliant';

  @override
  String get copy => 'Copy';

  @override
  String get exampleCopied => 'Example copied';

  @override
  String get hookNoTerraform =>
      'This control does not check Terraform. Follow the example to comply.';

  @override
  String get exampleNotAvailable => 'Example not available';

  @override
  String get exampleScope =>
      'Each example shows only this control. Other controls can also apply to the same resource.';

  @override
  String get controlNotFound => 'Control not found';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String tryAgainSource(String source) {
    return 'Try again: $source';
  }

  @override
  String get searchExceptions => 'Search by code, reason, account or resource';

  @override
  String get source => 'Source';

  @override
  String get control => 'Control';

  @override
  String get awsAccount => 'Account';

  @override
  String get repository => 'Repository';

  @override
  String get state => 'State';

  @override
  String get stateActive => 'Active';

  @override
  String get stateExpired => 'Expired';

  @override
  String get expires => 'Expires';

  @override
  String get from => 'From';

  @override
  String get expiresSoon => 'Expires soon';

  @override
  String daysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
      zero: 'Last day',
    );
    return '$_temp0';
  }

  @override
  String get wholeStack => 'Whole stack';

  @override
  String get allResources => 'All resources';

  @override
  String get controlNotInCatalog => 'Control not in the catalog';

  @override
  String get catalogIncomplete =>
      'The catalog is incomplete. This control cannot be opened now.';

  @override
  String get noExceptionMatches =>
      'No exceptions match. Clear the search and filters.';

  @override
  String get hooksLive => 'Hooks: live';

  @override
  String checkovCopy(String date) {
    return 'Checkov copy: $date UTC';
  }

  @override
  String get checkovCopyUndated => 'Checkov copy: date not published';

  @override
  String get checkovNote =>
      'An exception takes effect when the repository uses a release that contains it.';

  @override
  String get region => 'Region';

  @override
  String get stack => 'Stack';

  @override
  String get branch => 'Branch';

  @override
  String get reason => 'Reason';

  @override
  String get created => 'Created';

  @override
  String get createdBy => 'Created by';

  @override
  String utcDate(String date) {
    return '$date UTC';
  }

  @override
  String get openControl => 'Open control';

  @override
  String get close => 'Close';
}
