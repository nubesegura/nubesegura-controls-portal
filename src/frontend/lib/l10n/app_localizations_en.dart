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
  String get searchNoHub => 'Search by code or title';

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
  String get cloud => 'Platform';

  @override
  String get cloudAws => 'AWS';

  @override
  String get cloudGoogle => 'Google Cloud';

  @override
  String severityOf(String severity) {
    return 'Severity: $severity';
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
      'In force only after a release, in repositories that use it';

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

  @override
  String get newException => 'New exception';

  @override
  String get reviewException => 'Review exception';

  @override
  String get resultTitle => 'Result';

  @override
  String get accountId => 'Account ID';

  @override
  String get sampleModeConflict =>
      'This page and the server disagree about sample data. Treat this as a real registration, and reload the page.';

  @override
  String get errorMayBeThis =>
      'An exception for the same scope already exists and may be this one.';

  @override
  String errorMayBeThisExpires(String date) {
    return 'An exception for the same scope already exists and may be this one. It expires on $date.';
  }

  @override
  String get hookNotAvailableNow => 'Hook exceptions are not available now.';

  @override
  String get sampleNothingRegistered =>
      'Sample data: nothing will be registered';

  @override
  String get cancel => 'Cancel';

  @override
  String get controlSearchHint => 'Search by code or title';

  @override
  String get chooseAnotherControl => 'Choose another control';

  @override
  String get engineOnlyHook =>
      'Engine: Hook. Checkov does not check this control.';

  @override
  String get engineOnlyCheckov =>
      'Engine: Checkov. Hooks do not check this control.';

  @override
  String engineOnly(String engine) {
    return 'Engine: $engine.';
  }

  @override
  String get notAvailableNow => 'Not available now';

  @override
  String engineNotAvailable(String engine) {
    return '$engine: Not available now';
  }

  @override
  String get formControlsUnavailable =>
      'The controls are not available now, so an exception cannot be registered.';

  @override
  String whereItApplies(String engine) {
    return 'Where it applies - $engine';
  }

  @override
  String get accountHelp => '12 digits';

  @override
  String get stackName => 'Stack name';

  @override
  String get stackHelp => 'For a nested stack, leave out the random ending';

  @override
  String get logicalIdHelp =>
      'The name of the resource in the template. No wildcards';

  @override
  String get repositoryHelp => 'owner/name';

  @override
  String get branchHelp => 'A branch name, or * for every branch';

  @override
  String get resourceOptional => 'Resource (optional)';

  @override
  String get resourceHelp =>
      'As shown in the scan summary. Empty means every resource';

  @override
  String get everyBranch => 'This covers every branch of the repository.';

  @override
  String get everyResource => 'This covers every resource of the repository.';

  @override
  String stackNameCorrected(String name) {
    return 'The random ending was removed: $name';
  }

  @override
  String get expiryDate => 'Expiry date';

  @override
  String get quickWeek => '1 week';

  @override
  String get quickMonth => '1 month';

  @override
  String get quickThreeMonths => '3 months';

  @override
  String get quickSixMonths => '6 months';

  @override
  String get quickYear => '1 year';

  @override
  String quickMaximum(int days) {
    return '$days days, the maximum';
  }

  @override
  String get dateFormat => 'YYYY-MM-DD';

  @override
  String get openCalendar => 'Open calendar';

  @override
  String dateCovers(int days, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0. Valid through the end of $date (UTC)';
  }

  @override
  String lastDateAllowed(String date, int days) {
    return 'Last date allowed: $date ($days days)';
  }

  @override
  String get reasonWarning => 'Do not write passwords, keys or personal data.';

  @override
  String reasonCount(int count, int max) {
    return '$count / $max';
  }

  @override
  String fieldsNeedAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fields need attention',
      one: '1 field needs attention',
    );
    return '$_temp0';
  }

  @override
  String get errorControl => 'Choose a control from the list';

  @override
  String get errorEngine => 'Choose at least one engine';

  @override
  String get errorAccount => 'Enter the 12 digits of the account';

  @override
  String get errorRegion => 'Choose at least one Region';

  @override
  String get errorAccountRequired => 'Add at least one account';

  @override
  String get errorAccountRepeated => 'This account is already in the list';

  @override
  String get errorStackName => 'Enter the stack name';

  @override
  String get errorLogicalId => 'Enter the logical ID';

  @override
  String get errorWildcard => 'Wildcards are not allowed here';

  @override
  String get errorStackCharacters =>
      'Use letters, numbers and hyphens, starting with a letter';

  @override
  String get errorLogicalCharacters => 'Use only letters and numbers';

  @override
  String get errorRepository => 'Write it as owner/name';

  @override
  String get errorBranch => 'Enter a branch name, or *';

  @override
  String get errorResource =>
      'Use the address as shown in the scan summary, without accents or special symbols';

  @override
  String get errorDate => 'Enter a date as YYYY-MM-DD';

  @override
  String errorDateRange(String first, String last) {
    return 'Choose a date from $first to $last';
  }

  @override
  String get errorReason =>
      'Write between 10 and 500 characters, in one paragraph';

  @override
  String get errorReasonHidden =>
      'The reason has a hidden or control character. Type the text again instead of pasting it.';

  @override
  String get errorReasonEmoji =>
      'Combined emoji, such as families or professions, are not allowed. Remove it or use a simple one.';

  @override
  String errorDuplicate(String date) {
    return 'An active exception already exists. It expires on $date.';
  }

  @override
  String expiresInDays(String date, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$date (UTC), $_temp0';
  }

  @override
  String get reviewHookNote =>
      'It applies as soon as it is registered. No second person approves it.';

  @override
  String get reviewCheckovNote =>
      'It will not be in force yet. You take the entry to the rules repository.';

  @override
  String get duplicatesNotChecked =>
      'The Checkov copy is not available. Duplicates could not be checked.';

  @override
  String get registerException => 'Register exception';

  @override
  String get prepareEntry => 'Prepare entry';

  @override
  String get registerAndPrepare => 'Register and prepare entry';

  @override
  String get runSimulation => 'Run simulation';

  @override
  String get registering => 'Registering…';

  @override
  String get preparing => 'Preparing…';

  @override
  String get simulating => 'Simulating…';

  @override
  String get backToEdit => 'Back to edit';

  @override
  String get discardTitle => 'Discard this exception?';

  @override
  String get discardMessage => 'Your changes will be lost.';

  @override
  String get discard => 'Discard';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get simulationCompleted =>
      'Simulation completed. Nothing was registered.';

  @override
  String get resultNotConfirmed =>
      'We could not confirm the result. Look at the list before trying again.';

  @override
  String get goToExceptions => 'Go to exceptions';

  @override
  String engineState(String engine, String state) {
    return '$engine: $state';
  }

  @override
  String get stateRegistered => 'Registered';

  @override
  String get statePrepared => 'Prepared - not in force';

  @override
  String get stateNotRegistered => 'Not registered';

  @override
  String get stateNotPrepared => 'Not prepared';

  @override
  String get stateNotConfirmed => 'Not confirmed';

  @override
  String validThrough(String date) {
    return 'Valid through the end of $date (UTC)';
  }

  @override
  String get copyEntry => 'Copy entry';

  @override
  String get entryCopied => 'Entry copied';

  @override
  String get whatRemains => 'What remains:';

  @override
  String get stepPullRequest =>
      '1. Add the entry to the exceptions file with a pull request.';

  @override
  String get stepRelease => '2. After the review and merge, publish a release.';

  @override
  String get stepUpdate =>
      '3. Update the repository that needs it to that release.';

  @override
  String get emptyListNote =>
      'If the list is empty ([]), delete the brackets and put the entry under it.';

  @override
  String get openRulesRepository => 'Open the rules repository';

  @override
  String get replaceExpiredEntry =>
      'An expired entry exists for the same scope. Replace it with this one.';

  @override
  String get hookNotAvailable =>
      'Hook exceptions are not available now. Nothing was registered.';

  @override
  String get checkovNotAvailable =>
      'Checkov exceptions are not available now. Nothing was prepared.';

  @override
  String get registerAnother => 'Register another';

  @override
  String get errorLogicalNotAllowed =>
      'This control covers the whole stack. It takes no logical ID';

  @override
  String fieldCause(String field, String cause) {
    return '$field: $cause';
  }

  @override
  String get accounts => 'Accounts';

  @override
  String get addAccount => 'Add';

  @override
  String removeAccount(String id) {
    return 'Remove account $id';
  }

  @override
  String combinationTotal(int accounts, int regions, int total, int max) {
    String _temp0 = intl.Intl.pluralLogic(
      accounts,
      locale: localeName,
      other: '$accounts accounts',
      one: '1 account',
    );
    String _temp1 = intl.Intl.pluralLogic(
      regions,
      locale: localeName,
      other: '$regions Regions',
      one: '1 Region',
    );
    String _temp2 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$total exceptions',
      one: '1 exception',
    );
    return '$_temp0 x $_temp1 = $_temp2 (max $max)';
  }

  @override
  String exceptionsToRegister(int count) {
    return '$count exceptions will be registered';
  }

  @override
  String exceptionsCount(int count) {
    return '$count exceptions';
  }

  @override
  String registerMany(int count) {
    return 'Register $count exceptions';
  }

  @override
  String registerManyAndPrepare(int count) {
    return 'Register $count and prepare entry';
  }

  @override
  String registeringOf(int position, int total) {
    return 'Registering $position of $total…';
  }

  @override
  String simulatingOf(int position, int total) {
    return 'Simulating $position of $total…';
  }

  @override
  String willNotBeSent(String date) {
    return 'Already has an active exception until $date. It will not be sent';
  }

  @override
  String combination(String account, String region) {
    return '$account  $region';
  }

  @override
  String combinationState(String account, String region, String state) {
    return '$account  $region  $state';
  }

  @override
  String get stateNotSent => 'Not sent';

  @override
  String tryAgainCount(int count) {
    return 'Try again ($count)';
  }

  @override
  String registeredOf(int done, int total) {
    return '$done of $total registered';
  }

  @override
  String simulatedOf(int done, int total) {
    return '$done of $total simulated. Nothing was registered.';
  }
}
