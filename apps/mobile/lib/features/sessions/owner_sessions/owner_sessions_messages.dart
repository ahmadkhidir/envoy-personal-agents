/// Feature-local copy mapping for Screen 2 `/sessions`
/// (`docs/Envoy/screens/02-owner-sessions.md`; `FEAT-003`; NFR-027).
///
/// Maps controller issue categories, offline block reasons, session statuses,
/// and success feedback onto the Owner Sessions ARB catalog so screen widgets
/// never assemble user-facing sentences inline.
library;

import '../../../core/contracts/contracts.dart';
import '../../../core/offline/offline.dart';
import 'l10n/owner_sessions_l10n.dart';
import 'owner_sessions_controller.dart';

/// Owner-readable message for one controller failure category.
String ownerSessionsIssueMessage(
  OwnerSessionsLocalizations l10n,
  OwnerSessionsIssue issue,
) {
  return switch (issue.kind) {
    OwnerSessionsIssueKind.offline => l10n.ownerSessionsIssueOffline,
    OwnerSessionsIssueKind.awaitingRefresh =>
      l10n.ownerSessionsIssueAwaitingRefresh,
    OwnerSessionsIssueKind.reconciliationFailed =>
      l10n.ownerSessionsIssueReconciliationFailed,
    OwnerSessionsIssueKind.network => l10n.ownerSessionsIssueNetwork,
    OwnerSessionsIssueKind.serviceUnavailable => l10n.ownerSessionsIssueService,
    OwnerSessionsIssueKind.unexpectedResponse =>
      l10n.ownerSessionsIssueUnexpected,
    OwnerSessionsIssueKind.unauthorized => l10n.ownerSessionsIssueUnauthorized,
    OwnerSessionsIssueKind.permissionDenied =>
      l10n.ownerSessionsIssuePermission,
    OwnerSessionsIssueKind.notFound => l10n.ownerSessionsIssueNotFound,
    OwnerSessionsIssueKind.conflict => l10n.ownerSessionsIssueConflict,
    OwnerSessionsIssueKind.throttled => l10n.ownerSessionsIssueThrottled,
    OwnerSessionsIssueKind.titleRequired =>
      l10n.ownerSessionsIssueTitleRequired,
    OwnerSessionsIssueKind.titleTooLong => l10n.ownerSessionsIssueTitleTooLong,
    OwnerSessionsIssueKind.invalidRequest =>
      l10n.ownerSessionsIssueInvalidRequest,
    OwnerSessionsIssueKind.busy => l10n.ownerSessionsIssueBusy,
    OwnerSessionsIssueKind.generic => l10n.ownerSessionsIssueGeneric,
  };
}

/// True for failure categories that a retry action can resolve.
bool ownerSessionsIssueIsRetryable(OwnerSessionsIssue issue) {
  return switch (issue.kind) {
    OwnerSessionsIssueKind.titleRequired ||
    OwnerSessionsIssueKind.titleTooLong ||
    OwnerSessionsIssueKind.invalidRequest => false,
    OwnerSessionsIssueKind.offline ||
    OwnerSessionsIssueKind.awaitingRefresh ||
    OwnerSessionsIssueKind.reconciliationFailed ||
    OwnerSessionsIssueKind.network ||
    OwnerSessionsIssueKind.serviceUnavailable ||
    OwnerSessionsIssueKind.unexpectedResponse ||
    OwnerSessionsIssueKind.unauthorized ||
    OwnerSessionsIssueKind.permissionDenied ||
    OwnerSessionsIssueKind.notFound ||
    OwnerSessionsIssueKind.conflict ||
    OwnerSessionsIssueKind.throttled ||
    OwnerSessionsIssueKind.busy ||
    OwnerSessionsIssueKind.generic => true,
  };
}

/// Owner-readable reason a blocked session action cannot proceed.
String ownerSessionsBlockedReason(
  OwnerSessionsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.ownerSessionsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.ownerSessionsRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.ownerSessionsReconcileFailedBlockedReason,
    null => l10n.ownerSessionsRefreshBlockedReason,
  };
}

/// Owner-readable label for one session lifecycle status.
String ownerSessionsStatusLabel(
  OwnerSessionsLocalizations l10n,
  OwnerSessionStatus status,
) {
  return switch (status) {
    OwnerSessionStatus.active => l10n.ownerSessionsStatusActive,
    OwnerSessionStatus.closed => l10n.ownerSessionsStatusClosed,
    OwnerSessionStatus.deleted => l10n.ownerSessionsStatusDeleted,
  };
}

/// Owner-readable success feedback for a confirmed session mutation.
String ownerSessionsFeedbackMessage(
  OwnerSessionsLocalizations l10n,
  OwnerSessionsFeedback feedback,
) {
  return switch (feedback.kind) {
    OwnerSessionsFeedbackKind.renamed => l10n.ownerSessionsFeedbackRenamed(
      feedback.title,
    ),
    OwnerSessionsFeedbackKind.deleted => l10n.ownerSessionsFeedbackDeleted(
      feedback.title,
    ),
  };
}
