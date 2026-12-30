// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'safety_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SafetyLocalizationsEn extends SafetyLocalizations {
  SafetyLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get safetyTitle => 'Safety & Help';

  @override
  String get safetyLoadingActivity => 'Loading your safety activity…';

  @override
  String get safetyActivityLoadErrorTitle =>
      'We couldn\'t load your safety activity';

  @override
  String get safetyActivityRefreshErrorTitle =>
      'We couldn\'t refresh your safety activity';

  @override
  String get safetyOfflineTitle => 'You\'re offline';

  @override
  String get safetyOfflineMessageCached =>
      'Showing your saved blocked accounts and report history. Reconnect to unblock someone.';

  @override
  String get safetyOfflineMessageNoCache =>
      'Reconnect to load your blocked accounts and report history. Crisis resources and Contact support are still available.';

  @override
  String get safetyOfflineNoCacheTitle =>
      'Safety activity isn\'t saved on this device';

  @override
  String get safetyOfflineNoCacheMessage =>
      'Reconnect to load your blocked accounts and report history. Crisis resources and Contact support are still available below.';

  @override
  String get safetyOfflineBlockedReason =>
      'Unblocking is unavailable until you reconnect.';

  @override
  String get safetyRefreshBlockedReason =>
      'Waiting for your latest safety activity before you can unblock someone.';

  @override
  String get safetyReconcileFailedBlockedReason =>
      'Your latest safety activity couldn\'t be refreshed. Try again before unblocking someone.';

  @override
  String get safetyIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get safetyIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get safetyIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get safetyIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get safetyIssuePermission =>
      'Your account can\'t change this block right now.';

  @override
  String get safetyIssueNotFound => 'That account is no longer blocked.';

  @override
  String get safetyIssueConflict => 'That account is already unblocked.';

  @override
  String safetyIssueThrottled(int seconds) {
    return 'Too many requests. Try again in $seconds seconds.';
  }

  @override
  String get safetyIssueThrottledNoWait =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get safetyIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get safetyIssueOffline => 'Reconnect to continue.';

  @override
  String get safetyIssueAwaitingRefresh =>
      'Waiting for your latest safety activity before this change can be saved.';

  @override
  String get safetyIssueReconciliationFailed =>
      'Your latest safety activity couldn\'t be refreshed. Try again before making changes.';

  @override
  String safetyIssueClipboardUnavailable(String address) {
    return 'We couldn\'t copy the support address. Write to $address from your email app instead.';
  }

  @override
  String get safetyIssueGeneric => 'We couldn\'t complete that. Try again.';

  @override
  String get safetyBlockedHeading => 'Blocked accounts';

  @override
  String get safetyBlockedDescription =>
      'Blocked owners can\'t contact your personal agent. Unblocking clears the block, and both owners must consent again before agent contact resumes.';

  @override
  String get safetyBlockedEmptyTitle => 'No safety activity yet';

  @override
  String get safetyBlockedEmptyMessage =>
      'When you block an owner or file a report, it appears here alongside ways to reach support and crisis resources.';

  @override
  String get safetyBlockedStateByYou => 'Blocked by you';

  @override
  String get safetyBlockedStateByThem => 'Blocked by them';

  @override
  String get safetyBlockedUnblockAction => 'Unblock';

  @override
  String get safetyBlockedUnblocking => 'Unblocking…';

  @override
  String safetyBlockedUnblockSemantics(String name) {
    return 'Unblock $name';
  }

  @override
  String get safetyBlockedOtherCannotUnblock =>
      'Only the owner who blocked can unblock this account.';

  @override
  String safetyUnblockErrorTitle(String name) {
    return 'We couldn\'t unblock $name';
  }

  @override
  String safetyFeedbackUnblocked(String name) {
    return '$name is unblocked. Both owners must consent again before personal agent contact can resume.';
  }

  @override
  String get safetyReportsHeading => 'Report history';

  @override
  String get safetyReportsDescription =>
      'Reports you\'ve filed and how they were handled.';

  @override
  String get safetyReportsEmptyTitle => 'No reports yet';

  @override
  String get safetyReportsEmptyMessage =>
      'Filed reports appear here with their status.';

  @override
  String get safetyReportReasonImpersonation => 'Impersonation';

  @override
  String get safetyReportReasonUnwantedContact => 'Unwanted contact';

  @override
  String get safetyReportReasonHarmfulContent => 'Harmful content';

  @override
  String get safetyReportReasonSpam => 'Spam';

  @override
  String get safetyReportReasonOther => 'Other';

  @override
  String get safetyReportReasonNotProvided => 'No reason provided';

  @override
  String get safetyReportStatusOpen => 'Open';

  @override
  String get safetyReportStatusActioned => 'Actioned';

  @override
  String get safetyReportStatusDismissed => 'Dismissed';

  @override
  String safetyReportFiledAt(String date) {
    return 'Filed $date';
  }

  @override
  String safetyReportClosedAt(String date) {
    return 'Closed $date';
  }

  @override
  String get safetySupportHeading => 'Support resources';

  @override
  String get safetySupportDescription =>
      'How Envoy keeps agent contact clear, consensual, and safe, with crisis resources and a way to reach our team.';

  @override
  String get safetyGuidanceDisclosureTitle => 'Agent disclosure';

  @override
  String get safetyGuidanceDisclosureBody =>
      'Every personal agent message, approval, and action shows that your agent (AI) is acting. Messages you send show the owner.';

  @override
  String get safetyGuidanceConsentTitle => 'Consent';

  @override
  String get safetyGuidanceConsentBody =>
      'Your personal agent contacts another owner\'s agent only after both owners consent. Either owner can withdraw consent at any time, and contact stops.';

  @override
  String get safetyGuidanceBlockingTitle => 'Blocking';

  @override
  String get safetyGuidanceBlockingBody =>
      'Blocking stops personal agent contact with that owner right away. Unblocking clears the block, but both owners must consent again before contact can resume.';

  @override
  String get safetyGuidanceReportingTitle => 'Reporting';

  @override
  String get safetyGuidanceReportingBody =>
      'Report a message, thread, connection, or logged action from where it appears. A report covers only what you reported, and its status appears in Report history.';

  @override
  String get safetyCrisisHeading => 'Crisis resources';

  @override
  String get safetyCrisisDescription =>
      'If you are in crisis or thinking about self-harm, reach out to a service below now.';

  @override
  String get safetyCrisisDefaultTitle => 'Showing default crisis resources';

  @override
  String get safetyCrisisDefaultMessage =>
      'Your account locale doesn\'t match a regional list, so United States and European Union resources are shown.';

  @override
  String get safetyCrisisRegionUnitedStates => 'United States';

  @override
  String get safetyCrisisRegionEuropeanUnion => 'European Union';

  @override
  String get safetyCrisisUsLifelineName => '988 Suicide & Crisis Lifeline';

  @override
  String get safetyCrisisUsLifelineContact =>
      'Call or text 988, 24 hours a day';

  @override
  String get safetyCrisisUsTextLineName => 'Crisis Text Line';

  @override
  String get safetyCrisisUsTextLineContact => 'Text HOME to 741741';

  @override
  String get safetyCrisisEuEmergencyName => 'Emergency services';

  @override
  String get safetyCrisisEuEmergencyContact => 'Call 112 for immediate danger';

  @override
  String get safetyCrisisEuSupportName => 'Emotional support helpline';

  @override
  String get safetyCrisisEuSupportContact => 'Call 116 123 where available';

  @override
  String get safetyContactSupportHeading => 'Contact support';

  @override
  String safetyContactSupportHelper(String address) {
    return 'Email $address about safety, blocking, a report, or anything else on your mind.';
  }

  @override
  String get safetyContactSupportAction => 'Contact support';

  @override
  String get safetyContactSupportOpening => 'Opening mail…';

  @override
  String get safetyContactSupportCopiedTitle => 'Support address copied';

  @override
  String safetyContactSupportCopiedMessage(String address) {
    return '$address is on your clipboard. Open your email app and paste it into a new message.';
  }

  @override
  String get safetyContactSupportErrorTitle => 'We couldn\'t contact support';

  @override
  String safetyContactSupportCopyFailure(String address) {
    return 'Write to $address from your email app instead.';
  }
}
