import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'sign_up_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of SignUpLocalizations
/// returned by `SignUpLocalizations.of(context)`.
///
/// Applications need to include `SignUpLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/sign_up_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: SignUpLocalizations.localizationsDelegates,
///   supportedLocales: SignUpLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the SignUpLocalizations.supportedLocales
/// property.
abstract class SignUpLocalizations {
  SignUpLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static SignUpLocalizations of(BuildContext context) {
    return Localizations.of<SignUpLocalizations>(context, SignUpLocalizations)!;
  }

  static const LocalizationsDelegate<SignUpLocalizations> delegate =
      _SignUpLocalizationsDelegate();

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

  /// No description provided for @signUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signUpTitle;

  /// No description provided for @signUpWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get signUpWelcomeTitle;

  /// No description provided for @signUpWelcomeMessage.
  ///
  /// In en, this message translates to:
  /// **'Set up one personal agent that acts only inside the rules you set. Confirm you\'re 18 or older and accept the terms to continue.'**
  String get signUpWelcomeMessage;

  /// No description provided for @signUpEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get signUpEmailLabel;

  /// No description provided for @signUpEmailHint.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get signUpEmailHint;

  /// No description provided for @signUpCredentialLabel.
  ///
  /// In en, this message translates to:
  /// **'Sign-in credential'**
  String get signUpCredentialLabel;

  /// No description provided for @signUpCredentialHelper.
  ///
  /// In en, this message translates to:
  /// **'You\'ll use this to sign in later.'**
  String get signUpCredentialHelper;

  /// No description provided for @signUpDisplayNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get signUpDisplayNameLabel;

  /// No description provided for @signUpDisplayNameHelper.
  ///
  /// In en, this message translates to:
  /// **'The name shown to owners you connect with.'**
  String get signUpDisplayNameHelper;

  /// No description provided for @signUpLocaleLabel.
  ///
  /// In en, this message translates to:
  /// **'Locale'**
  String get signUpLocaleLabel;

  /// No description provided for @signUpLocaleHelper.
  ///
  /// In en, this message translates to:
  /// **'Language and region, like en-US.'**
  String get signUpLocaleHelper;

  /// No description provided for @signUpEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address.'**
  String get signUpEmailRequired;

  /// No description provided for @signUpEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get signUpEmailInvalid;

  /// No description provided for @signUpCredentialRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your sign-in credential.'**
  String get signUpCredentialRequired;

  /// No description provided for @signUpCredentialWeak.
  ///
  /// In en, this message translates to:
  /// **'Choose a stronger password and try again.'**
  String get signUpCredentialWeak;

  /// No description provided for @signUpCredentialRejected.
  ///
  /// In en, this message translates to:
  /// **'That email and sign-in credential were rejected. Check them and try again.'**
  String get signUpCredentialRejected;

  /// No description provided for @signUpDisplayNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a display name.'**
  String get signUpDisplayNameRequired;

  /// No description provided for @signUpDisplayNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Display name must be 100 characters or fewer.'**
  String get signUpDisplayNameTooLong;

  /// No description provided for @signUpLocaleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a locale.'**
  String get signUpLocaleRequired;

  /// No description provided for @signUpLocaleInvalid.
  ///
  /// In en, this message translates to:
  /// **'That locale tag isn\'t valid. Use a tag like en-US.'**
  String get signUpLocaleInvalid;

  /// No description provided for @signUpAgeHeading.
  ///
  /// In en, this message translates to:
  /// **'Age confirmation'**
  String get signUpAgeHeading;

  /// No description provided for @signUpAgeAdult.
  ///
  /// In en, this message translates to:
  /// **'I am 18 or older'**
  String get signUpAgeAdult;

  /// No description provided for @signUpAgeMinor.
  ///
  /// In en, this message translates to:
  /// **'I am under 18'**
  String get signUpAgeMinor;

  /// No description provided for @signUpAgeRequired.
  ///
  /// In en, this message translates to:
  /// **'Confirm that you are 18 or older.'**
  String get signUpAgeRequired;

  /// No description provided for @signUpUnderageTitle.
  ///
  /// In en, this message translates to:
  /// **'Envoy is only for adults'**
  String get signUpUnderageTitle;

  /// No description provided for @signUpUnderageMessage.
  ///
  /// In en, this message translates to:
  /// **'You must be 18 or older to create an account.'**
  String get signUpUnderageMessage;

