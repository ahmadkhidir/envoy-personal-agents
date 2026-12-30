// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'recover_access_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class RecoverAccessLocalizationsEn extends RecoverAccessLocalizations {
  RecoverAccessLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get recoverAccessTitle => 'Recover access';

  @override
  String get recoverAccessHeading => 'Reset your password';

  @override
  String get recoverAccessIntro =>
      'Enter the email address you use for Envoy. If an account exists for it, we\'ll send a password reset link.';

  @override
  String get recoverAccessEmailLabel => 'Email';

  @override
  String get recoverAccessEmailHint => 'you@example.com';

  @override
  String get recoverAccessEmailRequired => 'Enter your email address.';

  @override
  String get recoverAccessEmailInvalid => 'Enter a valid email address.';

  @override
  String get recoverAccessSendAction => 'Send recovery email';

  @override
  String get recoverAccessSending => 'Sending recovery email…';

  @override
  String get recoverAccessRetry => 'Retry';

  @override
  String get recoverAccessSentTitle => 'Check your email';

  @override
  String recoverAccessSentMessage(String email) {
    return 'If an account exists for $email, a password reset message is on its way. Open it to choose a new password.';
  }

  @override
  String get recoverAccessSentGuidance =>
      'After you set a new password, complete recovery to sign out your other sessions, then return to Sign In.';

  @override
  String get recoverAccessResendAction => 'Resend recovery email';

  @override
  String get recoverAccessResending => 'Resending recovery email…';

  @override
  String recoverAccessResendCooldown(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'You can resend in $seconds seconds.',
      one: 'You can resend in 1 second.',
    );
    return '$_temp0';
  }

  @override
  String get recoverAccessCompleteAction => 'Complete recovery';

  @override
  String get recoverAccessCompleting => 'Completing recovery…';

  @override
  String get recoverAccessCompletedFeedback =>
      'Recovery complete. Your other sessions were signed out. Sign in with your new password.';

  @override
  String get recoverAccessThrottledTitle => 'Too many requests';

  @override
  String recoverAccessThrottledMessage(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Try again in $seconds seconds.',
      one: 'Try again in 1 second.',
    );
    return '$_temp0';
  }

  @override
  String get recoverAccessSendErrorTitle =>
      'We couldn\'t send the recovery email';

  @override
  String get recoverAccessResendErrorTitle =>
      'We couldn\'t resend the recovery email';

  @override
  String get recoverAccessCompletionErrorTitle =>
      'We couldn\'t complete recovery';

  @override
  String get recoverAccessErrorNetwork =>
      'Check your internet connection and try again.';

  @override
  String get recoverAccessErrorService =>
      'The service couldn\'t complete that request. Try again.';

  @override
  String get recoverAccessErrorUnexpected =>
      'Envoy received an unexpected response. Try again.';

  @override
  String get recoverAccessErrorGeneric =>
      'Recovery couldn\'t be completed. Please try again.';

  @override
  String get recoverAccessResendErrorNetwork =>
      'Check your internet connection, then resend. The earlier reset link is no longer valid.';

  @override
  String get recoverAccessResendErrorService =>
      'The service couldn\'t resend the email. Try again. The earlier reset link is no longer valid.';

  @override
  String get recoverAccessResendErrorUnexpected =>
      'Envoy received an unexpected response. Resend the email again. The earlier reset link is no longer valid.';

  @override
  String get recoverAccessResendErrorGeneric =>
      'We couldn\'t resend the email. Try again. The earlier reset link is no longer valid.';

  @override
  String get recoverAccessCompletionErrorIdentity =>
      'We couldn\'t confirm that your password reset is finished. Reset your password from the email, then try again.';

  @override
  String get recoverAccessCompletionErrorService =>
      'The service couldn\'t revoke your other sessions. Try again.';

  @override
  String get recoverAccessCompletionErrorUnexpected =>
      'Envoy received an unexpected response. Try again.';

  @override
  String get recoverAccessCompletionErrorGeneric =>
      'Recovery couldn\'t be completed. Please try again.';

  @override
  String get recoverAccessOfflineTitle => 'You\'re offline';

  @override
  String get recoverAccessOfflineMessage =>
      'Recovery needs a connection. Your email stays on this screen.';

  @override
  String get recoverAccessOfflineBlockedReason =>
      'Sending recovery emails and completing recovery are unavailable until you reconnect.';

  @override
  String get recoverAccessSignInNote => 'Remembered your password?';

  @override
  String get recoverAccessBackToSignIn => 'Back to Sign In';
}
