/// Feature-local copy mapping for Screen 16 `/safety`
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`; NFR-027).
///
/// Maps controller failure categories, offline decisions, feedback, report
/// enum labels, and crisis resource identities onto the Safety ARB catalog so
/// no screen widget builds user-facing sentences inline.
library;

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import 'l10n/safety_l10n.dart';
import 'safety_controller.dart';
import 'safety_crisis_resources.dart';

/// Owner-readable message for one Safety failure category.
String safetyIssueMessage(SafetyLocalizations l10n, SafetyIssue issue) {
  return switch (issue.kind) {
    SafetyIssueKind.offline => l10n.safetyIssueOffline,
    SafetyIssueKind.awaitingRefresh => l10n.safetyIssueAwaitingRefresh,
    SafetyIssueKind.reconciliationFailed =>
      l10n.safetyIssueReconciliationFailed,
    SafetyIssueKind.network => l10n.safetyIssueNetwork,
    SafetyIssueKind.serviceUnavailable => l10n.safetyIssueService,
    SafetyIssueKind.unexpectedResponse => l10n.safetyIssueUnexpected,
    SafetyIssueKind.unauthorized => l10n.safetyIssueUnauthorized,
    SafetyIssueKind.permissionDenied => l10n.safetyIssuePermission,
    SafetyIssueKind.notFound => l10n.safetyIssueNotFound,
    SafetyIssueKind.conflict => l10n.safetyIssueConflict,
    SafetyIssueKind.throttled =>
      issue.retryAfterSeconds == null
          ? l10n.safetyIssueThrottledNoWait
          : l10n.safetyIssueThrottled(issue.retryAfterSeconds!),
    SafetyIssueKind.busy => l10n.safetyIssueBusy,
    SafetyIssueKind.clipboardUnavailable =>
      l10n.safetyIssueClipboardUnavailable(supportEmailAddress),
    SafetyIssueKind.generic => l10n.safetyIssueGeneric,
  };
}

/// Owner-readable reason an unblock write cannot proceed.
String safetyBlockedReason(
  SafetyLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.safetyOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.safetyRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.safetyReconcileFailedBlockedReason,
    null => l10n.safetyRefreshBlockedReason,
  };
}

/// Owner-readable success feedback for a confirmed server action.
String safetyFeedbackMessage(
  SafetyLocalizations l10n,
  SafetyFeedback feedback,
) {
  return switch (feedback.kind) {
    SafetyFeedbackKind.unblocked => l10n.safetyFeedbackUnblocked(feedback.name),
  };
}

/// Owner-readable label for a filed report reason (`FEAT-011`, `C-054`).
String safetyReportReasonLabel(
  SafetyLocalizations l10n,
  SafetyReportReason? reason,
) {
  return switch (reason) {
    SafetyReportReason.impersonation => l10n.safetyReportReasonImpersonation,
    SafetyReportReason.unwantedContact =>
      l10n.safetyReportReasonUnwantedContact,
    SafetyReportReason.harmfulContent => l10n.safetyReportReasonHarmfulContent,
    SafetyReportReason.spam => l10n.safetyReportReasonSpam,
    SafetyReportReason.other => l10n.safetyReportReasonOther,
    null => l10n.safetyReportReasonNotProvided,
  };
}

/// Owner-readable label for a filed report handling state.
String safetyReportStatusLabel(
  SafetyLocalizations l10n,
  SafetyReportStatus status,
) {
  return switch (status) {
    SafetyReportStatus.open => l10n.safetyReportStatusOpen,
    SafetyReportStatus.actioned => l10n.safetyReportStatusActioned,
    SafetyReportStatus.dismissed => l10n.safetyReportStatusDismissed,
  };
}

/// Localized region label for a crisis resource group.
String safetyCrisisRegionLabel(SafetyLocalizations l10n, CrisisRegion region) {
  return switch (region) {
    CrisisRegion.unitedStates => l10n.safetyCrisisRegionUnitedStates,
    CrisisRegion.europeanUnion => l10n.safetyCrisisRegionEuropeanUnion,
  };
}

/// Localized service name for one crisis resource.
String safetyCrisisResourceName(SafetyLocalizations l10n, CrisisResourceId id) {
  return switch (id) {
    CrisisResourceId.us988Lifeline => l10n.safetyCrisisUsLifelineName,
    CrisisResourceId.usCrisisTextLine => l10n.safetyCrisisUsTextLineName,
    CrisisResourceId.euEmergency112 => l10n.safetyCrisisEuEmergencyName,
    CrisisResourceId.euEmotionalSupport116123 => l10n.safetyCrisisEuSupportName,
  };
}

/// Localized contact detail for one crisis resource.
String safetyCrisisResourceContact(
  SafetyLocalizations l10n,
  CrisisResourceId id,
) {
  return switch (id) {
    CrisisResourceId.us988Lifeline => l10n.safetyCrisisUsLifelineContact,
    CrisisResourceId.usCrisisTextLine => l10n.safetyCrisisUsTextLineContact,
    CrisisResourceId.euEmergency112 => l10n.safetyCrisisEuEmergencyContact,
    CrisisResourceId.euEmotionalSupport116123 =>
      l10n.safetyCrisisEuSupportContact,
  };
}
