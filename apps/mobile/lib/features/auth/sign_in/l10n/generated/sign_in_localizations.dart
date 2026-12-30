import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'sign_in_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of SignInLocalizations
/// returned by `SignInLocalizations.of(context)`.
///
/// Applications need to include `SignInLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/sign_in_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: SignInLocalizations.localizationsDelegates,
///   supportedLocales: SignInLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the SignInLocalizations.supportedLocales
/// property.
abstract class SignInLocalizations {
  SignInLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static SignInLocalizations of(BuildContext context) {
    return Localizations.of<SignInLocalizations>(context, SignInLocalizations)!;
  }

  static const LocalizationsDelegate<SignInLocalizations> delegate =
      _SignInLocalizationsDelegate();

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

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// No description provided for @signInWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get signInWelcomeTitle;

  /// No description provided for @signInWelcomeMessage.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue with your personal agent.'**
  String get signInWelcomeMessage;

  /// No description provided for @signInEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get signInEmailLabel;

  /// No description provided for @signInEmailHint.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get signInEmailHint;

  /// No description provided for @signInCredentialLabel.
  ///
  /// In en, this message translates to:
  /// **'Sign-in credential'**
  String get signInCredentialLabel;

  /// No description provided for @signInContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get signInContinue;

  /// No description provided for @signInSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Signing you in…'**
  String get signInSubmitting;

  /// No description provided for @signInCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signInCreateAccount;

  /// No description provided for @signInRecoverAccess.
  ///
  /// In en, this message translates to:
  /// **'Recover Access'**
  String get signInRecoverAccess;

  /// No description provided for @signInEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address.'**
  String get signInEmailRequired;

  /// No description provided for @signInEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get signInEmailInvalid;

  /// No description provided for @signInCredentialRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your sign-in credential.'**
  String get signInCredentialRequired;

  /// No description provided for @signInErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign-in couldn\'t finish'**
  String get signInErrorTitle;

  /// No description provided for @signInErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'That email and sign-in credential don\'t match. Check them and try again.'**
  String get signInErrorInvalidCredentials;

  /// No description provided for @signInErrorEmailNotFound.
  ///
  /// In en, this message translates to:
  /// **'No Envoy account uses that email. Create one to get started.'**
  String get signInErrorEmailNotFound;

  /// No description provided for @signInErrorTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get signInErrorTooManyRequests;

  /// Throttled sign-in message with the server-provided wait time.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in {seconds} seconds.'**
  String signInErrorTooManyRequestsWait(int seconds);

  /// No description provided for @signInErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t connect. Check your internet connection and try again.'**
  String get signInErrorNetwork;

  /// No description provided for @signInErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t finish signing you in. Try again.'**
  String get signInErrorService;

  /// No description provided for @signInErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again.'**
  String get signInErrorUnexpected;

  /// No description provided for @signInErrorIdentity.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in session ended. Enter your details and try again.'**
  String get signInErrorIdentity;

  /// No description provided for @signInErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Sign-in could not be completed. Please try again.'**
  String get signInErrorGeneric;

  /// No description provided for @signInRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get signInRetry;

  /// No description provided for @signInOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get signInOfflineTitle;

  /// No description provided for @signInOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Signing in needs a connection. Reconnect to continue.'**
  String get signInOfflineMessage;

  /// No description provided for @signInOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Signing in and recovery actions are unavailable until you reconnect.'**
  String get signInOfflineBlockedReason;

  /// No description provided for @signInReauthTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue'**
  String get signInReauthTitle;

  /// Notice naming the destination that opens after re-authentication.
  ///
  /// In en, this message translates to:
  /// **'Sign in to open {destination}.'**
  String signInReauthMessage(String destination);

  /// No description provided for @signInDestinationSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInDestinationSignIn;

  /// No description provided for @signInDestinationOwnerSessions.
  ///
  /// In en, this message translates to:
  /// **'Owner Sessions'**
  String get signInDestinationOwnerSessions;

  /// No description provided for @signInDestinationOwnerSession.
  ///
  /// In en, this message translates to:
  /// **'Owner Session'**
  String get signInDestinationOwnerSession;

  /// No description provided for @signInDestinationFriendConnections.
  ///
  /// In en, this message translates to:
  /// **'Friend Connections'**
  String get signInDestinationFriendConnections;

  /// No description provided for @signInDestinationFriendThread.
  ///
  /// In en, this message translates to:
  /// **'Friend Thread'**
  String get signInDestinationFriendThread;

  /// No description provided for @signInDestinationAgentControls.
  ///
  /// In en, this message translates to:
  /// **'Agent Controls'**
  String get signInDestinationAgentControls;

  /// No description provided for @signInDestinationMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get signInDestinationMemory;

  /// No description provided for @signInDestinationApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get signInDestinationApprovals;

  /// No description provided for @signInDestinationActionLog.
  ///
  /// In en, this message translates to:
  /// **'Action Log'**
  String get signInDestinationActionLog;

  /// No description provided for @signInDestinationSignUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signInDestinationSignUp;

  /// No description provided for @signInDestinationOnboarding.
  ///
  /// In en, this message translates to:
  /// **'Onboarding'**
  String get signInDestinationOnboarding;

  /// No description provided for @signInDestinationNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get signInDestinationNotifications;

  /// No description provided for @signInDestinationSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get signInDestinationSettings;