  /// No description provided for @signUpLegalHeading.
  ///
  /// In en, this message translates to:
  /// **'Terms and disclosures'**
  String get signUpLegalHeading;

  /// No description provided for @signUpLegalIntro.
  ///
  /// In en, this message translates to:
  /// **'Read and accept each document before you create your account.'**
  String get signUpLegalIntro;

  /// Read action naming the legal document it opens.
  ///
  /// In en, this message translates to:
  /// **'View {document}'**
  String signUpLegalViewDocument(String document);

  /// Current legal document version shown beside the acceptance row.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String signUpLegalVersion(String version);

  /// Inline validation naming the missing legal acceptance.
  ///
  /// In en, this message translates to:
  /// **'Accept {document} to continue.'**
  String signUpLegalAcceptRequired(String document);

  /// No description provided for @signUpLegalLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading legal documents…'**
  String get signUpLegalLoading;

  /// No description provided for @signUpLegalLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the legal documents'**
  String get signUpLegalLoadErrorTitle;

  /// No description provided for @signUpLegalLoadErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'The required documents need to load before you can accept them.'**
  String get signUpLegalLoadErrorMessage;

  /// No description provided for @signUpLegalOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Legal documents need a connection to load.'**
  String get signUpLegalOfflineBlockedReason;

  /// No description provided for @signUpLegalAcceptOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'Legal acceptance is unavailable until you reconnect.'**
  String get signUpLegalAcceptOfflineReason;

  /// No description provided for @signUpLegalUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The legal documents need to load before you can accept them.'**
  String get signUpLegalUnavailable;

  /// No description provided for @signUpCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpCreateAccount;

  /// No description provided for @signUpCreatingAccount.
  ///
  /// In en, this message translates to:
  /// **'Creating your account and personal agent…'**
  String get signUpCreatingAccount;

  /// No description provided for @signUpAlreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get signUpAlreadyHaveAccount;

  /// No description provided for @signUpSignInAction.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signUpSignInAction;

  /// No description provided for @signUpRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get signUpRetry;

  /// No description provided for @signUpErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t continue your sign-up'**
  String get signUpErrorTitle;

  /// No description provided for @signUpErrorDuplicateTitle.
  ///
  /// In en, this message translates to:
  /// **'That email already has an account'**
  String get signUpErrorDuplicateTitle;

  /// No description provided for @signUpErrorDuplicateMessage.
  ///
  /// In en, this message translates to:
  /// **'Sign in to use your existing account. No new account or personal agent was created.'**
  String get signUpErrorDuplicateMessage;

  /// No description provided for @signUpErrorDuplicateAction.
  ///
  /// In en, this message translates to:
  /// **'Sign in instead'**
  String get signUpErrorDuplicateAction;

  /// No description provided for @signUpErrorTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get signUpErrorTooManyRequests;

  /// Throttled sign-up message with the server-provided wait time.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in {seconds} seconds.'**
  String signUpErrorTooManyRequestsWait(int seconds);

  /// No description provided for @signUpErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t connect. Check your internet connection and try again.'**
  String get signUpErrorNetwork;

  /// No description provided for @signUpErrorService.
  ///
  /// In en, this message translates to:
  /// **'The service couldn\'t finish setting up your account. Try again.'**
  String get signUpErrorService;

  /// No description provided for @signUpErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy received an unexpected response. Try again.'**
  String get signUpErrorUnexpected;

  /// No description provided for @signUpErrorIdentity.
  ///
  /// In en, this message translates to:
  /// **'Your verification couldn\'t be confirmed. Check your email and try again.'**
  String get signUpErrorIdentity;

  /// No description provided for @signUpErrorPermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t be created right now. Try again or contact support.'**
  String get signUpErrorPermission;

  /// No description provided for @signUpErrorAccountCreation.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t create your account. Check your details and try again.'**
  String get signUpErrorAccountCreation;

  /// No description provided for @signUpErrorCredential.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t create your sign-in. Try again.'**
  String get signUpErrorCredential;

  /// No description provided for @signUpErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Sign-up couldn\'t be completed. Please try again.'**
  String get signUpErrorGeneric;

  /// No description provided for @signUpVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the verification email. Try again.'**
  String get signUpVerificationFailed;

  /// No description provided for @signUpResendFailed.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t resend the verification email. Try again.'**
  String get signUpResendFailed;

  /// No description provided for @signUpVerificationCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t confirm your email verification. Check your connection and try again.'**
  String get signUpVerificationCheckFailed;

