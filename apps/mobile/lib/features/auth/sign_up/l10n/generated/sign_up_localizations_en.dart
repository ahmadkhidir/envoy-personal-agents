// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'sign_up_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SignUpLocalizationsEn extends SignUpLocalizations {
  SignUpLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get signUpTitle => 'Sign up';

  @override
  String get signUpWelcomeTitle => 'Create your account';

  @override
  String get signUpWelcomeMessage =>
      'Set up one personal agent that acts only inside the rules you set. Confirm you\'re 18 or older and accept the terms to continue.';

  @override
  String get signUpEmailLabel => 'Email';

  @override
  String get signUpEmailHint => 'you@example.com';

  @override
  String get signUpCredentialLabel => 'Sign-in credential';

  @override
  String get signUpCredentialHelper => 'You\'ll use this to sign in later.';

  @override
  String get signUpDisplayNameLabel => 'Display name';

  @override
  String get signUpDisplayNameHelper =>
      'The name shown to owners you connect with.';

  @override
  String get signUpLocaleLabel => 'Locale';

  @override
  String get signUpLocaleHelper => 'Language and region, like en-US.';

  @override
  String get signUpEmailRequired => 'Enter your email address.';

  @override
  String get signUpEmailInvalid => 'Enter a valid email address.';

  @override
  String get signUpCredentialRequired => 'Enter your sign-in credential.';

  @override
  String get signUpCredentialWeak =>
      'Choose a stronger password and try again.';

  @override
  String get signUpCredentialRejected =>
      'That email and sign-in credential were rejected. Check them and try again.';

  @override
  String get signUpDisplayNameRequired => 'Enter a display name.';

  @override
  String get signUpDisplayNameTooLong =>
      'Display name must be 100 characters or fewer.';

  @override
  String get signUpLocaleRequired => 'Enter a locale.';

  @override
  String get signUpLocaleInvalid =>
      'That locale tag isn\'t valid. Use a tag like en-US.';

  @override
  String get signUpAgeHeading => 'Age confirmation';

  @override
  String get signUpAgeAdult => 'I am 18 or older';

  @override
  String get signUpAgeMinor => 'I am under 18';

  @override
  String get signUpAgeRequired => 'Confirm that you are 18 or older.';

  @override
  String get signUpUnderageTitle => 'Envoy is only for adults';

  @override
  String get signUpUnderageMessage =>
      'You must be 18 or older to create an account.';

  @override
  String get signUpLegalHeading => 'Terms and disclosures';

  @override
  String get signUpLegalIntro =>
      'Read and accept each document before you create your account.';

  @override
  String signUpLegalViewDocument(String document) {
    return 'View $document';
  }

  @override
  String signUpLegalVersion(String version) {
    return 'Version $version';
  }

  @override
  String signUpLegalAcceptRequired(String document) {
    return 'Accept $document to continue.';
  }

  @override
  String get signUpLegalLoading => 'Loading legal documents…';

  @override
  String get signUpLegalLoadErrorTitle => 'Couldn\'t load the legal documents';

  @override
  String get signUpLegalLoadErrorMessage =>
      'The required documents need to load before you can accept them.';

  @override
  String get signUpLegalOfflineBlockedReason =>
      'Legal documents need a connection to load.';

  @override
  String get signUpLegalAcceptOfflineReason =>
      'Legal acceptance is unavailable until you reconnect.';

  @override
  String get signUpLegalUnavailable =>
      'The legal documents need to load before you can accept them.';

  @override
  String get signUpCreateAccount => 'Create account';

  @override
  String get signUpCreatingAccount =>
      'Creating your account and personal agent…';

  @override
  String get signUpAlreadyHaveAccount => 'Already have an account?';

  @override
  String get signUpSignInAction => 'Sign in';

  @override
  String get signUpRetry => 'Retry';

  @override
  String get signUpErrorTitle => 'We couldn\'t continue your sign-up';

  @override
  String get signUpErrorDuplicateTitle => 'That email already has an account';

  @override
  String get signUpErrorDuplicateMessage =>
      'Sign in to use your existing account. No new account or personal agent was created.';

  @override
  String get signUpErrorDuplicateAction => 'Sign in instead';

  @override
  String get signUpErrorTooManyRequests =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String signUpErrorTooManyRequestsWait(int seconds) {
    return 'Too many attempts. Try again in $seconds seconds.';
  }

  @override
  String get signUpErrorNetwork =>
      'We couldn\'t connect. Check your internet connection and try again.';

  @override
  String get signUpErrorService =>
      'The service couldn\'t finish setting up your account. Try again.';

  @override
  String get signUpErrorUnexpected =>
      'Envoy received an unexpected response. Try again.';

  @override
  String get signUpErrorIdentity =>
      'Your verification couldn\'t be confirmed. Check your email and try again.';

  @override
  String get signUpErrorPermission =>
      'Your account can\'t be created right now. Try again or contact support.';

  @override
  String get signUpErrorAccountCreation =>
      'We couldn\'t create your account. Check your details and try again.';

  @override
  String get signUpErrorCredential =>
      'We couldn\'t create your sign-in. Try again.';

  @override
  String get signUpErrorGeneric =>
      'Sign-up couldn\'t be completed. Please try again.';

  @override
  String get signUpVerificationFailed =>
      'We couldn\'t send the verification email. Try again.';

  @override
  String get signUpResendFailed =>
      'We couldn\'t resend the verification email. Try again.';

  @override
  String get signUpVerificationCheckFailed =>
      'We couldn\'t confirm your email verification. Check your connection and try again.';

  @override
  String get signUpOfflineTitle => 'You\'re offline';

  @override
  String get signUpOfflineMessage =>
      'Signing up needs a connection. Your entries stay on this screen.';

  @override
  String get signUpOfflineBlockedReason =>
      'Verification, legal acceptance, and account creation are unavailable until you reconnect.';

  @override
  String get signUpVerificationTitle => 'Check your email';

  @override
  String signUpVerificationMessage(String email) {
    return 'We sent a verification link to $email. Open the link to verify your email, then check your verification.';
  }

  @override
  String get signUpVerificationCheckAction => 'I\'ve verified my email';

  @override
  String get signUpVerificationResendAction => 'Resend verification email';

  @override
  String get signUpVerificationSendAction => 'Send verification email';

  @override
  String get signUpVerificationNotYetConfirmed =>
      'We haven\'t confirmed your email yet. Open the link, then check again.';

  @override
  String get signUpVerificationVerifiedTitle => 'Email verified';

  @override
  String get signUpVerificationVerifiedMessage =>
      'Your email is verified. Create your account to finish setting up your personal agent.';

  @override
  String get signUpVerificationErrorTitle =>
      'We couldn\'t send the verification email';

  @override
  String get signUpVerificationCheckErrorTitle =>
      'We couldn\'t check your verification';

  @override
  String get signUpResendErrorTitle =>
      'We couldn\'t resend the verification email';

  @override
  String signUpResendCooldown(int seconds) {
    return 'You can resend in $seconds seconds.';
  }

  @override
  String get signUpVerificationOfflineTitle => 'You\'re offline';

  @override
  String get signUpVerificationOfflineMessage =>
      'Verification email needs a connection. Reconnect to send it.';

  @override
  String get signUpVerificationOfflineBlockedReason =>
      'Sending the verification email is unavailable until you reconnect.';

  @override
  String get signUpProvisioningTitle => 'Personal agent setup';

  @override
  String get signUpProvisioningStatusInProgress => 'In progress';

  @override
  String get signUpProvisioningStatusReady => 'Ready';

  @override
  String get signUpProvisioningCreatingMessage =>
      'Your account and personal agent are being set up.';

  @override
  String get signUpProvisioningPendingMessage =>
      'Your account is ready. Your personal agent is still being set up.';

  @override
  String get signUpProvisioningWorking => 'Setting up your personal agent…';

  @override
  String get signUpProvisioningErrorTitle =>
      'Personal agent setup needs a retry';

  @override
  String get signUpProvisioningReadyMessage => 'Your personal agent is ready.';

  @override
  String get signUpProvisioningFailed =>
      'Your account is ready, but your personal agent couldn\'t be set up yet.';
}
