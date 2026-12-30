/// Feature-local copy mapping for Screen 12 `/notifications`
/// (`docs/Envoy/screens/12-notifications.md`; `FEAT-013`; NFR-027).
///
/// Maps controller issue categories, notification kinds, and push setup
/// failures onto the Notifications ARB catalog so no screen widget builds
/// user-facing sentences inline.
library;

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import 'l10n/notifications_l10n.dart';
import 'notifications_controller.dart';

/// Owner-readable message for one controller failure category.
String notificationsIssueMessage(
  NotificationsLocalizations l10n,
  NotificationsIssue issue,
) {
  return switch (issue.kind) {
    NotificationsIssueKind.offline => l10n.notificationsIssueOffline,
    NotificationsIssueKind.awaitingRefresh =>
      l10n.notificationsIssueAwaitingRefresh,
    NotificationsIssueKind.reconciliationFailed =>
      l10n.notificationsIssueReconciliationFailed,
    NotificationsIssueKind.network => l10n.notificationsIssueNetwork,
    NotificationsIssueKind.serviceUnavailable => l10n.notificationsIssueService,
    NotificationsIssueKind.unexpectedResponse =>
      l10n.notificationsIssueUnexpected,
    NotificationsIssueKind.unauthorized => l10n.notificationsIssueUnauthorized,
    NotificationsIssueKind.permissionDenied =>
      l10n.notificationsIssuePermission,
    NotificationsIssueKind.notFound => l10n.notificationsIssueNotFound,
    NotificationsIssueKind.throttled => l10n.notificationsIssueThrottled,
    NotificationsIssueKind.busy => l10n.notificationsIssueBusy,
    NotificationsIssueKind.generic => l10n.notificationsIssueGeneric,
  };
}

/// Owner-readable reason a blocked notification action cannot proceed.
String notificationsBlockedReason(
  NotificationsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.notificationsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.notificationsRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.notificationsReconcileFailedBlockedReason,
    null => l10n.notificationsRefreshBlockedReason,
  };
}

/// Owner-readable label for a notification kind.
String notificationsKindLabel(
  NotificationsLocalizations l10n,
  NotificationKind kind,
) {
  return switch (kind) {
    NotificationKind.friendInvitation => l10n.notificationsKindFriendInvitation,
    NotificationKind.joinRequest => l10n.notificationsKindJoinRequest,
    NotificationKind.negotiationOutcome =>
      l10n.notificationsKindNegotiationOutcome,
    NotificationKind.approvalRequest => l10n.notificationsKindApprovalRequest,
    NotificationKind.actionResult => l10n.notificationsKindActionResult,
    NotificationKind.safety => l10n.notificationsKindSafety,
    NotificationKind.system => l10n.notificationsKindSystem,
  };
}

/// Title for a push setup failure banner.
String notificationsPushIssueTitle(
  NotificationsLocalizations l10n,
  PushSetupIssue issue,
) {
  return switch (issue.kind) {
    PushSetupIssueKind.settingsUnavailable =>
      l10n.notificationsPushSettingsErrorTitle,
    PushSetupIssueKind.revocationFailed =>
      l10n.notificationsPushRevokeErrorTitle,
    PushSetupIssueKind.permissionUnavailable ||
    PushSetupIssueKind.tokenUnavailable ||
    PushSetupIssueKind.unavailable ||
    PushSetupIssueKind.registrationFailed => l10n.notificationsPushErrorTitle,
  };
}

/// Message for a push setup failure banner.
String notificationsPushIssueMessage(
  NotificationsLocalizations l10n,
  PushSetupIssue issue,
) {
  return switch (issue.kind) {
    PushSetupIssueKind.permissionUnavailable =>
      l10n.notificationsPushPermissionUnavailable,
    PushSetupIssueKind.tokenUnavailable =>
      l10n.notificationsPushTokenUnavailable,
    PushSetupIssueKind.unavailable => l10n.notificationsPushUnavailable,
    PushSetupIssueKind.registrationFailed =>
      l10n.notificationsPushRegistrationFailed,
    PushSetupIssueKind.revocationFailed =>
      l10n.notificationsPushRevocationFailed,
    PushSetupIssueKind.settingsUnavailable =>
      l10n.notificationsPushSettingsErrorMessage,
  };
}
