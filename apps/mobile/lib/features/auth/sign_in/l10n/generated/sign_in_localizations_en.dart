// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'sign_in_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SignInLocalizationsEn extends SignInLocalizations {
  SignInLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInWelcomeTitle => 'Welcome back';

  @override
  String get signInWelcomeMessage =>
      'Sign in to continue with your personal agent.';

  @override
  String get signInEmailLabel => 'Email';

  @override
  String get signInEmailHint => 'you@example.com';

  @override
  String get signInCredentialLabel => 'Sign-in credential';

  @override
  String get signInContinue => 'Continue';

  @override
  String get signInSubmitting => 'Signing you in…';

  @override
  String get signInCreateAccount => 'Create account';

  @override
  String get signInRecoverAccess => 'Recover Access';

  @override
  String get signInEmailRequired => 'Enter your email address.';

  @override
  String get signInEmailInvalid => 'Enter a valid email address.';

  @override
  String get signInCredentialRequired => 'Enter your sign-in credential.';

  @override
  String get signInErrorTitle => 'Sign-in couldn\'t finish';

  @override
  String get signInErrorInvalidCredentials =>
      'That email and sign-in credential don\'t match. Check them and try again.';

  @override
  String get signInErrorEmailNotFound =>
      'No Envoy account uses that email. Create one to get started.';

  @override
  String get signInErrorTooManyRequests =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String signInErrorTooManyRequestsWait(int seconds) {
    return 'Too many attempts. Try again in $seconds seconds.';
  }

  @override
  String get signInErrorNetwork =>
      'We couldn\'t connect. Check your internet connection and try again.';

  @override
  String get signInErrorService =>
      'The service couldn\'t finish signing you in. Try again.';

  @override
  String get signInErrorUnexpected =>
      'Envoy received an unexpected response. Try again.';

  @override
  String get signInErrorIdentity =>
      'Your sign-in session ended. Enter your details and try again.';

  @override
  String get signInErrorGeneric =>
      'Sign-in could not be completed. Please try again.';

  @override
  String get signInRetry => 'Retry';

  @override
  String get signInOfflineTitle => 'You\'re offline';

  @override
  String get signInOfflineMessage =>
      'Signing in needs a connection. Reconnect to continue.';

  @override
  String get signInOfflineBlockedReason =>
      'Signing in and recovery actions are unavailable until you reconnect.';

  @override
  String get signInReauthTitle => 'Sign in to continue';

  @override
  String signInReauthMessage(String destination) {
    return 'Sign in to open $destination.';
  }

  @override
  String get signInDestinationSignIn => 'Sign In';

  @override
  String get signInDestinationOwnerSessions => 'Owner Sessions';

  @override
  String get signInDestinationOwnerSession => 'Owner Session';

  @override
  String get signInDestinationFriendConnections => 'Friend Connections';

  @override
  String get signInDestinationFriendThread => 'Friend Thread';

  @override
  String get signInDestinationAgentControls => 'Agent Controls';

  @override
  String get signInDestinationMemory => 'Memory';

  @override
  String get signInDestinationApprovals => 'Approvals';

  @override
  String get signInDestinationActionLog => 'Action Log';

  @override
  String get signInDestinationSignUp => 'Sign Up';

  @override
  String get signInDestinationOnboarding => 'Onboarding';

  @override
  String get signInDestinationNotifications => 'Notifications';

  @override
  String get signInDestinationSettings => 'Settings';

  @override
  String get signInDestinationOwnerProfile => 'Owner Profile';

  @override
  String get signInDestinationPaymentMethods => 'Payment Methods';

  @override
  String get signInDestinationSafetyHelp => 'Safety & Help';

  @override
  String get signInDestinationRecoverAccess => 'Recover Access';

  @override
  String get signInMfaTitle => 'Check your email';

  @override
  String signInMfaMessage(String email) {
    return 'We sent a 6-digit code to $email. Enter it to finish signing in.';
  }

  @override
  String get signInMfaCodeLabel => 'Verification code';

  @override
  String get signInMfaCodeHelper => 'Enter the 6-digit code from your email.';

  @override
  String get signInMfaVerify => 'Verify code';

  @override
  String get signInMfaChecking => 'Checking your code…';

  @override
  String get signInMfaCodeIncomplete => 'Enter all 6 digits.';

  @override
  String get signInMfaErrorTitle => 'That code didn\'t work';

  @override
  String get signInMfaErrorInvalidCode =>
      'That code didn\'t work. Check it and try again.';

  @override
  String signInLegalTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updated legal documents',
      one: 'Updated legal document',
    );
    return '$_temp0';
  }

  @override
  String signInLegalMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count updated documents need your acceptance before you can finish signing in.',
      one: 'An updated document needs your acceptance before you can finish signing in.',
    );
    return '$_temp0';
  }

  @override
  String signInLegalDocumentVersion(String version) {
    return 'Version $version';
  }

  @override
  String get signInLegalView => 'View document';

  @override
  String get signInLegalAccept => 'Accept';

  @override
  String get signInLegalSaving => 'Saving your acceptance…';

  @override
  String get signInLegalErrorTitle => 'Your acceptance wasn\'t saved';

  @override
  String get signInLegalErrorFailed =>
      'Sign-in stays paused until the updated document is accepted. Try again.';

  @override
  String get signInLegalErrorConflict =>
      'A newer version of this document is available. Review it and accept again.';

  @override
  String get signInReactivationTitle => 'Your account is deactivated';

  @override
  String get signInReactivationMessage =>
      'Reactivate your account to restore your personal agent and open Owner Sessions.';

  @override
  String get signInReactivationAction => 'Reactivate account';

  @override
  String get signInReactivationSubmitting => 'Reactivating your account…';

  @override
  String get signInReactivationErrorTitle =>
      'Your account couldn\'t be reactivated';

  @override
  String get signInReactivationErrorFailed =>
      'Your account stays deactivated. Try again to restore it.';

  @override
  String get signInProvisioningTitle => 'Personal agent setup';

  @override
  String get signInProvisioningStatusPending => 'In progress';

  @override
  String get signInProvisioningStatusReady => 'Ready';

  @override
  String get signInProvisioningPendingMessage =>
      'Your account is signed in. Your personal agent is still being set up.';

  @override
  String get signInProvisioningErrorTitle =>
      'Personal agent setup needs a retry';

  @override
  String get signInProvisioningErrorMessage =>
      'Your account is signed in, but your personal agent could not be set up yet.';

  @override
  String get signInProvisioningReadyMessage =>
      'You\'re signed in. Your personal agent is ready.';

  @override
  String get signInProvisioningWorking => 'Setting up your personal agent…';
}
