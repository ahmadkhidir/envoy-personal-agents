// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'agent_controls_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AgentControlsLocalizationsEn extends AgentControlsLocalizations {
  AgentControlsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get agentControlsTitle => 'Agent Controls';

  @override
  String get agentControlsLoading => 'Loading your agent controls…';

  @override
  String get agentControlsLoadErrorTitle =>
      'We couldn\'t load your agent controls';

  @override
  String get agentControlsRefreshErrorTitle =>
      'We couldn\'t refresh your agent controls';

  @override
  String get agentControlsOfflineTitle => 'You\'re offline';

  @override
  String get agentControlsOfflineMessage =>
      'Showing saved policy rules, spend limit, and response design. Reconnect to make changes.';

  @override
  String get agentControlsOfflineNoCacheMessage =>
      'Reconnect to load your agent controls.';

  @override
  String get agentControlsOfflineBlockedReason =>
      'Saving rules and controls is unavailable until you reconnect.';

  @override
  String get agentControlsRefreshBlockedReason =>
      'Waiting for your latest controls before changes can be saved.';

  @override
  String get agentControlsReconcileFailedBlockedReason =>
      'Your latest controls couldn\'t be refreshed. Try again before saving.';

  @override
  String get agentControlsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get agentControlsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get agentControlsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get agentControlsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get agentControlsIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get agentControlsIssueNotFound => 'That item is no longer available.';

  @override
  String get agentControlsIssueConflict =>
      'That change isn\'t allowed right now.';

  @override
  String get agentControlsIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get agentControlsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get agentControlsIssueOffline => 'Reconnect to continue.';

  @override
  String get agentControlsIssueAwaitingRefresh =>
      'Waiting for your latest controls before this can be saved.';

  @override
  String get agentControlsIssueGeneric =>
      'We couldn\'t complete that. Try again.';

  @override
  String get agentControlsSpendLimitRequired =>
      'Enter a spend limit to pair with this currency.';

  @override
  String get agentControlsSpendLimitInvalid =>
      'Enter a limit of 0 or more with up to two decimal places, like 25.00.';

  @override
  String get agentControlsSpendCurrencyRequired =>
      'Enter a currency to pair with this spend limit.';

  @override
  String get agentControlsSpendCurrencyInvalid =>
      'Use a three-letter currency code, like USD.';

  @override
  String get agentControlsResponseDesignTooLong =>
      'Keep your response design to 2,000 characters or fewer.';

  @override
  String get agentControlsRuleFriendRequired =>
      'Choose a friend for this rule.';

  @override
  String get agentControlsRuleFriendGroupRequired =>
      'Choose a friend group for this rule.';

  @override
  String get agentControlsFormTitle => 'Spend limit and response design';

  @override
  String get agentControlsFormDescription =>
      'Set a per-purchase limit for purchases and how your personal agent responds. Missing permission still denies any action you haven\'t allowed.';

  @override
  String get agentControlsSpendLimitHeading => 'Purchases';

  @override
  String get agentControlsSpendLimitLabel => 'Per-purchase spend limit';

  @override
  String get agentControlsSpendLimitHelper =>
      'Enter an amount in major units, like 25.00. Leave both fields empty to clear the limit.';

  @override
  String get agentControlsSpendCurrencyLabel => 'Currency';

  @override
  String get agentControlsSpendCurrencyHelper =>
      'Three-letter currency code, like USD.';

  @override
  String get agentControlsResponseDesignHeading => 'Response design';

  @override
  String get agentControlsResponseDesignLabel =>
      'How your personal agent responds';

  @override
  String get agentControlsResponseDesignHelper =>
      'Describe the tone and structure you want in replies.';

  @override
  String get agentControlsDisclosureNote =>
      'Envoy disclosure rules still apply. Your personal agent always identifies itself as an agent and marks its messages as AI.';

  @override
  String get agentControlsSaveControlsAction => 'Save controls';

  @override
  String get agentControlsSavingControls => 'Saving controls…';

  @override
  String get agentControlsControlsErrorTitle =>
      'We couldn\'t save your controls';

  @override
  String get agentControlsControlsSaved => 'Controls saved.';

  @override
  String get agentControlsPolicyHeading => 'Policy rules';

  @override
  String get agentControlsPolicyDescription =>
      'Set what your personal agent may do for each action category and scope. When no rule permits an action, your personal agent does not take it.';

  @override
  String get agentControlsAddRuleAction => 'Add rule';

  @override
  String get agentControlsRulesEmptyTitle => 'No policy rules yet';

  @override
  String get agentControlsRulesEmptyMessage =>
      'No rule is saved, so missing permission denies every action. Add a rule to allow, deny, or require approval for a category.';

  @override
  String agentControlsCategoryNoRule(String category) {
    return 'No rule for $category. Missing permission denies this action.';
  }

  @override
  String get agentControlsActionMessaging => 'Messaging';

  @override
  String get agentControlsActionScheduling => 'Scheduling';

  @override
  String get agentControlsActionDataSharing => 'Data sharing';

  @override
  String get agentControlsActionPurchases => 'Purchases';

  @override
  String get agentControlsEffectAllow => 'Allow';

  @override
  String get agentControlsEffectDeny => 'Deny';

  @override
  String get agentControlsEffectApprovalRequired => 'Approval required';

  @override
  String get agentControlsScopeAllFriends => 'All friends';

  @override
  String get agentControlsScopeFriend => 'One friend';

  @override
  String get agentControlsScopeFriendGroup => 'Friend group';

  @override
  String get agentControlsScopeAllFriendsDetail => 'All friends';

  @override
  String agentControlsScopeFriendNamed(String name) {
    return 'Friend: $name';
  }

  @override
  String agentControlsScopeFriendGroupNamed(String name) {
    return 'Group: $name';
  }

  @override
  String get agentControlsUnknownFriend => 'Selected friend';

  @override
  String get agentControlsUnknownGroup => 'Selected friend group';

  @override
  String agentControlsRuleSummary(String action, String scope, String effect) {
    return '$action for $scope: $effect';
  }

  @override
  String agentControlsEditRuleSemantics(String rule) {
    return 'Edit rule: $rule';
  }

  @override
  String agentControlsDeleteRuleSemantics(String rule) {
    return 'Delete rule: $rule';
  }

  @override
  String get agentControlsConflictTitle => 'Policy rules conflict';

  @override
  String agentControlsConflictMessage(String broader, String narrower) {
    return 'Broader rule: $broader\nNarrower rule: $narrower\nThe narrower rule governs until you resolve the conflict.';
  }

  @override
  String get agentControlsCreateRuleTitle => 'Add policy rule';

  @override
  String get agentControlsEditRuleTitle => 'Edit policy rule';

  @override
  String get agentControlsRuleActionLabel => 'Action category';

  @override
  String get agentControlsRuleScopeLabel => 'Scope';

  @override
  String get agentControlsRuleFriendLabel => 'Friend';

  @override
  String get agentControlsRuleFriendHelper =>
      'Choose a friend who has consented to personal agent contact.';

  @override
  String get agentControlsRuleFriendPlaceholder => 'Choose a friend';

  @override
  String get agentControlsRuleFriendGroupLabel => 'Friend group';

  @override
  String get agentControlsRuleFriendGroupHelper =>
      'Choose a friend group you own.';

  @override
  String get agentControlsRuleFriendGroupPlaceholder => 'Choose a friend group';

  @override
  String get agentControlsRuleAllFriendsNote =>
      'Applies to every friend without a narrower rule.';

  @override
  String get agentControlsRuleEffectLabel => 'Effect';

  @override
  String get agentControlsSaveRuleAction => 'Save rule';

  @override
  String get agentControlsSaveRuleAnywayAction => 'Save anyway';

  @override
  String get agentControlsSavingRule => 'Saving rule…';

  @override
  String get agentControlsRuleErrorTitle => 'We couldn\'t save this rule';

  @override
  String get agentControlsRuleCreated => 'Policy rule added.';

  @override
  String get agentControlsRuleUpdated => 'Policy rule updated.';

  @override
  String get agentControlsRuleDeleted => 'Policy rule deleted.';

  @override
  String get agentControlsDeleteRuleTitle => 'Delete this rule?';

  @override
  String agentControlsDeleteRuleMessage(String rule) {
    return 'This removes $rule. Actions it covered fall back to the next matching rule or are denied.';
  }

  @override
  String get agentControlsDeleteRuleConfirm => 'Delete rule';

  @override
  String get agentControlsDeleteErrorTitle => 'We couldn\'t delete that rule';

  @override
  String get agentControlsDeleteRuleError =>
      'We couldn\'t delete that rule. Try again.';

  @override
  String get agentControlsDeleteRuleOfflineReason =>
      'You\'re offline. Reconnect to delete a rule.';

  @override
  String get agentControlsRelatedHeading => 'Related destinations';

  @override
  String get agentControlsOwnerProfileTitle => 'Owner Profile';

  @override
  String get agentControlsOwnerProfileSubtitle =>
      'Availability, preferences, and boundaries your personal agent carries.';

  @override
  String get agentControlsPaymentMethodsTitle => 'Payment Methods';

  @override
  String get agentControlsPaymentMethodsSubtitle =>
      'Purchase funding and the default payment method.';
}
