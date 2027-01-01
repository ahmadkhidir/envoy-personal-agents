// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class EnvoyLocalizationsEn extends EnvoyLocalizations {
  EnvoyLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Envoy';

  @override
  String get navOpenMenu => 'Open navigation menu';

  @override
  String get navCloseMenu => 'Close navigation menu';

  @override
  String get navDestinationsLabel => 'Main destinations';

  @override
  String get navOwnerSessions => 'Owner Sessions';

  @override
  String get navFriendConnections => 'Friend Connections';

  @override
  String get navApprovals => 'Approvals';

  @override
  String get navActionLog => 'Action Log';

  @override
  String get navNotifications => 'Notifications';

  @override
  String get navSettings => 'Settings';

  @override
  String navApprovalsBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending approvals',
      one: '1 pending approval',
    );
    return '$_temp0';
  }

  @override
  String navNotificationsBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread notifications',
      one: '1 unread notification',
    );
    return '$_temp0';
  }

  @override
  String get navBadgeOverflow => '99+';

  @override
  String get agentPausedTitle => 'Your personal agent is paused';

  @override
  String get agentPausedMessage =>
      'Your personal agent will not start new work until you resume it in Settings.';

  @override
  String get agentSuspendedTitle => 'Your personal agent is suspended';

  @override
  String get agentSuspendedMessage =>
      'Your personal agent cannot start new work until the suspension is lifted. Open Settings for details.';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get legalReacceptanceTitleSingle => 'Updated legal document';

  @override
  String legalReacceptanceMessageSingle(String document) {
    return 'The updated $document needs your acceptance. Review it in Settings to continue.';
  }

  @override
  String get legalReacceptanceTitleMultiple => 'Updated legal documents';

  @override
  String legalReacceptanceMessageMultiple(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count updated legal documents need your acceptance. Review them in Settings to continue.',
      one: '1 updated legal document needs your acceptance. Review it in Settings to continue.',
    );
    return '$_temp0';
  }

  @override
  String get legalReacceptanceOpen => 'Review in Settings';

  @override
  String get legalDocumentTypeTerms => 'Terms of Service';

  @override
  String get legalDocumentTypePrivacy => 'Privacy Policy';

  @override
  String get legalDocumentTypeAiDisclosure => 'AI Disclosure';

  @override
  String get legalDocumentFallbackTitle => 'Legal document';

  @override
  String get legalDocumentLoading => 'Loading legal document…';

  @override
  String get legalDocumentAcceptancePaused =>
      'Acceptance waits until the document loads.';

  @override
  String legalDocumentVersion(String version) {
    return 'Version $version';
  }

  @override
  String legalDocumentEffective(String date) {
    return 'Effective $date';
  }

  @override
  String get legalDocumentErrorTitle => 'Couldn\'t load this legal document';

  @override
  String get legalDocumentErrorMessage =>
      'The document could not be loaded. Try again.';

  @override
  String get legalDocumentOfflineTitle => 'You\'re offline';

  @override
  String get legalDocumentOfflineMessage =>
      'The full document needs a connection to load. Retry once you are back online.';

  @override
  String get legalDocumentCachedTitleNote =>
      'Showing the saved title. The full text needs a connection.';

  @override
  String get legalDocumentClose => 'Close';

  @override
  String get localeOptionEnglishUnitedStates => 'English (United States)';

  @override
  String get localeOptionEnglishUnitedKingdom => 'English (United Kingdom)';

  @override
  String get localeOptionEnglishIreland => 'English (Ireland)';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonDismiss => 'Dismiss';

  @override
  String get commonLoading => 'Loading';

  @override
  String get commonWorking => 'Working';

  @override
  String get commonReconnectToContinue =>
      'Connect to the internet to continue.';

  @override
  String get commonBack => 'Go back';

  @override
  String get commonOfflineTitle => 'You\'re offline';

  @override
  String get commonOfflineMessage =>
      'You\'re viewing saved content. Reconnect to refresh it and make changes.';

  @override
  String get commonOfflineBlockedReason =>
      'Changes are unavailable until you reconnect.';

  @override
  String buttonBusySemantics(String label) {
    return '$label, in progress';
  }

  @override
  String get destructiveConfirmationError =>
      'The action could not be completed. Try again.';

  @override
  String get passwordShow => 'Show password';

  @override
  String get passwordHide => 'Hide password';

  @override
  String get illustrationFirstPersonalAgentRoute =>
      'A personal agent acting only inside owner-set rules, pointing toward the continue action.';

  @override
  String get illustrationFirstOwnerSignUpRoute =>
      'An owner verifying email and accepting the terms beside a personal agent, pointing toward creating an account.';

  @override
  String get illustrationPersonalAgentOnboardingRoute =>
      'Two personal agents agreeing on a shared route, pointing toward starting setup.';

  @override
  String get illustrationNoNotificationsRoute =>
      'Open routes between personal agents waiting for the first notification.';

  @override
  String get illustrationNoPrivacyRequestsRoute =>
      'A personal agent\'s request routes for export, correction, and erasure, pointing toward requesting a data export.';

  @override
  String get illustrationRecoverAccessRoute =>
      'A recovered route reconnecting a personal agent to its friends, pointing toward sending a recovery email.';

  @override
  String get illustrationNoFriendConnectionsRoute =>
      'Two personal agents waiting for mutual consent, pointing toward inviting a friend.';

  @override
  String get illustrationNoSafetyActivityRoute =>
      'A calm route between personal agents leading to support, pointing toward contacting support.';

  @override
  String get illustrationNoOwnerSessionsRoute =>
      'An open route from a personal agent waiting for a first session, pointing toward starting a new session.';

  @override
  String get illustrationNoConfirmedMemoryRoute =>
      'A personal agent\'s open route waiting for a first confirmed detail, pointing toward starting an owner session.';

  @override
  String get illustrationNoApprovalRequestsRoute =>
      'An open route through a gate to an empty approval ledger, pointing toward the action log.';

  @override
  String get illustrationNoOwnerProfileRoute =>
      'A personal agent\'s route reaching an empty availability field, pointing toward filling in the owner profile.';

  @override
  String agentActivityStatus(String agentName, String workState) {
    return '$agentName is $workState';
  }

  @override
  String get agentIdentityOwn => 'Your personal agent (AI)';

  @override
  String agentIdentityOther(String ownerName) {
    return '$ownerName\'s personal agent (AI)';
  }

  @override
  String agentIdentityOwnSemantics(String agentId) {
    return 'Acting personal agent (AI), reference $agentId';
  }

  @override
  String agentIdentityOtherSemantics(String ownerName, String agentId) {
    return 'Acting personal agent (AI) for $ownerName, reference $agentId';
  }

  @override
  String get messageDisclosureYou => 'You';

  @override
  String messageDisclosureOwner(String ownerName) {
    return '$ownerName (owner)';
  }

  @override
  String get messageDisclosureYouSemantics =>
      'Message from you, the account owner';

  @override
  String messageDisclosureOwnerSemantics(String ownerName) {
    return 'Message from $ownerName, the account owner';
  }
}
