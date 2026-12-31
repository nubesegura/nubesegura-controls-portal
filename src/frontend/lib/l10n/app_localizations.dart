import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Controls portal'**
  String get appTitle;

  /// No description provided for @navControls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get navControls;

  /// No description provided for @navExceptions.
  ///
  /// In en, this message translates to:
  /// **'Exceptions'**
  String get navExceptions;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @sampleData.
  ///
  /// In en, this message translates to:
  /// **'Sample data'**
  String get sampleData;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @signedOutMessage.
  ///
  /// In en, this message translates to:
  /// **'You are signed out.'**
  String get signedOutMessage;

  /// No description provided for @sessionEndedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in to continue.'**
  String get sessionEndedMessage;

  /// No description provided for @loginFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Login failed. Try again.'**
  String get loginFailedMessage;

  /// No description provided for @noGroupMessage.
  ///
  /// In en, this message translates to:
  /// **'Your user has no access to this portal. Contact SecOps.'**
  String get noGroupMessage;

  /// No description provided for @noAccessMessage.
  ///
  /// In en, this message translates to:
  /// **'You do not have access to this page'**
  String get noAccessMessage;

  /// No description provided for @goToControls.
  ///
  /// In en, this message translates to:
  /// **'Go to controls'**
  String get goToControls;

  /// No description provided for @tooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in a moment.'**
  String get tooManyRequests;

  /// No description provided for @unexpectedError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get unexpectedError;

  /// No description provided for @unexpectedErrorReference.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Reference: {reference}'**
  String unexpectedErrorReference(String reference);

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @engineHook.
  ///
  /// In en, this message translates to:
  /// **'Hook'**
  String get engineHook;

  /// No description provided for @engineCheckov.
  ///
  /// In en, this message translates to:
  /// **'Checkov'**
  String get engineCheckov;

  /// No description provided for @noEquivalent.
  ///
  /// In en, this message translates to:
  /// **'No equivalent'**
  String get noEquivalent;

  /// No description provided for @severityInformational.
  ///
  /// In en, this message translates to:
  /// **'Informational'**
  String get severityInformational;

  /// No description provided for @severityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get severityLow;

  /// No description provided for @severityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get severityMedium;

  /// No description provided for @severityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get severityHigh;

  /// No description provided for @severityCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get severityCritical;

  /// No description provided for @noControls.
  ///
  /// In en, this message translates to:
  /// **'There are no published controls'**
  String get noControls;

  /// No description provided for @noExceptions.
  ///
  /// In en, this message translates to:
  /// **'There are no active exceptions'**
  String get noExceptions;

  /// No description provided for @hookControlsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Hook controls are not available now. The list is incomplete.'**
  String get hookControlsUnavailable;

  /// No description provided for @checkovControlsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Checkov controls are not available now. The list is incomplete.'**
  String get checkovControlsUnavailable;

  /// No description provided for @hookExceptionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Hook exceptions are not available now. The list is incomplete.'**
  String get hookExceptionsUnavailable;

  /// No description provided for @checkovExceptionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Checkov exceptions are not available now. The list is incomplete.'**
  String get checkovExceptionsUnavailable;

  /// No description provided for @recordsLeftOut.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 record could not be shown} other{{count} records could not be shown}}'**
  String recordsLeftOut(int count);

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search by code, title or Security Hub control'**
  String get search;

  /// No description provided for @searchNoHub.
  ///
  /// In en, this message translates to:
  /// **'Search by code or title'**
  String get searchNoHub;

  /// No description provided for @searchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchLabel;

  /// No description provided for @copyCompliant.
  ///
  /// In en, this message translates to:
  /// **'Copy compliant example'**
  String get copyCompliant;

  /// No description provided for @copyNonCompliant.
  ///
  /// In en, this message translates to:
  /// **'Copy non-compliant example'**
  String get copyNonCompliant;

  /// No description provided for @filters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// No description provided for @filtersActive.
  ///
  /// In en, this message translates to:
  /// **'Filters ({count})'**
  String filtersActive(int count);

  /// No description provided for @cloud.
  ///
  /// In en, this message translates to:
  /// **'Platform'**
  String get cloud;

  /// No description provided for @cloudAws.
  ///
  /// In en, this message translates to:
  /// **'AWS'**
  String get cloudAws;

  /// No description provided for @cloudGoogle.
  ///
  /// In en, this message translates to:
  /// **'Google Cloud'**
  String get cloudGoogle;

  /// No description provided for @severityOf.
  ///
  /// In en, this message translates to:
  /// **'Severity: {severity}'**
  String severityOf(String severity);

  /// No description provided for @service.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get service;

  /// No description provided for @engine.
  ///
  /// In en, this message translates to:
  /// **'Engine'**
  String get engine;

  /// No description provided for @environment.
  ///
  /// In en, this message translates to:
  /// **'Environment'**
  String get environment;

  /// No description provided for @severity.
  ///
  /// In en, this message translates to:
  /// **'Severity'**
  String get severity;

  /// No description provided for @allValues.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allValues;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get code;

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get title;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No controls match. Clear the search and filters.'**
  String get noMatches;

  /// No description provided for @updated.
  ///
  /// In en, this message translates to:
  /// **'Updated: {sources}'**
  String updated(String sources);

  /// No description provided for @sourceDate.
  ///
  /// In en, this message translates to:
  /// **'{source} {date} UTC'**
  String sourceDate(String source, String date);

  /// No description provided for @terraformOnly.
  ///
  /// In en, this message translates to:
  /// **'Terraform only'**
  String get terraformOnly;

  /// No description provided for @modeWarns.
  ///
  /// In en, this message translates to:
  /// **'Warns'**
  String get modeWarns;

  /// No description provided for @modeBlocks.
  ///
  /// In en, this message translates to:
  /// **'Blocks'**
  String get modeBlocks;

  /// No description provided for @modeNotPublished.
  ///
  /// In en, this message translates to:
  /// **'Not published'**
  String get modeNotPublished;

  /// No description provided for @modeOf.
  ///
  /// In en, this message translates to:
  /// **'{environment}: {mode}'**
  String modeOf(String environment, String mode);

  /// No description provided for @securityHub.
  ///
  /// In en, this message translates to:
  /// **'Security Hub {control} - {severity}'**
  String securityHub(String control, String severity);

  /// No description provided for @whatItIs.
  ///
  /// In en, this message translates to:
  /// **'What it is'**
  String get whatItIs;

  /// No description provided for @whatItPrevents.
  ///
  /// In en, this message translates to:
  /// **'What it prevents'**
  String get whatItPrevents;

  /// No description provided for @regions.
  ///
  /// In en, this message translates to:
  /// **'Regions'**
  String get regions;

  /// No description provided for @environments.
  ///
  /// In en, this message translates to:
  /// **'Environments'**
  String get environments;

  /// No description provided for @resourceType.
  ///
  /// In en, this message translates to:
  /// **'Resource type'**
  String get resourceType;

  /// No description provided for @resource.
  ///
  /// In en, this message translates to:
  /// **'Resource'**
  String get resource;

  /// No description provided for @logicalId.
  ///
  /// In en, this message translates to:
  /// **'Logical ID'**
  String get logicalId;

  /// No description provided for @requiredProperties.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get requiredProperties;

  /// No description provided for @cloudFormation.
  ///
  /// In en, this message translates to:
  /// **'CloudFormation'**
  String get cloudFormation;

  /// No description provided for @terraform.
  ///
  /// In en, this message translates to:
  /// **'Terraform'**
  String get terraform;

  /// No description provided for @compliant.
  ///
  /// In en, this message translates to:
  /// **'Compliant'**
  String get compliant;

  /// No description provided for @nonCompliant.
  ///
  /// In en, this message translates to:
  /// **'Non-compliant'**
  String get nonCompliant;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @exampleCopied.
  ///
  /// In en, this message translates to:
  /// **'Example copied'**
  String get exampleCopied;

  /// No description provided for @hookNoTerraform.
  ///
  /// In en, this message translates to:
  /// **'This control does not check Terraform. Follow the example to comply.'**
  String get hookNoTerraform;

  /// No description provided for @exampleNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Example not available'**
  String get exampleNotAvailable;

  /// No description provided for @exampleScope.
  ///
  /// In en, this message translates to:
  /// **'Each example shows only this control. Other controls can also apply to the same resource.'**
  String get exampleScope;

  /// No description provided for @controlNotFound.
  ///
  /// In en, this message translates to:
  /// **'Control not found'**
  String get controlNotFound;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @tryAgainSource.
  ///
  /// In en, this message translates to:
  /// **'Try again: {source}'**
  String tryAgainSource(String source);

  /// No description provided for @searchExceptions.
  ///
  /// In en, this message translates to:
  /// **'Search by code, reason, account or resource'**
  String get searchExceptions;

  /// No description provided for @source.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get source;

  /// No description provided for @control.
  ///
  /// In en, this message translates to:
  /// **'Control'**
  String get control;

  /// No description provided for @awsAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get awsAccount;

  /// No description provided for @repository.
  ///
  /// In en, this message translates to:
  /// **'Repository'**
  String get repository;

  /// No description provided for @state.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get state;

  /// No description provided for @stateActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get stateActive;

  /// No description provided for @stateExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get stateExpired;

  /// No description provided for @expires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get expires;

  /// No description provided for @from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// No description provided for @expiresSoon.
  ///
  /// In en, this message translates to:
  /// **'Expires soon'**
  String get expiresSoon;

  /// No description provided for @daysLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Last day} =1{1 day left} other{{count} days left}}'**
  String daysLeft(int count);

  /// No description provided for @wholeStack.
  ///
  /// In en, this message translates to:
  /// **'Whole stack'**
  String get wholeStack;

  /// No description provided for @allResources.
  ///
  /// In en, this message translates to:
  /// **'All resources'**
  String get allResources;

  /// No description provided for @controlNotInCatalog.
  ///
  /// In en, this message translates to:
  /// **'Control not in the catalog'**
  String get controlNotInCatalog;

  /// No description provided for @catalogIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The catalog is incomplete. This control cannot be opened now.'**
  String get catalogIncomplete;

  /// No description provided for @noExceptionMatches.
  ///
  /// In en, this message translates to:
  /// **'No exceptions match. Clear the search and filters.'**
  String get noExceptionMatches;

  /// No description provided for @hooksLive.
  ///
  /// In en, this message translates to:
  /// **'Hooks: live'**
  String get hooksLive;

  /// No description provided for @checkovCopy.
  ///
  /// In en, this message translates to:
  /// **'Checkov copy: {date} UTC'**
  String checkovCopy(String date);

  /// No description provided for @checkovCopyUndated.
  ///
  /// In en, this message translates to:
  /// **'Checkov copy: date not published'**
  String get checkovCopyUndated;

  /// No description provided for @checkovNote.
  ///
  /// In en, this message translates to:
  /// **'In force only after a release, in repositories that use it'**
  String get checkovNote;

  /// No description provided for @region.
  ///
  /// In en, this message translates to:
  /// **'Region'**
  String get region;

  /// No description provided for @stack.
  ///
  /// In en, this message translates to:
  /// **'Stack'**
  String get stack;

  /// No description provided for @branch.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get branch;

  /// No description provided for @reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reason;

  /// No description provided for @created.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get created;

  /// No description provided for @createdBy.
  ///
  /// In en, this message translates to:
  /// **'Created by'**
  String get createdBy;

  /// No description provided for @utcDate.
  ///
  /// In en, this message translates to:
  /// **'{date} UTC'**
  String utcDate(String date);

  /// No description provided for @openControl.
  ///
  /// In en, this message translates to:
  /// **'Open control'**
  String get openControl;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @newException.
  ///
  /// In en, this message translates to:
  /// **'New exception'**
  String get newException;

  /// No description provided for @reviewException.
  ///
  /// In en, this message translates to:
  /// **'Review exception'**
  String get reviewException;

  /// No description provided for @resultTitle.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get resultTitle;

  /// No description provided for @accountId.
  ///
  /// In en, this message translates to:
  /// **'Account ID'**
  String get accountId;

  /// No description provided for @sampleModeConflict.
  ///
  /// In en, this message translates to:
  /// **'This page and the server disagree about sample data. Treat this as a real registration, and reload the page.'**
  String get sampleModeConflict;

  /// No description provided for @errorMayBeThis.
  ///
  /// In en, this message translates to:
  /// **'An exception for the same scope already exists and may be this one.'**
  String get errorMayBeThis;

  /// No description provided for @errorMayBeThisExpires.
  ///
  /// In en, this message translates to:
  /// **'An exception for the same scope already exists and may be this one. It expires on {date}.'**
  String errorMayBeThisExpires(String date);

  /// No description provided for @hookNotAvailableNow.
  ///
  /// In en, this message translates to:
  /// **'Hook exceptions are not available now.'**
  String get hookNotAvailableNow;

  /// No description provided for @sampleNothingRegistered.
  ///
  /// In en, this message translates to:
  /// **'Sample data: nothing will be registered'**
  String get sampleNothingRegistered;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @controlSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by code or title'**
  String get controlSearchHint;

  /// No description provided for @chooseAnotherControl.
  ///
  /// In en, this message translates to:
  /// **'Choose another control'**
  String get chooseAnotherControl;

  /// No description provided for @engineOnlyHook.
  ///
  /// In en, this message translates to:
  /// **'Engine: Hook. Checkov does not check this control.'**
  String get engineOnlyHook;

  /// No description provided for @engineOnlyCheckov.
  ///
  /// In en, this message translates to:
  /// **'Engine: Checkov. Hooks do not check this control.'**
  String get engineOnlyCheckov;

  /// No description provided for @engineOnly.
  ///
  /// In en, this message translates to:
  /// **'Engine: {engine}.'**
  String engineOnly(String engine);

  /// No description provided for @notAvailableNow.
  ///
  /// In en, this message translates to:
  /// **'Not available now'**
  String get notAvailableNow;

  /// No description provided for @engineNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'{engine}: Not available now'**
  String engineNotAvailable(String engine);

  /// No description provided for @formControlsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The controls are not available now, so an exception cannot be registered.'**
  String get formControlsUnavailable;

  /// No description provided for @whereItApplies.
  ///
  /// In en, this message translates to:
  /// **'Where it applies - {engine}'**
  String whereItApplies(String engine);

  /// No description provided for @accountHelp.
  ///
  /// In en, this message translates to:
  /// **'12 digits'**
  String get accountHelp;

  /// No description provided for @stackName.
  ///
  /// In en, this message translates to:
  /// **'Stack name'**
  String get stackName;

  /// No description provided for @stackHelp.
  ///
  /// In en, this message translates to:
  /// **'For a nested stack, leave out the random ending'**
  String get stackHelp;

  /// No description provided for @logicalIdHelp.
  ///
  /// In en, this message translates to:
  /// **'The name of the resource in the template. No wildcards'**
  String get logicalIdHelp;

  /// No description provided for @repositoryHelp.
  ///
  /// In en, this message translates to:
  /// **'owner/name'**
  String get repositoryHelp;

  /// No description provided for @branchHelp.
  ///
  /// In en, this message translates to:
  /// **'A branch name, or * for every branch'**
  String get branchHelp;

  /// No description provided for @resourceOptional.
  ///
  /// In en, this message translates to:
  /// **'Resource (optional)'**
  String get resourceOptional;

  /// No description provided for @resourceHelp.
  ///
  /// In en, this message translates to:
  /// **'As shown in the scan summary. Empty means every resource'**
  String get resourceHelp;

  /// No description provided for @everyBranch.
  ///
  /// In en, this message translates to:
  /// **'This covers every branch of the repository.'**
  String get everyBranch;

  /// No description provided for @everyResource.
  ///
  /// In en, this message translates to:
  /// **'This covers every resource of the repository.'**
  String get everyResource;

  /// No description provided for @stackNameCorrected.
  ///
  /// In en, this message translates to:
  /// **'The random ending was removed: {name}'**
  String stackNameCorrected(String name);

  /// No description provided for @expiryDate.
  ///
  /// In en, this message translates to:
  /// **'Expiry date'**
  String get expiryDate;

  /// No description provided for @quickWeek.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get quickWeek;

  /// No description provided for @quickMonth.
  ///
  /// In en, this message translates to:
  /// **'1 month'**
  String get quickMonth;

  /// No description provided for @quickThreeMonths.
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get quickThreeMonths;

  /// No description provided for @quickSixMonths.
  ///
  /// In en, this message translates to:
  /// **'6 months'**
  String get quickSixMonths;

  /// No description provided for @quickYear.
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get quickYear;

  /// No description provided for @quickMaximum.
  ///
  /// In en, this message translates to:
  /// **'{days} days, the maximum'**
  String quickMaximum(int days);

  /// No description provided for @dateFormat.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD'**
  String get dateFormat;

  /// No description provided for @openCalendar.
  ///
  /// In en, this message translates to:
  /// **'Open calendar'**
  String get openCalendar;

  /// No description provided for @dateCovers.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}}. Valid through the end of {date} (UTC)'**
  String dateCovers(int days, String date);

  /// No description provided for @lastDateAllowed.
  ///
  /// In en, this message translates to:
  /// **'Last date allowed: {date} ({days} days)'**
  String lastDateAllowed(String date, int days);

  /// No description provided for @reasonWarning.
  ///
  /// In en, this message translates to:
  /// **'Do not write passwords, keys or personal data.'**
  String get reasonWarning;

  /// No description provided for @reasonCount.
  ///
  /// In en, this message translates to:
  /// **'{count} / {max}'**
  String reasonCount(int count, int max);

  /// No description provided for @fieldsNeedAttention.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 field needs attention} other{{count} fields need attention}}'**
  String fieldsNeedAttention(int count);

  /// No description provided for @errorControl.
  ///
  /// In en, this message translates to:
  /// **'Choose a control from the list'**
  String get errorControl;

  /// No description provided for @errorEngine.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one engine'**
  String get errorEngine;

  /// No description provided for @errorAccount.
  ///
  /// In en, this message translates to:
  /// **'Enter the 12 digits of the account'**
  String get errorAccount;

  /// No description provided for @errorRegion.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one Region'**
  String get errorRegion;

  /// No description provided for @errorAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Add at least one account'**
  String get errorAccountRequired;

  /// No description provided for @errorAccountRepeated.
  ///
  /// In en, this message translates to:
  /// **'This account is already in the list'**
  String get errorAccountRepeated;

  /// No description provided for @errorStackName.
  ///
  /// In en, this message translates to:
  /// **'Enter the stack name'**
  String get errorStackName;

  /// No description provided for @errorLogicalId.
  ///
  /// In en, this message translates to:
  /// **'Enter the logical ID'**
  String get errorLogicalId;

  /// No description provided for @errorWildcard.
  ///
  /// In en, this message translates to:
  /// **'Wildcards are not allowed here'**
  String get errorWildcard;

  /// No description provided for @errorStackCharacters.
  ///
  /// In en, this message translates to:
  /// **'Use letters, numbers and hyphens, starting with a letter'**
  String get errorStackCharacters;

  /// No description provided for @errorLogicalCharacters.
  ///
  /// In en, this message translates to:
  /// **'Use only letters and numbers'**
  String get errorLogicalCharacters;

  /// No description provided for @errorRepository.
  ///
  /// In en, this message translates to:
  /// **'Write it as owner/name'**
  String get errorRepository;

  /// No description provided for @errorBranch.
  ///
  /// In en, this message translates to:
  /// **'Enter a branch name, or *'**
  String get errorBranch;

  /// No description provided for @errorResource.
  ///
  /// In en, this message translates to:
  /// **'Use the address as shown in the scan summary, without accents or special symbols'**
  String get errorResource;

  /// No description provided for @errorDate.
  ///
  /// In en, this message translates to:
  /// **'Enter a date as YYYY-MM-DD'**
  String get errorDate;

  /// No description provided for @errorDateRange.
  ///
  /// In en, this message translates to:
  /// **'Choose a date from {first} to {last}'**
  String errorDateRange(String first, String last);

  /// No description provided for @errorReason.
  ///
  /// In en, this message translates to:
  /// **'Write between 10 and 500 characters, in one paragraph'**
  String get errorReason;

  /// No description provided for @errorReasonHidden.
  ///
  /// In en, this message translates to:
  /// **'The reason has a hidden or control character. Type the text again instead of pasting it.'**
  String get errorReasonHidden;

  /// No description provided for @errorReasonEmoji.
  ///
  /// In en, this message translates to:
  /// **'Combined emoji, such as families or professions, are not allowed. Remove it or use a simple one.'**
  String get errorReasonEmoji;

  /// No description provided for @errorDuplicate.
  ///
  /// In en, this message translates to:
  /// **'An active exception already exists. It expires on {date}.'**
  String errorDuplicate(String date);

  /// No description provided for @expiresInDays.
  ///
  /// In en, this message translates to:
  /// **'{date} (UTC), {days, plural, =1{1 day} other{{days} days}}'**
  String expiresInDays(String date, int days);

  /// No description provided for @reviewHookNote.
  ///
  /// In en, this message translates to:
  /// **'It applies as soon as it is registered. No second person approves it.'**
  String get reviewHookNote;

  /// No description provided for @reviewCheckovNote.
  ///
  /// In en, this message translates to:
  /// **'It will not be in force yet. You take the entry to the rules repository.'**
  String get reviewCheckovNote;

  /// No description provided for @duplicatesNotChecked.
  ///
  /// In en, this message translates to:
  /// **'The Checkov copy is not available. Duplicates could not be checked.'**
  String get duplicatesNotChecked;

  /// No description provided for @registerException.
  ///
  /// In en, this message translates to:
  /// **'Register exception'**
  String get registerException;

  /// No description provided for @prepareEntry.
  ///
  /// In en, this message translates to:
  /// **'Prepare entry'**
  String get prepareEntry;

  /// No description provided for @registerAndPrepare.
  ///
  /// In en, this message translates to:
  /// **'Register and prepare entry'**
  String get registerAndPrepare;

  /// No description provided for @runSimulation.
  ///
  /// In en, this message translates to:
  /// **'Run simulation'**
  String get runSimulation;

  /// No description provided for @registering.
  ///
  /// In en, this message translates to:
  /// **'Registering…'**
  String get registering;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get preparing;

  /// No description provided for @simulating.
  ///
  /// In en, this message translates to:
  /// **'Simulating…'**
  String get simulating;

  /// No description provided for @backToEdit.
  ///
  /// In en, this message translates to:
  /// **'Back to edit'**
  String get backToEdit;

  /// No description provided for @discardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this exception?'**
  String get discardTitle;

  /// No description provided for @discardMessage.
  ///
  /// In en, this message translates to:
  /// **'Your changes will be lost.'**
  String get discardMessage;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @simulationCompleted.
  ///
  /// In en, this message translates to:
  /// **'Simulation completed. Nothing was registered.'**
  String get simulationCompleted;

  /// No description provided for @resultNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'We could not confirm the result. Look at the list before trying again.'**
  String get resultNotConfirmed;

  /// No description provided for @goToExceptions.
  ///
  /// In en, this message translates to:
  /// **'Go to exceptions'**
  String get goToExceptions;

  /// No description provided for @engineState.
  ///
  /// In en, this message translates to:
  /// **'{engine}: {state}'**
  String engineState(String engine, String state);

  /// No description provided for @stateRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered'**
  String get stateRegistered;

  /// No description provided for @statePrepared.
  ///
  /// In en, this message translates to:
  /// **'Prepared - not in force'**
  String get statePrepared;

  /// No description provided for @stateNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'Not registered'**
  String get stateNotRegistered;

  /// No description provided for @stateNotPrepared.
  ///
  /// In en, this message translates to:
  /// **'Not prepared'**
  String get stateNotPrepared;

  /// No description provided for @stateNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed'**
  String get stateNotConfirmed;

  /// No description provided for @validThrough.
  ///
  /// In en, this message translates to:
  /// **'Valid through the end of {date} (UTC)'**
  String validThrough(String date);

  /// No description provided for @copyEntry.
  ///
  /// In en, this message translates to:
  /// **'Copy entry'**
  String get copyEntry;

  /// No description provided for @entryCopied.
  ///
  /// In en, this message translates to:
  /// **'Entry copied'**
  String get entryCopied;

  /// No description provided for @whatRemains.
  ///
  /// In en, this message translates to:
  /// **'What remains:'**
  String get whatRemains;

  /// No description provided for @stepPullRequest.
  ///
  /// In en, this message translates to:
  /// **'1. Add the entry to the exceptions file with a pull request.'**
  String get stepPullRequest;

  /// No description provided for @stepRelease.
  ///
  /// In en, this message translates to:
  /// **'2. After the review and merge, publish a release.'**
  String get stepRelease;

  /// No description provided for @stepUpdate.
  ///
  /// In en, this message translates to:
  /// **'3. Update the repository that needs it to that release.'**
  String get stepUpdate;

  /// No description provided for @emptyListNote.
  ///
  /// In en, this message translates to:
  /// **'If the list is empty ([]), delete the brackets and put the entry under it.'**
  String get emptyListNote;

  /// No description provided for @openRulesRepository.
  ///
  /// In en, this message translates to:
  /// **'Open the rules repository'**
  String get openRulesRepository;

  /// No description provided for @replaceExpiredEntry.
  ///
  /// In en, this message translates to:
  /// **'An expired entry exists for the same scope. Replace it with this one.'**
  String get replaceExpiredEntry;

  /// No description provided for @hookNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Hook exceptions are not available now. Nothing was registered.'**
  String get hookNotAvailable;

  /// No description provided for @checkovNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Checkov exceptions are not available now. Nothing was prepared.'**
  String get checkovNotAvailable;

  /// No description provided for @registerAnother.
  ///
  /// In en, this message translates to:
  /// **'Register another'**
  String get registerAnother;

  /// No description provided for @errorLogicalNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'This control covers the whole stack. It takes no logical ID'**
  String get errorLogicalNotAllowed;

  /// No description provided for @fieldCause.
  ///
  /// In en, this message translates to:
  /// **'{field}: {cause}'**
  String fieldCause(String field, String cause);

  /// No description provided for @accounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accounts;

  /// No description provided for @addAccount.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addAccount;

  /// No description provided for @removeAccount.
  ///
  /// In en, this message translates to:
  /// **'Remove account {id}'**
  String removeAccount(String id);

  /// No description provided for @combinationTotal.
  ///
  /// In en, this message translates to:
  /// **'{accounts, plural, =1{1 account} other{{accounts} accounts}} x {regions, plural, =1{1 Region} other{{regions} Regions}} = {total, plural, =1{1 exception} other{{total} exceptions}} (max {max})'**
  String combinationTotal(int accounts, int regions, int total, int max);

  /// No description provided for @exceptionsToRegister.
  ///
  /// In en, this message translates to:
  /// **'{count} exceptions will be registered'**
  String exceptionsToRegister(int count);

  /// No description provided for @exceptionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} exceptions'**
  String exceptionsCount(int count);

  /// No description provided for @registerMany.
  ///
  /// In en, this message translates to:
  /// **'Register {count} exceptions'**
  String registerMany(int count);

  /// No description provided for @registerManyAndPrepare.
  ///
  /// In en, this message translates to:
  /// **'Register {count} and prepare entry'**
  String registerManyAndPrepare(int count);

  /// No description provided for @registeringOf.
  ///
  /// In en, this message translates to:
  /// **'Registering {position} of {total}…'**
  String registeringOf(int position, int total);

  /// No description provided for @simulatingOf.
  ///
  /// In en, this message translates to:
  /// **'Simulating {position} of {total}…'**
  String simulatingOf(int position, int total);

  /// No description provided for @willNotBeSent.
  ///
  /// In en, this message translates to:
  /// **'Already has an active exception until {date}. It will not be sent'**
  String willNotBeSent(String date);

  /// No description provided for @combination.
  ///
  /// In en, this message translates to:
  /// **'{account}  {region}'**
  String combination(String account, String region);

  /// No description provided for @combinationState.
  ///
  /// In en, this message translates to:
  /// **'{account}  {region}  {state}'**
  String combinationState(String account, String region, String state);

  /// No description provided for @stateNotSent.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get stateNotSent;

  /// No description provided for @tryAgainCount.
  ///
  /// In en, this message translates to:
  /// **'Try again ({count})'**
  String tryAgainCount(int count);

  /// No description provided for @registeredOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} registered'**
  String registeredOf(int done, int total);

  /// No description provided for @simulatedOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} simulated. Nothing was registered.'**
  String simulatedOf(int done, int total);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
