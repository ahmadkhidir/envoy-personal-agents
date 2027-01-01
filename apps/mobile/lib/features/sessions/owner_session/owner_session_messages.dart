/// Feature-local copy mapping for Screen 3 `/sessions/:id`
/// (`docs/Envoy/screens/03-owner-session.md`; NFR-027).
///
/// Maps controller failure categories, offline decisions, and validation
/// categories onto the Owner Session ARB catalog so no screen widget builds
/// user-facing sentences inline.
library;

import '../../../core/offline/offline.dart';
import 'l10n/owner_session_l10n.dart';
import 'owner_session_controller.dart';

/// Owner-readable message for a Screen 3 failure category.
String ownerSessionIssueMessage(
  OwnerSessionLocalizations l10n,
  OwnerSessionIssue issue,
) {
  return switch (issue.kind) {
    OwnerSessionIssueKind.offline => l10n.ownerSessionIssueOffline,
    OwnerSessionIssueKind.awaitingRefresh =>
      l10n.ownerSessionIssueAwaitingRefresh,
    OwnerSessionIssueKind.reconciliationFailed =>
      l10n.ownerSessionIssueReconciliationFailed,
    OwnerSessionIssueKind.network => l10n.ownerSessionIssueNetwork,
    OwnerSessionIssueKind.serviceUnavailable => l10n.ownerSessionIssueService,
    OwnerSessionIssueKind.unexpectedResponse =>
      l10n.ownerSessionIssueUnexpected,
    OwnerSessionIssueKind.unauthorized => l10n.ownerSessionIssueUnauthorized,
    OwnerSessionIssueKind.permissionDenied => l10n.ownerSessionIssuePermission,
    OwnerSessionIssueKind.notFound => l10n.ownerSessionIssueNotFound,
    OwnerSessionIssueKind.conflict => l10n.ownerSessionIssueConflict,
    OwnerSessionIssueKind.throttled =>
      issue.retryAfterSeconds == null
          ? l10n.ownerSessionIssueThrottled
          : l10n.ownerSessionIssueThrottledWait(issue.retryAfterSeconds!),
    OwnerSessionIssueKind.busy => l10n.ownerSessionIssueBusy,
    OwnerSessionIssueKind.messageRequired =>
      l10n.ownerSessionIssueMessageRequired,
    OwnerSessionIssueKind.messageTooLong =>
      l10n.ownerSessionIssueMessageTooLong,
    OwnerSessionIssueKind.titleRequired => l10n.ownerSessionTitleRequired,
    OwnerSessionIssueKind.titleTooLong => l10n.ownerSessionTitleTooLong,
    OwnerSessionIssueKind.memoryLabelRequired =>
      l10n.ownerSessionIssueMemoryLabelRequired,
    OwnerSessionIssueKind.memoryLabelTooLong =>
      l10n.ownerSessionIssueMemoryLabelTooLong,
    OwnerSessionIssueKind.memoryDetailRequired =>
      l10n.ownerSessionIssueMemoryDetailRequired,
    OwnerSessionIssueKind.memoryDetailTooLong =>
      l10n.ownerSessionIssueMemoryDetailTooLong,
    OwnerSessionIssueKind.turnFailed => l10n.ownerSessionIssueTurnFailed,
    OwnerSessionIssueKind.generic => l10n.ownerSessionIssueGeneric,
  };
}

