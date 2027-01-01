/// Feature-local copy mapping for Screen 4 `/friends`
/// (`docs/Envoy/screens/04-friend-connections.md`; NFR-027).
///
/// Maps controller failure categories, offline decisions, feedback kinds, and
/// contract enum codes onto the Friends ARB catalog so no screen or overlay
/// builds user-facing sentences inline.
library;

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import 'friend_connections_controller.dart';
import 'l10n/friends_l10n.dart';

/// Owner-readable message for a controller failure category.
String friendConnectionsIssueMessage(
  FriendsLocalizations l10n,
  FriendsIssue issue,
) {
  return switch (issue.kind) {
    FriendsIssueKind.offline => l10n.friendsIssueOffline,
    FriendsIssueKind.awaitingRefresh => l10n.friendsIssueAwaitingRefresh,
    FriendsIssueKind.network => l10n.friendsIssueNetwork,
    FriendsIssueKind.serviceUnavailable => l10n.friendsIssueService,
    FriendsIssueKind.unexpectedResponse => l10n.friendsIssueUnexpected,
    FriendsIssueKind.unauthorized => l10n.friendsIssueUnauthorized,
    FriendsIssueKind.permissionDenied => l10n.friendsIssuePermission,
    FriendsIssueKind.emailNotFound => l10n.friendsIssueEmailNotFound,
    FriendsIssueKind.notFound => l10n.friendsIssueNotFound,
    FriendsIssueKind.conflict => l10n.friendsIssueConflict,
    FriendsIssueKind.throttled => l10n.friendsIssueThrottled,
    FriendsIssueKind.invalidEmailRequired =>
      l10n.friendsIssueInvalidEmailRequired,
    FriendsIssueKind.invalidEmailFormat => l10n.friendsIssueInvalidEmailFormat,
    FriendsIssueKind.invalidGroupNameRequired =>
      l10n.friendsIssueGroupNameRequired,
    FriendsIssueKind.invalidGroupNameTooLong =>
      l10n.friendsIssueGroupNameTooLong,
    FriendsIssueKind.descriptionTooLong => l10n.friendsIssueDescriptionTooLong,
    FriendsIssueKind.busy => l10n.friendsIssueBusy,
    FriendsIssueKind.noConsentChoice => l10n.friendsIssueNoConsentChoice,
    FriendsIssueKind.generic => l10n.friendsIssueGeneric,
  };
}

/// True for failure categories that a retry action can resolve.
bool friendConnectionsIssueIsRetryable(FriendsIssue issue) {
  return switch (issue.kind) {
    FriendsIssueKind.invalidEmailRequired ||
    FriendsIssueKind.invalidEmailFormat ||
    FriendsIssueKind.invalidGroupNameRequired ||
    FriendsIssueKind.invalidGroupNameTooLong ||
    FriendsIssueKind.descriptionTooLong ||
    FriendsIssueKind.noConsentChoice => false,
    FriendsIssueKind.busy ||
    FriendsIssueKind.unauthorized ||
    FriendsIssueKind.permissionDenied ||
    FriendsIssueKind.emailNotFound ||
    FriendsIssueKind.notFound ||
    FriendsIssueKind.conflict ||
    FriendsIssueKind.offline ||
    FriendsIssueKind.awaitingRefresh ||
    FriendsIssueKind.network ||
    FriendsIssueKind.serviceUnavailable ||
    FriendsIssueKind.unexpectedResponse ||
    FriendsIssueKind.throttled ||
    FriendsIssueKind.generic => true,
  };
}

/// Owner-readable reason a blocked write cannot proceed.
String friendConnectionsBlockedReason(
  FriendsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.friendsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.friendsRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.friendsReconcileFailedBlockedReason,
    null => l10n.friendsRefreshBlockedReason,
  };
}

/// Owner-readable success feedback for a confirmed server action.
String friendConnectionsFeedbackMessage(
  FriendsLocalizations l10n,
  FriendsFeedback feedback,
) {
  final String name = feedback.name ?? '';
  return switch (feedback.kind) {
    FriendsFeedbackKind.invitationSent => l10n.friendsFeedbackInvitationSent(
      name,
    ),
    FriendsFeedbackKind.invitationResent =>
      l10n.friendsFeedbackInvitationResent(name),
    FriendsFeedbackKind.alreadyConnected =>
      l10n.friendsFeedbackAlreadyConnected(name),
    FriendsFeedbackKind.consentRecorded => l10n.friendsFeedbackConsentRecorded(
      name,
    ),
    FriendsFeedbackKind.bothConsented => l10n.friendsFeedbackBothConsented(
      name,
    ),
    FriendsFeedbackKind.invitationDeclined =>
      l10n.friendsFeedbackInvitationDeclined(name),
    FriendsFeedbackKind.consentWithdrawn =>
      l10n.friendsFeedbackConsentWithdrawn(name),
    FriendsFeedbackKind.invitationCanceled =>
      l10n.friendsFeedbackInvitationCanceled(name),
    FriendsFeedbackKind.friendRemoved => l10n.friendsFeedbackFriendRemoved(
      name,
    ),
    FriendsFeedbackKind.blocked => l10n.friendsFeedbackBlocked(name),
    FriendsFeedbackKind.unblocked => l10n.friendsFeedbackUnblocked(name),
    FriendsFeedbackKind.reportSubmitted => l10n.friendsFeedbackReportSubmitted,
    FriendsFeedbackKind.groupSaved => l10n.friendsFeedbackGroupSaved(name),
    FriendsFeedbackKind.groupDeleted => l10n.friendsFeedbackGroupDeleted(name),
  };
}

/// Owner-readable consent state label.
String friendConnectionsConsentLabel(
  FriendsLocalizations l10n,
  ConsentStatus status,
) {
  return switch (status) {
    ConsentStatus.pending => l10n.friendsConsentPending,
    ConsentStatus.consented => l10n.friendsConsentConsented,
    ConsentStatus.declined => l10n.friendsConsentDeclined,
    ConsentStatus.withdrawn => l10n.friendsConsentWithdrawn,
  };
}

/// Owner-readable policy rule action category (`FEAT-006`, C-035).
String friendConnectionsRuleActionLabel(
  FriendsLocalizations l10n,
  PolicyActionCategory actionCategory,
) {
  return switch (actionCategory) {
    PolicyActionCategory.messaging => l10n.friendsGroupActionMessaging,
    PolicyActionCategory.scheduling => l10n.friendsGroupActionScheduling,
    PolicyActionCategory.dataSharing => l10n.friendsGroupActionDataSharing,
    PolicyActionCategory.purchases => l10n.friendsGroupActionPurchases,
  };
}

/// Owner-readable policy rule effect (`FEAT-006`, C-035).
String friendConnectionsRuleEffectLabel(
  FriendsLocalizations l10n,
  PolicyEffect effect,
) {
  return switch (effect) {
    PolicyEffect.allow => l10n.friendsGroupEffectAllow,
    PolicyEffect.deny => l10n.friendsGroupEffectDeny,
    PolicyEffect.approvalRequired => l10n.friendsGroupEffectApprovalRequired,
  };
}
