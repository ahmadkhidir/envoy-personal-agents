/// Feature-local copy mapping for Screen 14 `/profile`
/// (`docs/Envoy/screens/14-owner-profile.md`; NFR-027).
///
/// Maps controller failure categories and offline decisions onto the Owner
/// Profile ARB catalog so no screen widget builds user-facing sentences inline.
library;

import '../../core/offline/offline.dart';
import 'l10n/profile_l10n.dart';
import 'profile_controller.dart';

/// Owner-readable message for one Owner Profile failure category.
String profileIssueMessage(ProfileLocalizations l10n, ProfileIssue issue) {
  return switch (issue.kind) {
    ProfileIssueKind.offline => l10n.profileIssueOffline,
    ProfileIssueKind.awaitingRefresh => l10n.profileIssueAwaitingRefresh,
    ProfileIssueKind.reconciliationFailed =>
      l10n.profileIssueReconciliationFailed,
    ProfileIssueKind.network => l10n.profileIssueNetwork,
    ProfileIssueKind.serviceUnavailable => l10n.profileIssueService,
    ProfileIssueKind.unexpectedResponse => l10n.profileIssueUnexpected,
    ProfileIssueKind.unauthorized => l10n.profileIssueUnauthorized,
    ProfileIssueKind.permissionDenied => l10n.profileIssuePermission,
    ProfileIssueKind.notFound => l10n.profileIssueNotFound,
    ProfileIssueKind.conflict => l10n.profileIssueConflict,
    ProfileIssueKind.throttled =>
      issue.retryAfterSeconds == null
          ? l10n.profileIssueThrottledNoWait
          : l10n.profileIssueThrottled(issue.retryAfterSeconds!),
    ProfileIssueKind.busy => l10n.profileIssueBusy,
    ProfileIssueKind.availabilityTooLong =>
      l10n.profileIssueAvailabilityTooLong,
    ProfileIssueKind.preferencesTooLong => l10n.profileIssuePreferencesTooLong,
    ProfileIssueKind.boundariesTooLong => l10n.profileIssueBoundariesTooLong,
    ProfileIssueKind.notLoaded => l10n.profileIssueNotLoaded,
    ProfileIssueKind.generic => l10n.profileIssueGeneric,
  };
}

/// Owner-readable reason a blocked save cannot proceed.
String profileBlockedReason(
  ProfileLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.profileOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.profileIssueAwaitingRefresh,
    OfflineBlockReason.reconciliationFailed =>
      l10n.profileIssueReconciliationFailed,
    null => l10n.profileIssueAwaitingRefresh,
  };
}
