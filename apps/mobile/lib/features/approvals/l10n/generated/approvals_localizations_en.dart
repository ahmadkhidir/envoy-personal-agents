// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'approvals_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class ApprovalsLocalizationsEn extends ApprovalsLocalizations {
  ApprovalsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get approvalsTitle => 'Approvals';

  @override
  String get approvalsLoading => 'Loading approval requests…';

  @override
  String get approvalsLoadErrorTitle =>
      'We couldn\'t load your approval requests';

  @override
  String get approvalsRefreshErrorTitle =>
      'We couldn\'t refresh your approval requests';

  @override
  String get approvalsOfflineTitle => 'You\'re offline';

  @override
  String get approvalsOfflineMessage =>
      'Showing approval requests saved on this device. Reconnect to record a decision.';

  @override
  String get approvalsOfflineNoCacheMessage =>
      'Reconnect to load your approval requests.';

  @override
  String get approvalsOfflineBlockedReason =>
      'Approving or denying is unavailable until you reconnect.';

  @override
  String get approvalsRefreshBlockedReason =>
      'Waiting for your latest approval requests before a decision can be saved.';

  @override
  String get approvalsReconcileFailedBlockedReason =>
      'Your latest approval requests couldn\'t be refreshed. Try again before recording a decision.';

  @override
  String get approvalsIssueOffline => 'Reconnect to continue.';

  @override
  String get approvalsIssueAwaitingRefresh =>
      'Waiting for your latest approval requests before this can continue.';

  @override
  String get approvalsIssueReconciliationFailed =>
      'Your latest approval requests couldn\'t be refreshed. Try again before continuing.';

  @override
  String get approvalsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get approvalsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get approvalsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get approvalsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get approvalsIssuePermission =>
      'Your account can\'t view or decide approval requests right now.';

  @override
  String get approvalsIssueNotFound =>
      'That approval request is no longer available.';

  @override
  String get approvalsIssueAlreadyDecided =>
      'This request was already decided. The latest decision is shown.';

  @override
  String get approvalsIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get approvalsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get approvalsIssueGeneric => 'We couldn\'t complete that. Try again.';

  @override
  String get approvalsEmptyTitle => 'No approval requests';

  @override
  String get approvalsEmptyMessage =>
      'High-risk actions from your personal agent will appear here before they proceed.';

  @override
  String get approvalsOpenActionLogAction => 'Open Action Log';

  @override
  String get approvalsTabPending => 'Pending';

  @override
  String get approvalsTabDecided => 'Decided';

  @override
  String get approvalsTabEmptyPendingTitle => 'Nothing is waiting for approval';

  @override
  String get approvalsTabEmptyPendingMessage =>
      'High-risk actions from your personal agent will appear here before they proceed.';

  @override
  String get approvalsTabEmptyPendingAction => 'View decided requests';

  @override
  String get approvalsTabEmptyDecidedTitle => 'No decided requests';

  @override
  String get approvalsTabEmptyDecidedMessage =>
      'Approvals and denials you record will show here with the decision time.';

  @override
  String get approvalsTabEmptyDecidedAction => 'View pending requests';

  @override
  String approvalsDecidedAt(String dateTime) {
    return 'Decided $dateTime';
  }

  @override
  String approvalsRequestedAt(String dateTime) {
    return 'Requested $dateTime';
  }

  @override
  String get approvalsStatusPending => 'Pending';

  @override
  String get approvalsStatusApproved => 'Approved';

  @override
  String get approvalsStatusDenied => 'Denied';

  @override
  String get approvalsOverlayTitle => 'Approval request';

  @override
  String get approvalsOverlayLoading => 'Preparing this approval request…';

  @override
  String get approvalsOverlayLoadErrorTitle =>
      'We couldn\'t load this approval request';

  @override
  String get approvalsOverlayDetailRetry => 'Retry loading request';

  @override
  String get approvalsOverlayCancel => 'Cancel';

  @override
  String get approvalsOverlayClose => 'Close';

  @override
  String get approvalsApproveAction => 'Approve';

  @override
  String get approvalsDenyAction => 'Deny';

  @override
  String get approvalsDecisionErrorTitle => 'We couldn\'t record your decision';

  @override
  String get approvalsDecisionOfflineBlockedReason =>
      'Reconnect to approve or deny this request.';

  @override
  String get approvalsDecisionAwaitingBlockedReason =>
      'Waiting for your latest approval requests before a decision can be saved.';

  @override
  String get approvalsDecisionReconcileFailedBlockedReason =>
      'Your latest approval requests couldn\'t be refreshed. Try again before recording a decision.';

  @override
  String get approvalsDecisionAlreadyDecidedBlockedReason =>
      'This request was already decided. The latest decision is shown.';

  @override
  String get approvalsDecisionNotPendingBlockedReason =>
      'This request is no longer pending.';

  @override
  String get approvalsFieldAction => 'Exact action';

  @override
  String get approvalsFieldCounterparty => 'Counterparty';

  @override
  String get approvalsFieldRequester => 'Requested by';

  @override
  String get approvalsFieldGateReason => 'Gate reason';

  @override
  String get approvalsFieldAmount => 'Amount';

  @override
  String get approvalsFieldSource => 'Source';

  @override
  String get approvalsFieldOutcome => 'Action outcome';

  @override
  String get approvalsFieldRequested => 'Requested';

  @override
  String get approvalsFieldDecided => 'Decided';

  @override
  String get approvalsGateReasonHighRisk => 'Flagged as a high-risk action';

  @override
  String get approvalsGateReasonOverSpendLimit =>
      'Over the spend limit you set';

  @override
  String get approvalsGateReasonContract => 'Commits you to a contract';

  @override
  String get approvalsGateReasonFallback =>
      'Your rules require a recorded decision before this can proceed';

  @override
  String get approvalsSourceOwnerSessionAction => 'Open owner session';

  @override
  String get approvalsSourceFriendThreadAction => 'Open friend thread';

  @override
  String get approvalsSourceUnavailableTitle => 'Source no longer available';

  @override
  String get approvalsSourceUnavailableMessage =>
      'The owner session or friend thread this request came from was deleted. This request can still be decided.';

  @override
  String get approvalsSourceNone =>
      'No owner session or friend thread is linked to this request.';

  @override
  String get approvalsOutcomeProposed => 'Proposed';

  @override
  String get approvalsOutcomeExecuted => 'Executed';

  @override
  String get approvalsOutcomeFailed => 'Failed';

  @override
  String get approvalsOutcomeDenied => 'Denied';

  @override
  String get approvalsOutcomeUnknown => 'Outcome unknown';

  @override
  String get approvalsOutcomeUnknownDetail =>
      'The outcome couldn\'t be confirmed. It won\'t be retried automatically.';

  @override
  String get approvalsFeedbackApproved => 'Approval recorded.';

  @override
  String get approvalsFeedbackDenied => 'Denied. No action was taken.';
}
