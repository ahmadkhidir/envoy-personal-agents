/// Feature-local copy mapping for Screen 7 `/memory`
/// (`docs/Envoy/screens/07-memory.md`; `FEAT-010`; NFR-027).
///
/// Maps controller failure categories, offline decisions, and feedback kinds
/// onto the Memory ARB catalog so no screen widget builds user-facing
/// sentences inline.
library;

import '../../core/offline/offline.dart';
import 'l10n/memory_l10n.dart';
import 'memory_controller.dart';

/// Owner-readable message for one Memory failure category.
String memoryIssueMessage(MemoryLocalizations l10n, MemoryIssue issue) {
  return switch (issue.kind) {
    MemoryIssueKind.offline => l10n.memoryIssueOffline,
    MemoryIssueKind.awaitingRefresh => l10n.memoryIssueAwaitingRefresh,
    MemoryIssueKind.reconciliationFailed =>
      l10n.memoryIssueReconciliationFailed,
    MemoryIssueKind.network => l10n.memoryIssueNetwork,
    MemoryIssueKind.serviceUnavailable => l10n.memoryIssueService,
    MemoryIssueKind.unexpectedResponse => l10n.memoryIssueUnexpected,
    MemoryIssueKind.unauthorized => l10n.memoryIssueUnauthorized,
    MemoryIssueKind.permissionDenied => l10n.memoryIssuePermission,
    MemoryIssueKind.notFound => l10n.memoryIssueNotFound,
    MemoryIssueKind.conflict => l10n.memoryIssueConflict,
    MemoryIssueKind.throttled => issue.retryAfterSeconds == null
        ? l10n.memoryIssueThrottledNoWait
        : l10n.memoryIssueThrottled(issue.retryAfterSeconds!),
    MemoryIssueKind.validation => l10n.memoryIssueValidation,
    MemoryIssueKind.labelRequired => l10n.memoryIssueLabelRequired,
    MemoryIssueKind.detailRequired => l10n.memoryIssueDetailRequired,
    MemoryIssueKind.labelTooLong => l10n.memoryIssueLabelTooLong,
    MemoryIssueKind.detailTooLong => l10n.memoryIssueDetailTooLong,
    MemoryIssueKind.busy => l10n.memoryIssueBusy,
    MemoryIssueKind.generic => l10n.memoryIssueGeneric,
  };
}

/// True for failure categories a retry action can resolve without edits.
bool memoryIssueIsRetryable(MemoryIssue issue) {
  return switch (issue.kind) {
    MemoryIssueKind.labelRequired ||
    MemoryIssueKind.detailRequired ||
    MemoryIssueKind.labelTooLong ||
    MemoryIssueKind.detailTooLong ||
    MemoryIssueKind.validation ||
    MemoryIssueKind.unauthorized ||
    MemoryIssueKind.permissionDenied ||
    MemoryIssueKind.notFound ||
    MemoryIssueKind.conflict ||
    MemoryIssueKind.busy => false,
    MemoryIssueKind.offline ||
    MemoryIssueKind.awaitingRefresh ||
    MemoryIssueKind.reconciliationFailed ||
    MemoryIssueKind.network ||
    MemoryIssueKind.serviceUnavailable ||
    MemoryIssueKind.unexpectedResponse ||
    MemoryIssueKind.throttled ||
    MemoryIssueKind.generic => true,
  };
}

/// Owner-readable reason a blocked memory write cannot proceed.
String memoryBlockedReason(
  MemoryLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.memoryOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.memoryIssueAwaitingRefresh,
    OfflineBlockReason.reconciliationFailed =>
      l10n.memoryIssueReconciliationFailed,
    null => l10n.memoryIssueAwaitingRefresh,
  };
}

/// Owner-readable success feedback for a confirmed server action.
String memoryFeedbackMessage(
  MemoryLocalizations l10n,
  MemoryFeedback feedback,
) {
  return switch (feedback.kind) {
    MemoryFeedbackKind.added => l10n.memoryFeedbackAdded,
    MemoryFeedbackKind.corrected => l10n.memoryFeedbackCorrected,
    MemoryFeedbackKind.deleted => l10n.memoryFeedbackDeleted,
  };
}
