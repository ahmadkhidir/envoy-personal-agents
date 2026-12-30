import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'settings_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of SettingsLocalizations
/// returned by `SettingsLocalizations.of(context)`.
///
/// Applications need to include `SettingsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/settings_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: SettingsLocalizations.localizationsDelegates,
///   supportedLocales: SettingsLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the SettingsLocalizations.supportedLocales
/// property.
abstract class SettingsLocalizations {
  SettingsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static SettingsLocalizations of(BuildContext context) {
    return Localizations.of<SettingsLocalizations>(
      context,
      SettingsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<SettingsLocalizations> delegate =
      _SettingsLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your settings…'**
  String get settingsLoading;

  /// No description provided for @settingsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your settings'**
  String get settingsLoadErrorTitle;

  /// No description provided for @settingsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your settings'**
  String get settingsRefreshErrorTitle;

  /// No description provided for @settingsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get settingsOfflineTitle;

  /// No description provided for @settingsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing the settings saved on this device. Reconnect to change your account.'**
  String get settingsOfflineMessage;

  /// No description provided for @settingsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your settings.'**
  String get settingsOfflineNoCacheMessage;

  /// No description provided for @settingsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Profile, email, security, privacy request, and account lifecycle changes are unavailable until you reconnect.'**
  String get settingsOfflineBlockedReason;

  /// No description provided for @settingsLegalGateBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Accept the updated legal documents before changing account or security settings.'**
  String get settingsLegalGateBlockedReason;

  /// No description provided for @settingsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get settingsIssueNetwork;

  /// No description provided for @settingsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get settingsIssueService;

  /// No description provided for @settingsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get settingsIssueUnexpected;

  /// No description provided for @settingsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get settingsIssueUnauthorized;

  /// No description provided for @settingsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get settingsIssuePermission;

  /// No description provided for @settingsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That item is no longer available.'**
  String get settingsIssueNotFound;

  /// No description provided for @settingsIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That change conflicts with the latest account state. Refresh and try again.'**
  String get settingsIssueConflict;

  /// Throttled account action with a server-provided retry-after delay.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} seconds.'**
  String settingsIssueThrottled(int seconds);

  /// No description provided for @settingsIssueThrottledNoWait.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get settingsIssueThrottledNoWait;

  /// No description provided for @settingsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get settingsIssueBusy;

  /// No description provided for @settingsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get settingsIssueOffline;

  /// No description provided for @settingsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest settings before this change can be saved.'**
  String get settingsIssueAwaitingRefresh;

  /// No description provided for @settingsIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest settings couldn\'t be refreshed. Try again before making changes.'**
  String get settingsIssueReconciliationFailed;

  /// No description provided for @settingsIssueLegalGate.
  ///
  /// In en, this message translates to:
  /// **'Accept the updated legal documents before changing account or security settings.'**
  String get settingsIssueLegalGate;

  /// No description provided for @settingsIssueDisplayNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a display name.'**
  String get settingsIssueDisplayNameRequired;

  /// No description provided for @settingsIssueDisplayNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Display name must be 100 characters or fewer.'**
  String get settingsIssueDisplayNameTooLong;

  /// No description provided for @settingsIssueLocaleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a locale, such as en-US.'**
  String get settingsIssueLocaleRequired;

  /// No description provided for @settingsIssueLocaleTooLong.
  ///
  /// In en, this message translates to:
  /// **'Locale must be 20 characters or fewer.'**
  String get settingsIssueLocaleTooLong;

  /// No description provided for @settingsIssueEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a new email address.'**
  String get settingsIssueEmailRequired;

  /// No description provided for @settingsIssueEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get settingsIssueEmailInvalid;

  /// No description provided for @settingsIssueCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code from your email.'**
  String get settingsIssueCodeRequired;

  /// No description provided for @settingsIssueCredentialRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a new sign-in credential.'**
  String get settingsIssueCredentialRequired;

  /// No description provided for @settingsIssueSettingsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t open Envoy\'s notification settings. Open your device Settings app instead.'**
  String get settingsIssueSettingsUnavailable;

  /// No description provided for @settingsIssueDownloadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This completed export isn\'t available to download right now.'**
  String get settingsIssueDownloadUnavailable;

  /// No description provided for @settingsIssueExportDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'The export couldn\'t be saved or shared. Try again.'**
  String get settingsIssueExportDeliveryFailed;

  /// No description provided for @settingsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get settingsIssueGeneric;

  /// No description provided for @settingsAccountDetailsHeading.
  ///
  /// In en, this message translates to:
  /// **'Account details'**
  String get settingsAccountDetailsHeading;

  /// No description provided for @settingsAccountDetailsDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep the name and locale your personal agent uses.'**
  String get settingsAccountDetailsDescription;

  /// No description provided for @settingsDisplayNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get settingsDisplayNameLabel;

  /// No description provided for @settingsLocaleLabel.
  ///
  /// In en, this message translates to:
  /// **'Locale'**
  String get settingsLocaleLabel;

  /// No description provided for @settingsLocaleHelper.
  ///
  /// In en, this message translates to:
  /// **'Use a language tag like en-US.'**
  String get settingsLocaleHelper;

  /// No description provided for @settingsSaveProfileAction.
  ///
  /// In en, this message translates to:
  /// **'Save profile'**
  String get settingsSaveProfileAction;

  /// No description provided for @settingsSavingProfile.
  ///
  /// In en, this message translates to:
  /// **'Saving profile…'**
  String get settingsSavingProfile;

  /// No description provided for @settingsProfileErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your profile'**
  String get settingsProfileErrorTitle;

  /// No description provided for @settingsCurrentEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Current email'**
  String get settingsCurrentEmailLabel;

  /// Current email verification timestamp line.
  ///
  /// In en, this message translates to:
  /// **'Verified {date}'**
  String settingsEmailVerifiedAt(String date);

  /// No description provided for @settingsEmailNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet'**
  String get settingsEmailNotVerified;

  /// No description provided for @settingsEmailChangeHeading.
  ///
  /// In en, this message translates to:
  /// **'Change email'**
  String get settingsEmailChangeHeading;

  /// No description provided for @settingsNewEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'New email address'**
  String get settingsNewEmailLabel;

  /// No description provided for @settingsSendVerificationCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Send verification code'**
  String get settingsSendVerificationCodeAction;

  /// No description provided for @settingsSendingCode.
  ///
  /// In en, this message translates to:
  /// **'Sending verification code…'**
  String get settingsSendingCode;

  /// No description provided for @settingsEmailErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t start the email change'**
  String get settingsEmailErrorTitle;

  /// No description provided for @settingsPendingEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your new email'**
  String get settingsPendingEmailTitle;

  /// Pending email notice naming the address awaiting verification.
  ///
  /// In en, this message translates to:
  /// **'We sent a verification code to {email}. Your current email stays active until you verify it.'**
  String settingsPendingEmailMessage(String email);

  /// No description provided for @settingsResendCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get settingsResendCodeAction;

  /// No description provided for @settingsResendingCode.
  ///
  /// In en, this message translates to:
  /// **'Resending code…'**
  String get settingsResendingCode;

  /// No description provided for @settingsCancelEmailChangeAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel email change'**
  String get settingsCancelEmailChangeAction;

  /// No description provided for @settingsCancellingEmailChange.
  ///
  /// In en, this message translates to:
  /// **'Cancelling email change…'**
  String get settingsCancellingEmailChange;

  /// No description provided for @settingsResendErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t resend the code'**
  String get settingsResendErrorTitle;

  /// No description provided for @settingsCancelErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t cancel the email change'**
  String get settingsCancelErrorTitle;

  /// No description provided for @settingsVerificationCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get settingsVerificationCodeLabel;

  /// No description provided for @settingsVerifyEmailAction.
  ///
  /// In en, this message translates to:
  /// **'Verify new email'**
  String get settingsVerifyEmailAction;

  /// No description provided for @settingsVerifyingEmail.
  ///
  /// In en, this message translates to:
  /// **'Verifying new email…'**
  String get settingsVerifyingEmail;

  /// No description provided for @settingsCodeErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work'**
  String get settingsCodeErrorTitle;

  /// No description provided for @settingsSecurityHeading.
  ///
  /// In en, this message translates to:
  /// **'Sign-in security'**
  String get settingsSecurityHeading;

  /// No description provided for @settingsMfaTitle.
  ///
  /// In en, this message translates to:
  /// **'Multi-factor authentication'**
  String get settingsMfaTitle;

  /// No description provided for @settingsMfaDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, signing in asks for a second-factor code sent to your email after your password is verified.'**
  String get settingsMfaDescription;

  /// No description provided for @settingsMfaErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t update multi-factor authentication'**
  String get settingsMfaErrorTitle;

  /// No description provided for @settingsCredentialHeading.
  ///
  /// In en, this message translates to:
  /// **'Change sign-in credential'**
  String get settingsCredentialHeading;

  /// No description provided for @settingsNewCredentialLabel.
  ///
  /// In en, this message translates to:
  /// **'New sign-in credential'**
  String get settingsNewCredentialLabel;

  /// No description provided for @settingsCredentialHelper.
  ///
  /// In en, this message translates to:
  /// **'Saving a new credential records the change time and signs out your other active sessions.'**
  String get settingsCredentialHelper;

  /// No description provided for @settingsUpdateCredentialAction.
  ///
  /// In en, this message translates to:
  /// **'Update sign-in credential'**
  String get settingsUpdateCredentialAction;

  /// No description provided for @settingsUpdatingCredential.
  ///
  /// In en, this message translates to:
  /// **'Updating sign-in credential…'**
  String get settingsUpdatingCredential;

  /// No description provided for @settingsCredentialErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t update your sign-in credential'**
  String get settingsCredentialErrorTitle;

  /// Timestamp of the last sign-in credential change.
  ///
  /// In en, this message translates to:
  /// **'Last changed {date}'**
  String settingsCredentialLastChanged(String date);

  /// No description provided for @settingsSessionsHeading.
  ///
  /// In en, this message translates to:
  /// **'Active sessions'**
  String get settingsSessionsHeading;

  /// No description provided for @settingsSessionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading active sessions…'**
  String get settingsSessionsLoading;

  /// No description provided for @settingsSessionsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load active sessions'**
  String get settingsSessionsErrorTitle;

  /// No description provided for @settingsSessionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your active signed-in sessions will appear here.'**
  String get settingsSessionsEmpty;

  /// No description provided for @settingsPlatformIos.
  ///
  /// In en, this message translates to:
  /// **'iOS'**
  String get settingsPlatformIos;

  /// No description provided for @settingsPlatformAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android'**
  String get settingsPlatformAndroid;

  /// Platform label for one signed-in session.
  ///
  /// In en, this message translates to:
  /// **'Platform: {platform}'**
  String settingsSessionPlatform(String platform);

  /// Last activity timestamp for one signed-in session.
  ///
  /// In en, this message translates to:
  /// **'Last active {date}'**
  String settingsSessionLastActive(String date);

  /// No description provided for @settingsSessionStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get settingsSessionStatusActive;

  /// No description provided for @settingsSessionStatusRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get settingsSessionStatusRevoked;

  /// No description provided for @settingsRevokeSessionAction.
  ///
  /// In en, this message translates to:
  /// **'Revoke session'**
  String get settingsRevokeSessionAction;

  /// No description provided for @settingsRevokingSession.
  ///
  /// In en, this message translates to:
  /// **'Revoking session…'**
  String get settingsRevokingSession;

  /// No description provided for @settingsRevokeErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t revoke that session'**
  String get settingsRevokeErrorTitle;

  /// No description provided for @settingsLegalHeading.
  ///
  /// In en, this message translates to:
  /// **'Legal documents'**
  String get settingsLegalHeading;

  /// No description provided for @settingsLegalDocumentTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Service'**
  String get settingsLegalDocumentTerms;

  /// No description provided for @settingsLegalDocumentPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get settingsLegalDocumentPrivacy;

  /// No description provided for @settingsLegalDocumentAiDisclosure.
  ///
  /// In en, this message translates to:
  /// **'AI Disclosure'**
  String get settingsLegalDocumentAiDisclosure;

  /// No description provided for @settingsLegalLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading legal documents…'**
  String get settingsLegalLoading;

  /// No description provided for @settingsLegalLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load legal documents'**
  String get settingsLegalLoadErrorTitle;

  /// No description provided for @settingsLegalPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Updated legal documents need your acceptance'**
  String get settingsLegalPendingTitle;

  /// No description provided for @settingsLegalPendingMessage.
  ///
  /// In en, this message translates to:
  /// **'Account and agent actions pause until you review and accept the updated versions.'**
  String get settingsLegalPendingMessage;

  /// Pending legal notice naming one updated document.
  ///
  /// In en, this message translates to:
  /// **'{document} has an updated version waiting.'**
  String settingsLegalPendingSingle(String document);

  /// Pending legal notice when more than one document needs acceptance.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 legal document has an updated version waiting.} other{{count} legal documents have updated versions waiting.}}'**
  String settingsLegalPendingMultiple(int count);

  /// Accepted legal document version and acceptance timestamp.
  ///
  /// In en, this message translates to:
  /// **'Accepted version {version} on {date}'**
  String settingsLegalAcceptedVersion(String version, String date);

  /// No description provided for @settingsLegalNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'Not accepted yet'**
  String get settingsLegalNotAccepted;

  /// Current published legal document version.
  ///
  /// In en, this message translates to:
  /// **'Current published version {version}'**
  String settingsLegalCurrentVersion(String version);

  /// No description provided for @settingsLegalNeedsAcceptance.
  ///
  /// In en, this message translates to:
  /// **'Needs acceptance'**
  String get settingsLegalNeedsAcceptance;

  /// No description provided for @settingsLegalViewAction.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get settingsLegalViewAction;

  /// No description provided for @settingsLegalAcceptAction.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get settingsLegalAcceptAction;

  /// No description provided for @settingsLegalAccepting.
  ///
  /// In en, this message translates to:
  /// **'Accepting…'**
  String get settingsLegalAccepting;

  /// No description provided for @settingsLegalAcceptErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your acceptance'**
  String get settingsLegalAcceptErrorTitle;

  /// No description provided for @settingsNoLegalDocuments.
  ///
  /// In en, this message translates to:
  /// **'No legal documents are available right now.'**
  String get settingsNoLegalDocuments;

  /// No description provided for @settingsPrivacyHeading.
  ///
  /// In en, this message translates to:
  /// **'Privacy requests'**
  String get settingsPrivacyHeading;

  /// No description provided for @settingsPrivacyDescription.
  ///
  /// In en, this message translates to:
  /// **'Ask for a copy of your data, a correction, or erasure. Each request appears here with its status.'**
  String get settingsPrivacyDescription;

  /// No description provided for @settingsPrivacyLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading privacy requests…'**
  String get settingsPrivacyLoading;

  /// No description provided for @settingsPrivacyLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your privacy requests'**
  String get settingsPrivacyLoadErrorTitle;

  /// No description provided for @settingsPrivacyEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No privacy requests yet'**
  String get settingsPrivacyEmptyTitle;

  /// No description provided for @settingsPrivacyEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Request an export, access copy, correction, or erasure of your account data when you need it.'**
  String get settingsPrivacyEmptyMessage;

  /// No description provided for @settingsPrivacyRequestExportAction.
  ///
  /// In en, this message translates to:
  /// **'Request data export'**
  String get settingsPrivacyRequestExportAction;

  /// No description provided for @settingsPrivacyRequestAccessAction.
  ///
  /// In en, this message translates to:
  /// **'Request access'**
  String get settingsPrivacyRequestAccessAction;

  /// No description provided for @settingsPrivacyRequestCorrectionAction.
  ///
  /// In en, this message translates to:
  /// **'Request correction'**
  String get settingsPrivacyRequestCorrectionAction;

  /// No description provided for @settingsPrivacyRequestErasureAction.
  ///
  /// In en, this message translates to:
  /// **'Request erasure'**
  String get settingsPrivacyRequestErasureAction;

  /// No description provided for @settingsPrivacySubmittingAction.
  ///
  /// In en, this message translates to:
  /// **'Sending request…'**
  String get settingsPrivacySubmittingAction;

  /// No description provided for @settingsPrivacySubmitErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t submit that privacy request'**
  String get settingsPrivacySubmitErrorTitle;

  /// No description provided for @settingsPrivacyExistingNotice.
  ///
  /// In en, this message translates to:
  /// **'You already have an open request of this type. We\'ve shown it below instead of creating a duplicate.'**
  String get settingsPrivacyExistingNotice;

  /// No description provided for @settingsPrivacySubmittedNotice.
  ///
  /// In en, this message translates to:
  /// **'Your privacy request was submitted.'**
  String get settingsPrivacySubmittedNotice;

  /// No description provided for @settingsPrivacyTypeAccess.
  ///
  /// In en, this message translates to:
  /// **'Access'**
  String get settingsPrivacyTypeAccess;

  /// No description provided for @settingsPrivacyTypeExport.
  ///
  /// In en, this message translates to:
  /// **'Data export'**
  String get settingsPrivacyTypeExport;

  /// No description provided for @settingsPrivacyTypeCorrection.
  ///
  /// In en, this message translates to:
  /// **'Correction'**
  String get settingsPrivacyTypeCorrection;

  /// No description provided for @settingsPrivacyTypeErasure.
  ///
  /// In en, this message translates to:
  /// **'Erasure'**
  String get settingsPrivacyTypeErasure;

  /// No description provided for @settingsPrivacyStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get settingsPrivacyStatusOpen;

  /// No description provided for @settingsPrivacyStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get settingsPrivacyStatusInProgress;

  /// No description provided for @settingsPrivacyStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get settingsPrivacyStatusCompleted;

  /// No description provided for @settingsPrivacyStatusRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get settingsPrivacyStatusRejected;

  /// Privacy request creation timestamp.
  ///
  /// In en, this message translates to:
  /// **'Requested {date}'**
  String settingsPrivacyRequestedAt(String date);

  /// Privacy request completion timestamp.
  ///
  /// In en, this message translates to:
  /// **'Completed {date}'**
  String settingsPrivacyCompletedAt(String date);

  /// No description provided for @settingsDownloadExportAction.
  ///
  /// In en, this message translates to:
  /// **'Download data export'**
  String get settingsDownloadExportAction;

  /// No description provided for @settingsDownloadingExport.
  ///
  /// In en, this message translates to:
  /// **'Preparing your export…'**
  String get settingsDownloadingExport;

  /// No description provided for @settingsDownloadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t download that export'**
  String get settingsDownloadErrorTitle;

  /// No description provided for @settingsDownloadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This completed export isn\'t available to download right now.'**
  String get settingsDownloadUnavailable;

  /// No description provided for @settingsExportDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'The export couldn\'t be saved or shared. Try again.'**
  String get settingsExportDeliveryFailed;

  /// No description provided for @settingsNavigationHeading.
  ///
  /// In en, this message translates to:
  /// **'More settings'**
  String get settingsNavigationHeading;

  /// No description provided for @settingsNavAgentControls.
  ///
  /// In en, this message translates to:
  /// **'Agent Controls'**
  String get settingsNavAgentControls;

  /// No description provided for @settingsNavAgentControlsDescription.
  ///
  /// In en, this message translates to:
  /// **'Policies, connected accounts, and spending'**
  String get settingsNavAgentControlsDescription;

  /// No description provided for @settingsNavMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get settingsNavMemory;

  /// No description provided for @settingsNavMemoryDescription.
  ///
  /// In en, this message translates to:
  /// **'What your personal agent remembers'**
  String get settingsNavMemoryDescription;

  /// No description provided for @settingsNavOnboarding.
  ///
  /// In en, this message translates to:
  /// **'Onboarding'**
  String get settingsNavOnboarding;

  /// No description provided for @settingsNavOnboardingDescription.
  ///
  /// In en, this message translates to:
  /// **'Reopen your setup checklist'**
  String get settingsNavOnboardingDescription;

  /// No description provided for @settingsNavNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNavNotifications;

  /// No description provided for @settingsNavNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Invitations, approvals, and activity'**
  String get settingsNavNotificationsDescription;

  /// No description provided for @settingsNavOwnerProfile.
  ///
  /// In en, this message translates to:
  /// **'Owner Profile'**
  String get settingsNavOwnerProfile;

  /// No description provided for @settingsNavOwnerProfileDescription.
  ///
  /// In en, this message translates to:
  /// **'What your personal agent knows about you'**
  String get settingsNavOwnerProfileDescription;

  /// No description provided for @settingsNavPaymentMethods.
  ///
  /// In en, this message translates to:
  /// **'Payment Methods'**
  String get settingsNavPaymentMethods;

  /// No description provided for @settingsNavPaymentMethodsDescription.
  ///
  /// In en, this message translates to:
  /// **'Cards and purchase history'**
  String get settingsNavPaymentMethodsDescription;

  /// No description provided for @settingsNavSafetyHelp.
  ///
  /// In en, this message translates to:
  /// **'Safety & Help'**
  String get settingsNavSafetyHelp;

  /// No description provided for @settingsNavSafetyHelpDescription.
  ///
  /// In en, this message translates to:
  /// **'Blocked owners, reports, and support'**
  String get settingsNavSafetyHelpDescription;

  /// No description provided for @settingsDeviceNotifications.
  ///
  /// In en, this message translates to:
  /// **'Device notification settings'**
  String get settingsDeviceNotifications;

  /// No description provided for @settingsDeviceNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Open Envoy\'s notification settings on this device'**
  String get settingsDeviceNotificationsDescription;

  /// No description provided for @settingsDeviceNotificationsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t open device settings'**
  String get settingsDeviceNotificationsErrorTitle;

  /// No description provided for @settingsDeviceNotificationsErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Open your device Settings app to change notifications for Envoy.'**
  String get settingsDeviceNotificationsErrorMessage;

  /// No description provided for @settingsLifecycleHeading.
  ///
  /// In en, this message translates to:
  /// **'Account lifecycle'**
  String get settingsLifecycleHeading;

  /// No description provided for @settingsLifecycleDescription.
  ///
  /// In en, this message translates to:
  /// **'Sign out on this device, or deactivate or delete your account.'**
  String get settingsLifecycleDescription;

  /// No description provided for @settingsSignOutAction.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get settingsSignOutAction;

  /// No description provided for @settingsSigningOut.
  ///
  /// In en, this message translates to:
  /// **'Signing out…'**
  String get settingsSigningOut;

  /// No description provided for @settingsSignOutErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t sign you out'**
  String get settingsSignOutErrorTitle;

  /// No description provided for @settingsDeactivateAction.
  ///
  /// In en, this message translates to:
  /// **'Deactivate account'**
  String get settingsDeactivateAction;

  /// No description provided for @settingsDeactivateTitle.
  ///
  /// In en, this message translates to:
  /// **'Deactivate your account?'**
  String get settingsDeactivateTitle;

  /// Deactivation confirmation naming the account owner.
  ///
  /// In en, this message translates to:
  /// **'Deactivate {name}\'s account? Your personal agent will stop all actions, and you\'ll be signed out.'**
  String settingsDeactivateMessage(String name);

  /// No description provided for @settingsDeactivateConsequence.
  ///
  /// In en, this message translates to:
  /// **'You can reactivate the account the next time you sign in. Until then, your personal agent cannot act.'**
  String get settingsDeactivateConsequence;

  /// No description provided for @settingsDeactivateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Deactivate account'**
  String get settingsDeactivateConfirm;

  /// No description provided for @settingsDeactivateError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t deactivate your account. It is still active. Try again.'**
  String get settingsDeactivateError;

  /// No description provided for @settingsDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsDeleteAction;

  /// No description provided for @settingsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get settingsDeleteTitle;

  /// Deletion confirmation naming the account owner.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}\'s account? Your personal agent will stop all actions, and you\'ll be signed out.'**
  String settingsDeleteMessage(String name);

  /// No description provided for @settingsDeleteConsequence.
  ///
  /// In en, this message translates to:
  /// **'Account deletion is permanent. Data retention follows Envoy\'s retention rules.'**
  String get settingsDeleteConsequence;

  /// No description provided for @settingsDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsDeleteConfirm;

  /// No description provided for @settingsDeleteError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete your account. It is still active. Try again.'**
  String get settingsDeleteError;

  /// No description provided for @settingsOfflineConfirmReason.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to confirm this account change.'**
  String get settingsOfflineConfirmReason;

  /// No description provided for @settingsProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved.'**
  String get settingsProfileSaved;

  /// No description provided for @settingsEmailCodeSent.
  ///
  /// In en, this message translates to:
  /// **'Verification code sent.'**
  String get settingsEmailCodeSent;

  /// No description provided for @settingsEmailCodeResent.
  ///
  /// In en, this message translates to:
  /// **'A new verification code was sent.'**
  String get settingsEmailCodeResent;

  /// No description provided for @settingsEmailChangeCancelled.
  ///
  /// In en, this message translates to:
  /// **'Email change cancelled.'**
  String get settingsEmailChangeCancelled;

  /// No description provided for @settingsEmailVerified.
  ///
  /// In en, this message translates to:
  /// **'Email updated.'**
  String get settingsEmailVerified;

  /// No description provided for @settingsMfaUpdated.
  ///
  /// In en, this message translates to:
  /// **'Multi-factor authentication updated.'**
  String get settingsMfaUpdated;

  /// No description provided for @settingsCredentialUpdated.
  ///
  /// In en, this message translates to:
  /// **'Sign-in credential updated. Your other sessions were signed out.'**
  String get settingsCredentialUpdated;

  /// No description provided for @settingsLegalAccepted.
  ///
  /// In en, this message translates to:
  /// **'Legal document accepted.'**
  String get settingsLegalAccepted;

  /// No description provided for @settingsSessionRevoked.
  ///
  /// In en, this message translates to:
  /// **'Session revoked.'**
  String get settingsSessionRevoked;

  /// No description provided for @settingsDownloadedExport.
  ///
  /// In en, this message translates to:
  /// **'Your export is ready to save or share.'**
  String get settingsDownloadedExport;
}

class _SettingsLocalizationsDelegate
    extends LocalizationsDelegate<SettingsLocalizations> {
  const _SettingsLocalizationsDelegate();

  @override
  Future<SettingsLocalizations> load(Locale locale) {
    return SynchronousFuture<SettingsLocalizations>(
      lookupSettingsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_SettingsLocalizationsDelegate old) => false;
}

SettingsLocalizations lookupSettingsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SettingsLocalizationsEn();
  }

  throw FlutterError(
    'SettingsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
