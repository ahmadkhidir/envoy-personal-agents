/// Feature-local copy mapping for Screen 6 `/agent-controls`
/// (`docs/Envoy/screens/06-agent-controls.md`; `FEAT-006`; NFR-027).
///
/// Maps controller failure categories, offline decisions, contract enum
/// values, and policy rule summaries onto the Agent Controls ARB catalog so
/// no screen or sheet builds user-facing sentences inline.
library;

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import 'agent_controls_controller.dart';
import 'l10n/agent_controls_l10n.dart';

/// Owner-readable message for a controller failure category.
String agentControlsIssueMessage(
  AgentControlsLocalizations l10n,
  AgentControlsIssue issue,
) {
  return switch (issue.kind) {
    AgentControlsIssueKind.offline => l10n.agentControlsIssueOffline,
    AgentControlsIssueKind.awaitingRefresh =>
      l10n.agentControlsIssueAwaitingRefresh,
    AgentControlsIssueKind.reconciliationFailed =>
      l10n.agentControlsIssueAwaitingRefresh,
    AgentControlsIssueKind.network => l10n.agentControlsIssueNetwork,
    AgentControlsIssueKind.serviceUnavailable => l10n.agentControlsIssueService,
    AgentControlsIssueKind.unexpectedResponse =>
      l10n.agentControlsIssueUnexpected,
    AgentControlsIssueKind.unauthorized => l10n.agentControlsIssueUnauthorized,
    AgentControlsIssueKind.permissionDenied =>
      l10n.agentControlsIssuePermission,
    AgentControlsIssueKind.notFound => l10n.agentControlsIssueNotFound,
    AgentControlsIssueKind.conflict => l10n.agentControlsIssueConflict,
    AgentControlsIssueKind.throttled => l10n.agentControlsIssueThrottled,
    AgentControlsIssueKind.busy => l10n.agentControlsIssueBusy,
    AgentControlsIssueKind.spendLimitRequired =>
      l10n.agentControlsSpendLimitRequired,
    AgentControlsIssueKind.spendLimitInvalid =>
      l10n.agentControlsSpendLimitInvalid,
    AgentControlsIssueKind.spendCurrencyRequired =>
      l10n.agentControlsSpendCurrencyRequired,
    AgentControlsIssueKind.spendCurrencyInvalid =>
      l10n.agentControlsSpendCurrencyInvalid,
    AgentControlsIssueKind.responseDesignTooLong =>
      l10n.agentControlsResponseDesignTooLong,
    AgentControlsIssueKind.ruleFriendRequired =>
      l10n.agentControlsRuleFriendRequired,
    AgentControlsIssueKind.ruleFriendGroupRequired =>
      l10n.agentControlsRuleFriendGroupRequired,
    AgentControlsIssueKind.generic => l10n.agentControlsIssueGeneric,
  };
}

/// True for failure categories a retry action can resolve.
bool agentControlsIssueIsRetryable(AgentControlsIssue issue) {
  return switch (issue.kind) {
    AgentControlsIssueKind.spendLimitRequired ||
    AgentControlsIssueKind.spendLimitInvalid ||
    AgentControlsIssueKind.spendCurrencyRequired ||
    AgentControlsIssueKind.spendCurrencyInvalid ||
    AgentControlsIssueKind.responseDesignTooLong ||
    AgentControlsIssueKind.ruleFriendRequired ||
    AgentControlsIssueKind.ruleFriendGroupRequired => false,
    AgentControlsIssueKind.offline ||
    AgentControlsIssueKind.awaitingRefresh ||
    AgentControlsIssueKind.reconciliationFailed ||
    AgentControlsIssueKind.network ||
    AgentControlsIssueKind.serviceUnavailable ||
    AgentControlsIssueKind.unexpectedResponse ||
    AgentControlsIssueKind.unauthorized ||
    AgentControlsIssueKind.permissionDenied ||
    AgentControlsIssueKind.notFound ||
    AgentControlsIssueKind.conflict ||
    AgentControlsIssueKind.throttled ||
    AgentControlsIssueKind.busy ||
    AgentControlsIssueKind.generic => true,
  };
}