  /// No description provided for @signInDestinationOwnerProfile.
  ///
  /// In en, this message translates to:
  /// **'Owner Profile'**
  String get signInDestinationOwnerProfile;

  /// No description provided for @signInDestinationPaymentMethods.
  ///
  /// In en, this message translates to:
  /// **'Payment Methods'**
  String get signInDestinationPaymentMethods;

  /// No description provided for @signInDestinationSafetyHelp.
  ///
  /// In en, this message translates to:
  /// **'Safety & Help'**
  String get signInDestinationSafetyHelp;

  /// No description provided for @signInDestinationRecoverAccess.
  ///
  /// In en, this message translates to:
  /// **'Recover Access'**
  String get signInDestinationRecoverAccess;

  /// No description provided for @signInMfaTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get signInMfaTitle;

  /// MFA email-code challenge explanation naming the owner email.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {email}. Enter it to finish signing in.'**
  String signInMfaMessage(String email);

  /// No description provided for @signInMfaCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get signInMfaCodeLabel;

  /// No description provided for @signInMfaCodeHelper.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your email.'**
  String get signInMfaCodeHelper;

  /// No description provided for @signInMfaVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify code'**
  String get signInMfaVerify;

  /// No description provided for @signInMfaChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your code…'**
  String get signInMfaChecking;

  /// No description provided for @signInMfaCodeIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Enter all 6 digits.'**
  String get signInMfaCodeIncomplete;

  /// No description provided for @signInMfaErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work'**
  String get signInMfaErrorTitle;

  /// No description provided for @signInMfaErrorInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work. Check it and try again.'**
  String get signInMfaErrorInvalidCode;

  /// Legal re-acceptance notice title by pending document count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updated legal document} other{Updated legal documents}}'**
  String signInLegalTitle(int count);

  /// Legal re-acceptance notice explanation by pending document count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{An updated document needs your acceptance before you can finish signing in.} other{{count} updated documents need your acceptance before you can finish signing in.}}'**
  String signInLegalMessage(int count);

  /// Pending legal document version in the re-acceptance notice.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String signInLegalDocumentVersion(String version);

  /// No description provided for @signInLegalView.
  ///
  /// In en, this message translates to:
  /// **'View document'**
  String get signInLegalView;

  /// No description provided for @signInLegalAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get signInLegalAccept;

  /// No description provided for @signInLegalSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving your acceptance…'**
  String get signInLegalSaving;

  /// No description provided for @signInLegalErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Your acceptance wasn\'t saved'**
  String get signInLegalErrorTitle;

  /// No description provided for @signInLegalErrorFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in stays paused until the updated document is accepted. Try again.'**
  String get signInLegalErrorFailed;

  /// No description provided for @signInLegalErrorConflict.
  ///
  /// In en, this message translates to:
  /// **'A newer version of this document is available. Review it and accept again.'**
  String get signInLegalErrorConflict;

  /// No description provided for @signInReactivationTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account is deactivated'**
  String get signInReactivationTitle;

  /// No description provided for @signInReactivationMessage.
  ///
  /// In en, this message translates to:
  /// **'Reactivate your account to restore your personal agent and open Owner Sessions.'**
  String get signInReactivationMessage;

  /// No description provided for @signInReactivationAction.
  ///
  /// In en, this message translates to:
  /// **'Reactivate account'**
  String get signInReactivationAction;

  /// No description provided for @signInReactivationSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Reactivating your account…'**
  String get signInReactivationSubmitting;

  /// No description provided for @signInReactivationErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account couldn\'t be reactivated'**
  String get signInReactivationErrorTitle;

  /// No description provided for @signInReactivationErrorFailed.
  ///
  /// In en, this message translates to:
  /// **'Your account stays deactivated. Try again to restore it.'**
  String get signInReactivationErrorFailed;

  /// No description provided for @signInProvisioningTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal agent setup'**
  String get signInProvisioningTitle;

  /// No description provided for @signInProvisioningStatusPending.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get signInProvisioningStatusPending;

  /// No description provided for @signInProvisioningStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get signInProvisioningStatusReady;

  /// No description provided for @signInProvisioningPendingMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account is signed in. Your personal agent is still being set up.'**
  String get signInProvisioningPendingMessage;

  /// No description provided for @signInProvisioningErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal agent setup needs a retry'**
  String get signInProvisioningErrorTitle;

  /// No description provided for @signInProvisioningErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account is signed in, but your personal agent could not be set up yet.'**
  String get signInProvisioningErrorMessage;

  /// No description provided for @signInProvisioningReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'re signed in. Your personal agent is ready.'**
  String get signInProvisioningReadyMessage;

  /// No description provided for @signInProvisioningWorking.
  ///
  /// In en, this message translates to:
  /// **'Setting up your personal agent…'**
  String get signInProvisioningWorking;
}

class _SignInLocalizationsDelegate
    extends LocalizationsDelegate<SignInLocalizations> {
  const _SignInLocalizationsDelegate();

  @override
  Future<SignInLocalizations> load(Locale locale) {
    return SynchronousFuture<SignInLocalizations>(
      lookupSignInLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_SignInLocalizationsDelegate old) => false;
}

SignInLocalizations lookupSignInLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SignInLocalizationsEn();
  }

  throw FlutterError(
    'SignInLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
