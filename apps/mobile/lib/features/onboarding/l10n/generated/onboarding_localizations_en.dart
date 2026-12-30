// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'onboarding_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class OnboardingLocalizationsEn extends OnboardingLocalizations {
  OnboardingLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get onboardingTitle => 'Onboarding';

  @override
  String get onboardingIntroHeading => 'Your personal agent is ready';

  @override
  String get onboardingAgentDisclosureTitle => 'Identified in every message';

  @override
  String get onboardingAgentDisclosureBody =>
      'Every message and action from your personal agent names the agent and shows it is AI.';

  @override
  String get onboardingConsentTitle => 'Contact needs mutual consent';

  @override
  String get onboardingConsentBody =>
      'Your personal agent can contact a friend\'s agent only after both owners agree to the connection.';

  @override
  String get onboardingChecklistHeading => 'Set up your personal agent';

  @override
  String onboardingChecklistProgress(int completed, int total) {
    return '$completed of $total steps complete';
  }

  @override
  String onboardingChecklistProgressSemantics(int completed, int total) {
    return 'Setup checklist, $completed of $total steps complete';
  }

  @override
  String get onboardingStepOwnerProfile => 'Owner Profile';

  @override
  String get onboardingStepAgentControls => 'Agent Controls';

  @override
  String get onboardingStepMemory => 'Memory';

  @override
  String get onboardingStepFriendConnections => 'Friend Connections';

  @override
  String get onboardingStepPaymentMethods => 'Payment Methods';

  @override
  String get onboardingStepComplete => 'Complete';

  @override
  String get onboardingStepNeedsSetup => 'Needs setup';

  @override
  String get onboardingStepUnavailable =>
      'This step\'s status couldn\'t be loaded.';

  @override
  String onboardingStepErrorNamed(String step) {
    return 'We couldn\'t load the $step step';
  }

  @override
  String get onboardingStepErrorBody =>
      'Try again to refresh this step. Other steps still work.';

  @override
  String get onboardingStepRetry => 'Retry';

  @override
  String get onboardingStartSetup => 'Start setup';

  @override
  String get onboardingEmptyMessage =>
      'Start with Agent Controls to choose what your agent can do, or pick any step once you begin.';

  @override
  String get onboardingContinueAction => 'Continue to Owner Sessions';

  @override
  String get onboardingFinishLaterNote =>
      'You can finish the rest later from Settings.';

  @override
  String get onboardingCompleting => 'Recording your onboarding…';

  @override
  String get onboardingLoadingChecklist => 'Loading your setup checklist…';

  @override
  String get onboardingLoadErrorTitle =>
      'We couldn\'t load your setup checklist';

  @override
  String get onboardingLoadErrorNetwork =>
      'Check your connection and try again. You can still continue to Owner Sessions.';

  @override
  String get onboardingLoadErrorService =>
      'The service couldn\'t load your checklist. Try again, or continue to Owner Sessions.';

  @override
  String get onboardingLoadErrorUnexpected =>
      'Envoy received an unexpected response. Try again, or continue to Owner Sessions.';

  @override
  String get onboardingLoadErrorUnauthorized =>
      'Your session ended. Sign in again to load your checklist.';

  @override
  String get onboardingLoadErrorPermission =>
      'Your account can\'t view the setup checklist right now. You can still continue to Owner Sessions.';

  @override
  String get onboardingLoadErrorThrottled =>
      'Too many attempts. Wait a moment and retry, or continue to Owner Sessions.';

  @override
  String get onboardingLoadErrorGeneric =>
      'The checklist couldn\'t load. Try again, or continue to Owner Sessions.';

  @override
  String get onboardingRetry => 'Retry';

  @override
  String get onboardingCompleteTitle => 'Setup complete';

  @override
  String get onboardingCompleteMessage =>
      'All five steps are done. Continue to Owner Sessions to begin.';

  @override
  String get onboardingCompleteErrorTitle =>
      'We couldn\'t record onboarding completion';

  @override
  String get onboardingCompleteErrorNetwork =>
      'Check your connection and try again. Onboarding wasn\'t marked complete yet.';

  @override
  String get onboardingCompleteErrorService =>
      'The service couldn\'t record onboarding completion. Try again. Onboarding wasn\'t marked complete yet.';

  @override
  String get onboardingCompleteErrorUnexpected =>
      'Envoy received an unexpected response. Try again. Onboarding wasn\'t marked complete yet.';

  @override
  String get onboardingCompleteErrorUnauthorized =>
      'Your session ended. Sign in again to continue. Onboarding wasn\'t marked complete yet.';

  @override
  String get onboardingCompleteErrorPermission =>
      'Your account can\'t record onboarding right now. Try again or contact support.';

  @override
  String get onboardingCompleteErrorThrottled =>
      'Too many attempts. Wait a moment and try again. Onboarding wasn\'t marked complete yet.';

  @override
  String get onboardingCompleteErrorGeneric =>
      'Onboarding completion couldn\'t be recorded. Try again.';

  @override
  String get onboardingOfflineTitle => 'You\'re offline';

  @override
  String get onboardingOfflineMessage =>
      'Your personal agent explanation stays readable. Changes need a connection.';

  @override
  String get onboardingOfflineBlockedReason =>
      'Setup steps and Continue to Owner Sessions are unavailable until you reconnect.';

  @override
  String get onboardingCachedChecklistNote =>
      'Showing the checklist saved on this device.';

  @override
  String get onboardingChecklistOfflineUnavailable =>
      'Your setup checklist needs a connection to load.';
}