/// Owner-readable reason a blocked write cannot proceed.
String agentControlsBlockedReason(
  AgentControlsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.agentControlsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.agentControlsRefreshBlockedReason,
    OfflineBlockReason.reconciliationFailed =>
      l10n.agentControlsReconcileFailedBlockedReason,
    null => l10n.agentControlsRefreshBlockedReason,
  };
}

/// Owner-readable label for a policy rule action category.
String agentControlsActionLabel(
  AgentControlsLocalizations l10n,
  PolicyActionCategory category,
) {
  return switch (category) {
    PolicyActionCategory.messaging => l10n.agentControlsActionMessaging,
    PolicyActionCategory.scheduling => l10n.agentControlsActionScheduling,
    PolicyActionCategory.dataSharing => l10n.agentControlsActionDataSharing,
    PolicyActionCategory.purchases => l10n.agentControlsActionPurchases,
  };
}

/// Owner-readable label for a policy rule effect.
String agentControlsEffectLabel(
  AgentControlsLocalizations l10n,
  PolicyEffect effect,
) {
  return switch (effect) {
    PolicyEffect.allow => l10n.agentControlsEffectAllow,
    PolicyEffect.deny => l10n.agentControlsEffectDeny,
    PolicyEffect.approvalRequired => l10n.agentControlsEffectApprovalRequired,
  };
}

/// Owner-readable label for a policy rule scope type.
String agentControlsScopeLabel(
  AgentControlsLocalizations l10n,
  PolicyScopeType scopeType,
) {
  return switch (scopeType) {
    PolicyScopeType.allFriends => l10n.agentControlsScopeAllFriends,
    PolicyScopeType.friend => l10n.agentControlsScopeFriend,
    PolicyScopeType.friendGroup => l10n.agentControlsScopeFriendGroup,
  };
}

/// Owner-readable scope for one policy rule, naming the friend or group when
/// the loaded reads identify it.
String agentControlsRuleScopeDescription(
  AgentControlsLocalizations l10n,
  AgentControlsController controller,
  PolicyRule rule,
) {
  switch (rule.scopeType) {
    case PolicyScopeType.allFriends:
      return l10n.agentControlsScopeAllFriendsDetail;
    case PolicyScopeType.friend:
      final String name =
          controller.friendNameFor(rule.scopeAccountId) ??
          l10n.agentControlsUnknownFriend;
      return l10n.agentControlsScopeFriendNamed(name);
    case PolicyScopeType.friendGroup:
      final String name =
          controller.friendGroupNameFor(rule.scopeFriendGroupId) ??
          l10n.agentControlsUnknownGroup;
      return l10n.agentControlsScopeFriendGroupNamed(name);
  }
}

/// Summary naming one policy rule's action category, scope, and effect.
String agentControlsRuleSummary(
  AgentControlsLocalizations l10n,
  AgentControlsController controller,
  PolicyRule rule,
) {
  return l10n.agentControlsRuleSummary(
    agentControlsActionLabel(l10n, rule.actionCategory),
    agentControlsRuleScopeDescription(l10n, controller, rule),
    agentControlsEffectLabel(l10n, rule.effect),
  );
}

/// Owner-readable success feedback for a confirmed server action.
String agentControlsFeedbackMessage(
  AgentControlsLocalizations l10n,
  AgentControlsFeedback feedback,
) {
  return switch (feedback.kind) {
    AgentControlsFeedbackKind.controlsSaved => l10n.agentControlsControlsSaved,
    AgentControlsFeedbackKind.ruleCreated => l10n.agentControlsRuleCreated,
    AgentControlsFeedbackKind.ruleUpdated => l10n.agentControlsRuleUpdated,
    AgentControlsFeedbackKind.ruleDeleted => l10n.agentControlsRuleDeleted,
  };
}