/// True for failure categories that a retry action can resolve.
bool ownerSessionIssueIsRetryable(OwnerSessionIssue issue) {
  return switch (issue.kind) {
    OwnerSessionIssueKind.messageRequired ||
    OwnerSessionIssueKind.messageTooLong ||
    OwnerSessionIssueKind.titleRequired ||
    OwnerSessionIssueKind.titleTooLong ||
    OwnerSessionIssueKind.memoryLabelRequired ||
    OwnerSessionIssueKind.memoryLabelTooLong ||
    OwnerSessionIssueKind.memoryDetailRequired ||
    OwnerSessionIssueKind.memoryDetailTooLong ||
    OwnerSessionIssueKind.turnFailed => false,
    OwnerSessionIssueKind.offline ||
    OwnerSessionIssueKind.awaitingRefresh ||
    OwnerSessionIssueKind.reconciliationFailed ||
    OwnerSessionIssueKind.network ||
    OwnerSessionIssueKind.serviceUnavailable ||
    OwnerSessionIssueKind.unexpectedResponse ||
    OwnerSessionIssueKind.unauthorized ||
    OwnerSessionIssueKind.permissionDenied ||
    OwnerSessionIssueKind.notFound ||
    OwnerSessionIssueKind.conflict ||
    OwnerSessionIssueKind.throttled ||
    OwnerSessionIssueKind.busy ||
    OwnerSessionIssueKind.generic => true,
  };
}

/// Owner-readable reason a blocked session action cannot proceed.
String ownerSessionBlockedReason(
  OwnerSessionLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.ownerSessionIssueOffline,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.ownerSessionBlockedAwaitingRefresh,
    OfflineBlockReason.reconciliationFailed =>
      l10n.ownerSessionBlockedReconcileFailed,
    null => l10n.ownerSessionBlockedAwaitingRefresh,
  };
}

/// Title field validation error, or null when the field has no error.
String? ownerSessionTitleFieldError(
  OwnerSessionLocalizations l10n,
  OwnerSessionIssue? issue,
) {
  return switch (issue?.kind) {
    OwnerSessionIssueKind.titleRequired => l10n.ownerSessionTitleRequired,
    OwnerSessionIssueKind.titleTooLong => l10n.ownerSessionTitleTooLong,
    _ => null,
  };
}

/// True when a rename failure belongs to the title field rather than a banner.
bool ownerSessionTitleIssueIsValidation(OwnerSessionIssue issue) {
  return issue.kind == OwnerSessionIssueKind.titleRequired ||
      issue.kind == OwnerSessionIssueKind.titleTooLong;
}

/// Message field validation error, or null when the field has no error.
String? ownerSessionMessageFieldError(
  OwnerSessionLocalizations l10n,
  OwnerSessionIssue? issue,
) {
  return switch (issue?.kind) {
    OwnerSessionIssueKind.messageRequired =>
      l10n.ownerSessionIssueMessageRequired,
    OwnerSessionIssueKind.messageTooLong =>
      l10n.ownerSessionIssueMessageTooLong,
    _ => null,
  };
}

/// True when a turn failure belongs to the message field rather than a banner.
bool ownerSessionTurnIssueIsValidation(OwnerSessionIssue issue) {
  return issue.kind == OwnerSessionIssueKind.messageRequired ||
      issue.kind == OwnerSessionIssueKind.messageTooLong;
}

/// Remembered-detail label field validation error, or null.
String? ownerSessionMemoryLabelFieldError(
  OwnerSessionLocalizations l10n,
  OwnerSessionIssue? issue,
) {
  return switch (issue?.kind) {
    OwnerSessionIssueKind.memoryLabelRequired =>
      l10n.ownerSessionIssueMemoryLabelRequired,
    OwnerSessionIssueKind.memoryLabelTooLong =>
      l10n.ownerSessionIssueMemoryLabelTooLong,
    _ => null,
  };
}

/// Remembered-detail text field validation error, or null.
String? ownerSessionMemoryDetailFieldError(
  OwnerSessionLocalizations l10n,
  OwnerSessionIssue? issue,
) {
  return switch (issue?.kind) {
    OwnerSessionIssueKind.memoryDetailRequired =>
      l10n.ownerSessionIssueMemoryDetailRequired,
    OwnerSessionIssueKind.memoryDetailTooLong =>
      l10n.ownerSessionIssueMemoryDetailTooLong,
    _ => null,
  };
}
