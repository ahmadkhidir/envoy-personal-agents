import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'agent_controls_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AgentControlsLocalizations
/// returned by `AgentControlsLocalizations.of(context)`.
///
/// Applications need to include `AgentControlsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/agent_controls_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AgentControlsLocalizations.localizationsDelegates,
///   supportedLocales: AgentControlsLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AgentControlsLocalizations.supportedLocales
/// property.
abstract class AgentControlsLocalizations {
  AgentControlsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AgentControlsLocalizations of(BuildContext context) {
    return Localizations.of<AgentControlsLocalizations>(
      context,
      AgentControlsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<AgentControlsLocalizations> delegate =
      _AgentControlsLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @agentControlsTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent Controls'**
  String get agentControlsTitle;

  /// No description provided for @agentControlsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your agent controls…'**
  String get agentControlsLoading;

  /// No description provided for @agentControlsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your agent controls'**
  String get agentControlsLoadErrorTitle;

  /// No description provided for @agentControlsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your agent controls'**
  String get agentControlsRefreshErrorTitle;

  /// No description provided for @agentControlsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get agentControlsOfflineTitle;

  /// No description provided for @agentControlsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing saved policy rules, spend limit, and response design. Reconnect to make changes.'**
  String get agentControlsOfflineMessage;

  /// No description provided for @agentControlsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your agent controls.'**
  String get agentControlsOfflineNoCacheMessage;

  /// No description provided for @agentControlsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Saving rules and controls is unavailable until you reconnect.'**
  String get agentControlsOfflineBlockedReason;

  /// No description provided for @agentControlsRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest controls before changes can be saved.'**
  String get agentControlsRefreshBlockedReason;

  /// No description provided for @agentControlsReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest controls couldn\'t be refreshed. Try again before saving.'**
  String get agentControlsReconcileFailedBlockedReason;

  /// No description provided for @agentControlsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get agentControlsIssueNetwork;

  /// No description provided for @agentControlsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get agentControlsIssueService;

  /// No description provided for @agentControlsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get agentControlsIssueUnexpected;

  /// No description provided for @agentControlsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get agentControlsIssueUnauthorized;

  /// No description provided for @agentControlsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get agentControlsIssuePermission;

  /// No description provided for @agentControlsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That item is no longer available.'**
  String get agentControlsIssueNotFound;

  /// No description provided for @agentControlsIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That change isn\'t allowed right now.'**
  String get agentControlsIssueConflict;

  /// No description provided for @agentControlsIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get agentControlsIssueThrottled;

  /// No description provided for @agentControlsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get agentControlsIssueBusy;

  /// No description provided for @agentControlsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get agentControlsIssueOffline;

  /// No description provided for @agentControlsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest controls before this can be saved.'**
  String get agentControlsIssueAwaitingRefresh;

  /// No description provided for @agentControlsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get agentControlsIssueGeneric;

  /// No description provided for @agentControlsSpendLimitRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a spend limit to pair with this currency.'**
  String get agentControlsSpendLimitRequired;

  /// No description provided for @agentControlsSpendLimitInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a limit of 0 or more with up to two decimal places, like 25.00.'**
  String get agentControlsSpendLimitInvalid;

  /// No description provided for @agentControlsSpendCurrencyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a currency to pair with this spend limit.'**
  String get agentControlsSpendCurrencyRequired;

  /// No description provided for @agentControlsSpendCurrencyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use a three-letter currency code, like USD.'**
  String get agentControlsSpendCurrencyInvalid;

  /// No description provided for @agentControlsResponseDesignTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep your response design to 2,000 characters or fewer.'**
  String get agentControlsResponseDesignTooLong;

  /// No description provided for @agentControlsRuleFriendRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend for this rule.'**
  String get agentControlsRuleFriendRequired;

  /// No description provided for @agentControlsRuleFriendGroupRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend group for this rule.'**
  String get agentControlsRuleFriendGroupRequired;

  /// No description provided for @agentControlsFormTitle.
  ///
  /// In en, this message translates to:
  /// **'Spend limit and response design'**
  String get agentControlsFormTitle;

  /// No description provided for @agentControlsFormDescription.
  ///
  /// In en, this message translates to:
  /// **'Set a per-purchase limit for purchases and how your personal agent responds. Missing permission still denies any action you haven\'t allowed.'**
  String get agentControlsFormDescription;

  /// No description provided for @agentControlsSpendLimitHeading.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get agentControlsSpendLimitHeading;

  /// No description provided for @agentControlsSpendLimitLabel.
  ///
  /// In en, this message translates to:
  /// **'Per-purchase spend limit'**
  String get agentControlsSpendLimitLabel;

  /// No description provided for @agentControlsSpendLimitHelper.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount in major units, like 25.00. Leave both fields empty to clear the limit.'**
  String get agentControlsSpendLimitHelper;

  /// No description provided for @agentControlsSpendCurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get agentControlsSpendCurrencyLabel;

  /// No description provided for @agentControlsSpendCurrencyHelper.
  ///
  /// In en, this message translates to:
  /// **'Three-letter currency code, like USD.'**
  String get agentControlsSpendCurrencyHelper;

  /// No description provided for @agentControlsResponseDesignHeading.
  ///
  /// In en, this message translates to:
  /// **'Response design'**
  String get agentControlsResponseDesignHeading;

  /// No description provided for @agentControlsResponseDesignLabel.
  ///
  /// In en, this message translates to:
  /// **'How your personal agent responds'**
  String get agentControlsResponseDesignLabel;

  /// No description provided for @agentControlsResponseDesignHelper.
  ///
  /// In en, this message translates to:
  /// **'Describe the tone and structure you want in replies.'**
  String get agentControlsResponseDesignHelper;

  /// No description provided for @agentControlsDisclosureNote.
  ///
  /// In en, this message translates to:
  /// **'Envoy disclosure rules still apply. Your personal agent always identifies itself as an agent and marks its messages as AI.'**
  String get agentControlsDisclosureNote;

  /// No description provided for @agentControlsSaveControlsAction.
  ///
  /// In en, this message translates to:
  /// **'Save controls'**
  String get agentControlsSaveControlsAction;

  /// No description provided for @agentControlsSavingControls.
  ///
  /// In en, this message translates to:
  /// **'Saving controls…'**
  String get agentControlsSavingControls;

  /// No description provided for @agentControlsControlsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your controls'**
  String get agentControlsControlsErrorTitle;

  /// No description provided for @agentControlsControlsSaved.
  ///
  /// In en, this message translates to:
  /// **'Controls saved.'**
  String get agentControlsControlsSaved;

  /// No description provided for @agentControlsPolicyHeading.
  ///
  /// In en, this message translates to:
  /// **'Policy rules'**
  String get agentControlsPolicyHeading;

  /// No description provided for @agentControlsPolicyDescription.
  ///
  /// In en, this message translates to:
  /// **'Set what your personal agent may do for each action category and scope. When no rule permits an action, your personal agent does not take it.'**
  String get agentControlsPolicyDescription;

  /// No description provided for @agentControlsAddRuleAction.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get agentControlsAddRuleAction;

  /// No description provided for @agentControlsRulesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No policy rules yet'**
  String get agentControlsRulesEmptyTitle;

  /// No description provided for @agentControlsRulesEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'No rule is saved, so missing permission denies every action. Add a rule to allow, deny, or require approval for a category.'**
  String get agentControlsRulesEmptyMessage;

  /// Deny-by-default statement shown beside an action category with no policy rule.
  ///
  /// In en, this message translates to:
  /// **'No rule for {category}. Missing permission denies this action.'**
  String agentControlsCategoryNoRule(String category);

  /// No description provided for @agentControlsActionMessaging.
  ///
  /// In en, this message translates to:
  /// **'Messaging'**
  String get agentControlsActionMessaging;

  /// No description provided for @agentControlsActionScheduling.
  ///
  /// In en, this message translates to:
  /// **'Scheduling'**
  String get agentControlsActionScheduling;

  /// No description provided for @agentControlsActionDataSharing.
  ///
  /// In en, this message translates to:
  /// **'Data sharing'**
  String get agentControlsActionDataSharing;

  /// No description provided for @agentControlsActionPurchases.
  ///
  /// In en, this message translates to:
  /// **'Purchases'**
  String get agentControlsActionPurchases;

  /// No description provided for @agentControlsEffectAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get agentControlsEffectAllow;

  /// No description provided for @agentControlsEffectDeny.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get agentControlsEffectDeny;

  /// No description provided for @agentControlsEffectApprovalRequired.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get agentControlsEffectApprovalRequired;

  /// No description provided for @agentControlsScopeAllFriends.
  ///
  /// In en, this message translates to:
  /// **'All friends'**
  String get agentControlsScopeAllFriends;

  /// No description provided for @agentControlsScopeFriend.
  ///
  /// In en, this message translates to:
  /// **'One friend'**
  String get agentControlsScopeFriend;

  /// No description provided for @agentControlsScopeFriendGroup.
  ///
  /// In en, this message translates to:
  /// **'Friend group'**
  String get agentControlsScopeFriendGroup;

  /// No description provided for @agentControlsScopeAllFriendsDetail.
  ///
  /// In en, this message translates to:
  /// **'All friends'**
  String get agentControlsScopeAllFriendsDetail;

  /// Rule scope naming one friend.
  ///
  /// In en, this message translates to:
  /// **'Friend: {name}'**
  String agentControlsScopeFriendNamed(String name);

  /// Rule scope naming one friend group.
  ///
  /// In en, this message translates to:
  /// **'Group: {name}'**
  String agentControlsScopeFriendGroupNamed(String name);

  /// No description provided for @agentControlsUnknownFriend.
  ///
  /// In en, this message translates to:
  /// **'Selected friend'**
  String get agentControlsUnknownFriend;

  /// No description provided for @agentControlsUnknownGroup.
  ///
  /// In en, this message translates to:
  /// **'Selected friend group'**
  String get agentControlsUnknownGroup;

  /// One policy rule summary naming its action category, scope, and effect.
  ///
  /// In en, this message translates to:
  /// **'{action} for {scope}: {effect}'**
  String agentControlsRuleSummary(String action, String scope, String effect);

  /// Accessible label for the edit button on one policy rule row.
  ///
  /// In en, this message translates to:
  /// **'Edit rule: {rule}'**
  String agentControlsEditRuleSemantics(String rule);

  /// Accessible label for the delete button on one policy rule row.
  ///
  /// In en, this message translates to:
  /// **'Delete rule: {rule}'**
  String agentControlsDeleteRuleSemantics(String rule);

  /// No description provided for @agentControlsConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Policy rules conflict'**
  String get agentControlsConflictTitle;

  /// Conflict warning naming both overlapping rules and stating that the narrower rule governs until resolved.
  ///
  /// In en, this message translates to:
  /// **'Broader rule: {broader}\nNarrower rule: {narrower}\nThe narrower rule governs until you resolve the conflict.'**
  String agentControlsConflictMessage(String broader, String narrower);

  /// No description provided for @agentControlsCreateRuleTitle.
  ///
  /// In en, this message translates to:
  /// **'Add policy rule'**
  String get agentControlsCreateRuleTitle;

  /// No description provided for @agentControlsEditRuleTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit policy rule'**
  String get agentControlsEditRuleTitle;

  /// No description provided for @agentControlsRuleActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Action category'**
  String get agentControlsRuleActionLabel;

  /// No description provided for @agentControlsRuleScopeLabel.
  ///
  /// In en, this message translates to:
  /// **'Scope'**
  String get agentControlsRuleScopeLabel;

  /// No description provided for @agentControlsRuleFriendLabel.
  ///
  /// In en, this message translates to:
  /// **'Friend'**
  String get agentControlsRuleFriendLabel;

  /// No description provided for @agentControlsRuleFriendHelper.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend who has consented to personal agent contact.'**
  String get agentControlsRuleFriendHelper;

  /// No description provided for @agentControlsRuleFriendPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend'**
  String get agentControlsRuleFriendPlaceholder;

  /// No description provided for @agentControlsRuleFriendGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Friend group'**
  String get agentControlsRuleFriendGroupLabel;

  /// No description provided for @agentControlsRuleFriendGroupHelper.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend group you own.'**
  String get agentControlsRuleFriendGroupHelper;

  /// No description provided for @agentControlsRuleFriendGroupPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Choose a friend group'**
  String get agentControlsRuleFriendGroupPlaceholder;

  /// No description provided for @agentControlsRuleAllFriendsNote.
  ///
  /// In en, this message translates to:
  /// **'Applies to every friend without a narrower rule.'**
  String get agentControlsRuleAllFriendsNote;

  /// No description provided for @agentControlsRuleEffectLabel.
  ///
  /// In en, this message translates to:
  /// **'Effect'**
  String get agentControlsRuleEffectLabel;

  /// No description provided for @agentControlsSaveRuleAction.
  ///
  /// In en, this message translates to:
  /// **'Save rule'**
  String get agentControlsSaveRuleAction;

  /// No description provided for @agentControlsSaveRuleAnywayAction.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get agentControlsSaveRuleAnywayAction;

  /// No description provided for @agentControlsSavingRule.
  ///
  /// In en, this message translates to:
  /// **'Saving rule…'**
  String get agentControlsSavingRule;

  /// No description provided for @agentControlsRuleErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save this rule'**
  String get agentControlsRuleErrorTitle;

  /// No description provided for @agentControlsRuleCreated.
  ///
  /// In en, this message translates to:
  /// **'Policy rule added.'**
  String get agentControlsRuleCreated;

  /// No description provided for @agentControlsRuleUpdated.
  ///
  /// In en, this message translates to:
  /// **'Policy rule updated.'**
  String get agentControlsRuleUpdated;

  /// No description provided for @agentControlsRuleDeleted.
  ///
  /// In en, this message translates to:
  /// **'Policy rule deleted.'**
  String get agentControlsRuleDeleted;

  /// No description provided for @agentControlsDeleteRuleTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this rule?'**
  String get agentControlsDeleteRuleTitle;

  /// Delete policy rule confirmation message naming the rule.
  ///
  /// In en, this message translates to:
  /// **'This removes {rule}. Actions it covered fall back to the next matching rule or are denied.'**
  String agentControlsDeleteRuleMessage(String rule);

  /// No description provided for @agentControlsDeleteRuleConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete rule'**
  String get agentControlsDeleteRuleConfirm;

  /// No description provided for @agentControlsDeleteErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete that rule'**
  String get agentControlsDeleteErrorTitle;

  /// No description provided for @agentControlsDeleteRuleError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete that rule. Try again.'**
  String get agentControlsDeleteRuleError;

  /// No description provided for @agentControlsDeleteRuleOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to delete a rule.'**
  String get agentControlsDeleteRuleOfflineReason;

  /// No description provided for @agentControlsRelatedHeading.
  ///
  /// In en, this message translates to:
  /// **'Related destinations'**
  String get agentControlsRelatedHeading;

  /// No description provided for @agentControlsOwnerProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Owner Profile'**
  String get agentControlsOwnerProfileTitle;

  /// No description provided for @agentControlsOwnerProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Availability, preferences, and boundaries your personal agent carries.'**
  String get agentControlsOwnerProfileSubtitle;

  /// No description provided for @agentControlsPaymentMethodsTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment Methods'**
  String get agentControlsPaymentMethodsTitle;

  /// No description provided for @agentControlsPaymentMethodsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Purchase funding and the default payment method.'**
  String get agentControlsPaymentMethodsSubtitle;
}

class _AgentControlsLocalizationsDelegate
    extends LocalizationsDelegate<AgentControlsLocalizations> {
  const _AgentControlsLocalizationsDelegate();

  @override
  Future<AgentControlsLocalizations> load(Locale locale) {
    return SynchronousFuture<AgentControlsLocalizations>(
      lookupAgentControlsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AgentControlsLocalizationsDelegate old) => false;
}

AgentControlsLocalizations lookupAgentControlsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AgentControlsLocalizationsEn();
  }

  throw FlutterError(
    'AgentControlsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
