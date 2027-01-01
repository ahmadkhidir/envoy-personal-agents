/// Feature-local copy mapping for Screen 8 `/approvals`
/// (`docs/Envoy/screens/08-approvals.md`; `FEAT-007`; NFR-027).
///
/// Maps controller issue categories, offline blocks, contract enums, and
/// success feedback onto the Approvals ARB catalog so no screen or overlay
/// builds user-facing sentences inline.
library;

import '../../app/app_routes.dart';
import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import 'approvals_controller.dart';
import 'l10n/approvals_l10n.dart';

/// Owner-readable message for one controller failure category.
String approvalsIssueMessage(
  ApprovalsLocalizations l10n,
  ApprovalsIssue issue,
) {
  return switch (issue.kind) {
    ApprovalsIssueKind.offline => l10n.approvalsIssueOffline,
    ApprovalsIssueKind.awaitingRefresh => l10n.approvalsIssueAwaitingRefresh,
    ApprovalsIssueKind.reconciliationFailed =>
      l10n.approvalsIssueReconciliationFailed,
    ApprovalsIssueKind.network => l10n.approvalsIssueNetwork,
    ApprovalsIssueKind.serviceUnavailable => l10n.approvalsIssueService,
    ApprovalsIssueKind.unexpectedResponse => l10n.approvalsIssueUnexpected,
    ApprovalsIssueKind.unauthorized => l10n.approvalsIssueUnauthorized,
    ApprovalsIssueKind.permissionDenied => l10n.approvalsIssuePermission,
    ApprovalsIssueKind.notFound => l10n.approvalsIssueNotFound,
    ApprovalsIssueKind.alreadyDecided => l10n.approvalsIssueAlreadyDecided,
    ApprovalsIssueKind.throttled => l10n.approvalsIssueThrottled,
    ApprovalsIssueKind.busy => l10n.approvalsIssueBusy,
    ApprovalsIssueKind.notPending =>
      l10n.approvalsDecisionNotPendingBlockedReason,
    ApprovalsIssueKind.generic => l10n.approvalsIssueGeneric,
  };
}

/// Owner-readable reason a blocked approval decision cannot proceed.
String approvalsOfflineBlockedReason(
  ApprovalsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.approvalsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.approvalsRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.approvalsReconcileFailedBlockedReason,
    null => l10n.approvalsRefreshBlockedReason,
  };
}

/// Owner-readable reason approve and deny are disabled inside the overlay.
String? approvalsDecisionBlockedReason(
  ApprovalsLocalizations l10n,
  ApprovalsController controller,
) {
  final ApprovalRequestView? view = controller.overlayView;
  if (view == null ||
      view.approvalRequest.status != ApprovalRequestStatus.pending) {
    return null;
  }
  if (controller.decisionIssue?.kind == ApprovalsIssueKind.alreadyDecided) {
    return l10n.approvalsDecisionAlreadyDecidedBlockedReason;
  }
  final OfflineWriteDecision decision = controller.approvalDecisionWrite;
  if (decision.isAllowed) {
    return null;
  }
  return switch (decision.blockReason) {
    OfflineBlockReason.offline => l10n.approvalsDecisionOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.approvalsDecisionAwaitingBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.approvalsDecisionReconcileFailedBlockedReason,
    null => l10n.approvalsDecisionAwaitingBlockedReason,
  };
}

/// Owner-readable gate reason label.
String approvalsGateReasonLabel(
  ApprovalsLocalizations l10n,
  ApprovalReason? reason,
) {
  return switch (reason) {
    ApprovalReason.highRisk => l10n.approvalsGateReasonHighRisk,
    ApprovalReason.overSpendLimit => l10n.approvalsGateReasonOverSpendLimit,
    ApprovalReason.contract => l10n.approvalsGateReasonContract,
    null => l10n.approvalsGateReasonFallback,
  };
}

/// Owner-readable request status label.
String approvalsStatusLabel(
  ApprovalsLocalizations l10n,
  ApprovalRequestStatus status,
) {
  return switch (status) {
    ApprovalRequestStatus.pending => l10n.approvalsStatusPending,
    ApprovalRequestStatus.approved => l10n.approvalsStatusApproved,
    ApprovalRequestStatus.denied => l10n.approvalsStatusDenied,
  };
}

/// Owner-readable label for the latest connected action outcome.
String approvalsOutcomeLabel(
  ApprovalsLocalizations l10n,
  ConnectedActionStatus status,
) {
  return switch (status) {
    ConnectedActionStatus.proposed => l10n.approvalsOutcomeProposed,
    ConnectedActionStatus.executed => l10n.approvalsOutcomeExecuted,
    ConnectedActionStatus.failed => l10n.approvalsOutcomeFailed,
    ConnectedActionStatus.denied => l10n.approvalsOutcomeDenied,
    ConnectedActionStatus.unknown => l10n.approvalsOutcomeUnknown,
  };
}

/// Success feedback message for a confirmed decision.
String approvalsFeedbackMessage(
  ApprovalsLocalizations l10n,
  ApprovalsFeedback feedback,
) {
  return switch (feedback.kind) {
    ApprovalsFeedbackKind.approved => l10n.approvalsFeedbackApproved,
    ApprovalsFeedbackKind.denied => l10n.approvalsFeedbackDenied,
  };
}

/// Originating owner-session route, or null when unavailable or absent.
String? approvalOwnerSessionRoute(ApprovalRequestView view) {
  if (!view.sourceAvailable) {
    return null;
  }
  final String? id = view.approvalRequest.ownerSessionId;
  if (id == null || id.isEmpty) {
    return null;
  }
  return AppRoutes.ownerSession(id);
}

/// Originating friend-thread route, or null when unavailable or absent.
String? approvalFriendThreadRoute(ApprovalRequestView view) {
  if (!view.sourceAvailable) {
    return null;
  }
  final String? id = view.approvalRequest.friendThreadId;
  if (id == null || id.isEmpty) {
    return null;
  }
  return AppRoutes.friendThread(id);
}