  /// No description provided for @signUpOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get signUpOfflineTitle;

  /// No description provided for @signUpOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Signing up needs a connection. Your entries stay on this screen.'**
  String get signUpOfflineMessage;

  /// No description provided for @signUpOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Verification, legal acceptance, and account creation are unavailable until you reconnect.'**
  String get signUpOfflineBlockedReason;

  /// No description provided for @signUpVerificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get signUpVerificationTitle;

  /// Verification sent notice naming the email address that received the link.
  ///
  /// In en, this message translates to:
  /// **'We sent a verification link to {email}. Open the link to verify your email, then check your verification.'**
  String signUpVerificationMessage(String email);

  /// No description provided for @signUpVerificationCheckAction.
  ///
  /// In en, this message translates to:
  /// **'I\'ve verified my email'**
  String get signUpVerificationCheckAction;

  /// No description provided for @signUpVerificationResendAction.
  ///
  /// In en, this message translates to:
  /// **'Resend verification email'**
  String get signUpVerificationResendAction;

  /// No description provided for @signUpVerificationSendAction.
  ///
  /// In en, this message translates to:
  /// **'Send verification email'**
  String get signUpVerificationSendAction;

  /// No description provided for @signUpVerificationNotYetConfirmed.
  ///
  /// In en, this message translates to:
  /// **'We haven\'t confirmed your email yet. Open the link, then check again.'**
  String get signUpVerificationNotYetConfirmed;

  /// No description provided for @signUpVerificationVerifiedTitle.
  ///
  /// In en, this message translates to:
  /// **'Email verified'**
  String get signUpVerificationVerifiedTitle;

  /// No description provided for @signUpVerificationVerifiedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your email is verified. Create your account to finish setting up your personal agent.'**
  String get signUpVerificationVerifiedMessage;

  /// No description provided for @signUpVerificationErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the verification email'**
  String get signUpVerificationErrorTitle;

  /// No description provided for @signUpVerificationCheckErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t check your verification'**
  String get signUpVerificationCheckErrorTitle;

  /// No description provided for @signUpResendErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t resend the verification email'**
  String get signUpResendErrorTitle;

  /// Remaining resend cooldown duration in seconds.
  ///
  /// In en, this message translates to:
  /// **'You can resend in {seconds} seconds.'**
  String signUpResendCooldown(int seconds);

  /// No description provided for @signUpVerificationOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get signUpVerificationOfflineTitle;

  /// No description provided for @signUpVerificationOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Verification email needs a connection. Reconnect to send it.'**
  String get signUpVerificationOfflineMessage;

  /// No description provided for @signUpVerificationOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Sending the verification email is unavailable until you reconnect.'**
  String get signUpVerificationOfflineBlockedReason;

  /// No description provided for @signUpProvisioningTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal agent setup'**
  String get signUpProvisioningTitle;

  /// No description provided for @signUpProvisioningStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get signUpProvisioningStatusInProgress;

  /// No description provided for @signUpProvisioningStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get signUpProvisioningStatusReady;

  /// No description provided for @signUpProvisioningCreatingMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account and personal agent are being set up.'**
  String get signUpProvisioningCreatingMessage;

  /// No description provided for @signUpProvisioningPendingMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready. Your personal agent is still being set up.'**
  String get signUpProvisioningPendingMessage;

  /// No description provided for @signUpProvisioningWorking.
  ///
  /// In en, this message translates to:
  /// **'Setting up your personal agent…'**
  String get signUpProvisioningWorking;

  /// No description provided for @signUpProvisioningErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal agent setup needs a retry'**
  String get signUpProvisioningErrorTitle;

  /// No description provided for @signUpProvisioningReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent is ready.'**
  String get signUpProvisioningReadyMessage;

  /// No description provided for @signUpProvisioningFailed.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready, but your personal agent couldn\'t be set up yet.'**
  String get signUpProvisioningFailed;
}

class _SignUpLocalizationsDelegate
    extends LocalizationsDelegate<SignUpLocalizations> {
  const _SignUpLocalizationsDelegate();

  @override
  Future<SignUpLocalizations> load(Locale locale) {
    return SynchronousFuture<SignUpLocalizations>(
      lookupSignUpLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_SignUpLocalizationsDelegate old) => false;
}

SignUpLocalizations lookupSignUpLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SignUpLocalizationsEn();
  }

  throw FlutterError(
    'SignUpLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
