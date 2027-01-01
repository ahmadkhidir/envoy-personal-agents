/// State controller for Screen 6 `/agent-controls` Phase 2 slice
/// (`docs/Envoy/screens/06-agent-controls.md`; `FEAT-006`;
/// `C-035`–`C-038`, consuming `C-011`, `C-018`, `C-019`, `C-023`).
///
/// Owns the policy-rule collection by action category, scope, and effect
/// (create, edit, delete, and C-036 conflict validation before saving), the
/// per-purchase spend limit paired with its currency through C-011, and the
/// response design through C-038. Every server-owned change waits for the
/// Core Service response, refreshes affected state, and never confirms
/// optimistically. Offline reads stay read-only from the display cache with
/// every save and reload blocked until reconnect reconciliation completes.
///
/// Connected accounts and Disconnect account confirmation belong to
/// `FEAT-008` and Phase 4 and are intentionally out of this controller.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';

/// Structured failure categories rendered with feature-local copy.
enum AgentControlsIssueKind {
  offline,
  awaitingRefresh,
  reconciliationFailed,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  notFound,
  conflict,
  throttled,
  busy,
  spendLimitRequired,
  spendLimitInvalid,
  spendCurrencyRequired,
  spendCurrencyInvalid,
  responseDesignTooLong,
  ruleFriendRequired,
  ruleFriendGroupRequired,
  generic,
}

/// One failure surfaced inline on Screen 6 or one of its forms.
@immutable
class AgentControlsIssue {
  const AgentControlsIssue(this.kind, {this.retryAfterSeconds});

  final AgentControlsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one owner controls or policy-rule action.
@immutable
class AgentControlsActionResult {
  const AgentControlsActionResult.success()
    : isSuccess = true,
      issue = null,
      requiresConflictConfirmation = false;

  /// C-036 found overlapping rules with different effects; nothing was saved
  /// yet and the owner may confirm saving anyway.
  const AgentControlsActionResult.conflict()
    : isSuccess = false,
      issue = null,
      requiresConflictConfirmation = true;

  const AgentControlsActionResult.failure(this.issue)
    : isSuccess = false,
      requiresConflictConfirmation = false;

  final bool isSuccess;
  final AgentControlsIssue? issue;
  final bool requiresConflictConfirmation;
}

/// Success feedback queued for presentation after the server confirms it.
enum AgentControlsFeedbackKind {
  controlsSaved,
  ruleCreated,
  ruleUpdated,
  ruleDeleted,
}

/// One queued success feedback item.
@immutable
class AgentControlsFeedback {
  const AgentControlsFeedback(this.kind);

  final AgentControlsFeedbackKind kind;
}

/// Drives every Phase 2 Screen 6 state without navigation.
class AgentControlsController extends ChangeNotifier {
  AgentControlsController({
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
  }) : _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling {
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChange,
    );
  }

  static const String _cacheKey = 'agent_controls.controls.v1';
  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');
  static final RegExp _amountPattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;
  Future<void>? _loadInFlight;

  List<PolicyRule> _policyRules = <PolicyRule>[];
  ResponseDesign? _responseDesign;
  AccountView? _account;
  List<FriendGroupView> _friendGroups = <FriendGroupView>[];
  List<FriendshipView> _friendships = <FriendshipView>[];

  bool _hasLoaded = false;
  bool _isInitialLoading = false;
  bool _isRefreshing = false;
  bool _requiresReauth = false;
  AgentControlsIssue? _loadIssue;

  bool _controlsDirty = false;
  String _spendLimitDraft = '';
  String _spendCurrencyDraft = '';
  String _responseDesignDraft = '';
  AgentControlsIssue? _spendLimitFieldIssue;
  AgentControlsIssue? _spendCurrencyFieldIssue;
  AgentControlsIssue? _responseDesignFieldIssue;
  bool _isSavingControls = false;
  AgentControlsIssue? _controlsIssue;
  bool _controlsRetryAvailable = false;

  bool _isRuleEditorOpen = false;
  String? _editingRuleId;
  PolicyActionCategory _ruleActionCategoryDraft =
      PolicyActionCategory.messaging;
  PolicyScopeType _ruleScopeTypeDraft = PolicyScopeType.allFriends;
  String? _ruleScopeAccountIdDraft;
  String? _ruleScopeFriendGroupIdDraft;
  PolicyEffect _ruleEffectDraft = PolicyEffect.allow;
  bool _isSavingRule = false;
  AgentControlsIssue? _ruleIssue;
  Future<AgentControlsActionResult> Function()? _ruleRetry;
  List<PolicyRuleConflict> _ruleConflicts = const <PolicyRuleConflict>[];
  List<PolicyRuleConflict> _policyConflicts = const <PolicyRuleConflict>[];
  bool _awaitingConflictConfirmation = false;

  String? _deletingRuleId;
  String? _deleteErrorRuleId;
  AgentControlsIssue? _deleteIssue;

  final List<AgentControlsFeedback> _feedbackQueue = <AgentControlsFeedback>[];

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get hasLoaded => _hasLoaded;
  bool get isInitialLoading => _isInitialLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoading => _isInitialLoading || _isRefreshing;
  bool get requiresReauth => _requiresReauth;
  AgentControlsIssue? get loadIssue => _loadIssue;

  /// Saved policy rules in server order.
  List<PolicyRule> get policyRules =>
      List<PolicyRule>.unmodifiable(_policyRules);

  /// The owner's saved response design when loaded or cached.
  ResponseDesign? get responseDesign => _responseDesign;

  /// The owner's account projection carrying the spend limit fields.
  AccountView? get account => _account;

  int? get spendLimitMinor => _account?.spendLimitMinor;
  String? get spendCurrency => _account?.spendCurrency;

  /// Friend groups read through C-023 for scope pickers.
  List<FriendGroupView> get friendGroups =>
      List<FriendGroupView>.unmodifiable(_friendGroups);

  /// Active mutual friends who both consented to personal agent contact,
  /// read through C-019 for friend-scoped policy pickers.
  List<AccountSummary> get consentingFriends {
    final String? actingId =
        coreClient.sessionManager.session?.accountSession?.accountId;
    final Map<String, AccountSummary> byId = <String, AccountSummary>{};
    for (final FriendshipView view in _friendships) {
      final Friendship friendship = view.friendship;
      final bool eligibleByConsent =
          friendship.status == FriendshipStatus.active &&
          friendship.accountAConsentStatus == ConsentStatus.consented &&
          friendship.accountBConsentStatus == ConsentStatus.consented;
      if (!eligibleByConsent) {
        continue;
      }
      if (actingId != null &&
          friendship.accountAId != actingId &&
          friendship.accountBId != actingId) {
        continue;
      }
      byId[view.otherAccount.id] = view.otherAccount;
    }
    final List<AccountSummary> friends = byId.values.toList();
    friends.sort(
      (AccountSummary a, AccountSummary b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    return List<AccountSummary>.unmodifiable(friends);
  }

  /// Display name for one friend account when the loaded reads identify it.
  String? friendNameFor(String? accountId) {
    if (accountId == null) {
      return null;
    }
    for (final AccountSummary friend in consentingFriends) {
      if (friend.id == accountId) {
        return friend.displayName;
      }
    }
    return null;
  }

  /// Name for one friend group when the loaded reads identify it.
  String? friendGroupNameFor(String? friendGroupId) {
    if (friendGroupId == null) {
      return null;
    }
    for (final FriendGroupView group in _friendGroups) {
      if (group.friendGroup.id == friendGroupId) {
        return group.friendGroup.name;
      }
    }
    return null;
  }

  /// Rules grouped under one action category.
  List<PolicyRule> rulesForCategory(PolicyActionCategory category) {
    return List<PolicyRule>.unmodifiable(
      _policyRules.where((PolicyRule rule) => rule.actionCategory == category),
    );
  }

  /// One saved rule by id, or null when absent.
  PolicyRule? policyRuleById(String policyRuleId) {
    for (final PolicyRule rule in _policyRules) {
      if (rule.id == policyRuleId) {
        return rule;
      }
    }
    return null;
  }

  String get spendLimitDraft => _spendLimitDraft;
  String get spendCurrencyDraft => _spendCurrencyDraft;
  String get responseDesignDraft => _responseDesignDraft;
  bool get controlsDirty => _controlsDirty;

  AgentControlsIssue? get spendLimitFieldIssue => _spendLimitFieldIssue;
  AgentControlsIssue? get spendCurrencyFieldIssue => _spendCurrencyFieldIssue;
  AgentControlsIssue? get responseDesignFieldIssue => _responseDesignFieldIssue;

  bool get isSavingControls => _isSavingControls;
  AgentControlsIssue? get controlsIssue => _controlsIssue;
  bool get canRetryControls =>
      !_disposed &&
      !isSubmitting &&
      _controlsRetryAvailable &&
      _controlsPreconditionIssue() == null;

  bool get isRuleEditorOpen => _isRuleEditorOpen;
  String? get editingRuleId => _editingRuleId;
  PolicyActionCategory get ruleActionCategoryDraft => _ruleActionCategoryDraft;
  PolicyScopeType get ruleScopeTypeDraft => _ruleScopeTypeDraft;
  String? get ruleScopeAccountIdDraft => _ruleScopeAccountIdDraft;
  String? get ruleScopeFriendGroupIdDraft => _ruleScopeFriendGroupIdDraft;
  PolicyEffect get ruleEffectDraft => _ruleEffectDraft;
  bool get isSavingRule => _isSavingRule;
  AgentControlsIssue? get ruleIssue => _ruleIssue;
  bool get canRetryRule =>
      !_disposed &&
      !isSubmitting &&
      _ruleRetry != null &&
      _rulePreconditionIssue() == null;

  /// Conflicts from the most recent C-036 check of the open candidate rule.
  List<PolicyRuleConflict> get ruleConflicts =>
      List<PolicyRuleConflict>.unmodifiable(_ruleConflicts);

  /// Saved or latest validated conflicts surfaced in the policy rules section.
  List<PolicyRuleConflict> get policyConflicts =>
      List<PolicyRuleConflict>.unmodifiable(_policyConflicts);

  bool get awaitingConflictConfirmation => _awaitingConflictConfirmation;

  String? get deletingRuleId => _deletingRuleId;
  String? get deleteErrorRuleId => _deleteErrorRuleId;
  AgentControlsIssue? get deleteIssue => _deleteIssue;

  /// True while any server-owned write is in flight; every action disables
  /// and duplicate submits are prevented.
  bool get isSubmitting =>
      _isSavingControls || _isSavingRule || _deletingRuleId != null;

  /// Offline policy decision for one write kind.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  bool get canSaveControls =>
      !_disposed && !isSubmitting && _controlsPreconditionIssue() == null;

  bool get canMutateRules =>
      !_disposed && !isSubmitting && _rulePreconditionIssue() == null;

  bool get canRetryLoad => !_disposed && !isLoading && !isOffline;

  // ---------------------------------------------------------------------------
  // Draft setters
  // ---------------------------------------------------------------------------

  void setSpendLimitDraft(String value) {
    if (_spendLimitDraft == value) {
      return;
    }
    _spendLimitDraft = value;
    _controlsDirty = true;
    _spendLimitFieldIssue = null;
    _clearControlsServerIssue();
    _notify();
  }

  void setSpendCurrencyDraft(String value) {
    if (_spendCurrencyDraft == value) {
      return;
    }
    _spendCurrencyDraft = value;
    _controlsDirty = true;
    _spendCurrencyFieldIssue = null;
    _clearControlsServerIssue();
    _notify();
  }

  void setResponseDesignDraft(String value) {
    if (_responseDesignDraft == value) {
      return;
    }
    _responseDesignDraft = value;
    _controlsDirty = true;
    _responseDesignFieldIssue = null;
    _clearControlsServerIssue();
    _notify();
  }

  void _clearControlsServerIssue() {
    _controlsIssue = null;
    _controlsRetryAvailable = false;
  }

  // ---------------------------------------------------------------------------
  // Policy rule editor drafts
  // ---------------------------------------------------------------------------

  void openCreateRule() {
    if (isSubmitting) {
      return;
    }
    _editingRuleId = null;
    _ruleActionCategoryDraft = PolicyActionCategory.messaging;
    _ruleScopeTypeDraft = PolicyScopeType.allFriends;
    _ruleScopeAccountIdDraft = null;
    _ruleScopeFriendGroupIdDraft = null;
    _ruleEffectDraft = PolicyEffect.allow;
    _clearRuleTransient();
    _isRuleEditorOpen = true;
    _notify();
  }

  void openEditRule(PolicyRule rule) {
    if (isSubmitting) {
      return;
    }
    _editingRuleId = rule.id;
    _ruleActionCategoryDraft = rule.actionCategory;
    _ruleScopeTypeDraft = rule.scopeType;
    _ruleScopeAccountIdDraft = rule.scopeAccountId;
    _ruleScopeFriendGroupIdDraft = rule.scopeFriendGroupId;
    _ruleEffectDraft = rule.effect;
    _clearRuleTransient();
    _isRuleEditorOpen = true;
    _notify();
  }

  void closeRuleEditor() {
    if (_isSavingRule) {
      return;
    }
    _isRuleEditorOpen = false;
    _editingRuleId = null;
    _clearRuleTransient();
    _notify();
  }

  void setRuleActionCategory(PolicyActionCategory value) {
    if (_ruleActionCategoryDraft == value) {
      return;
    }
    _ruleActionCategoryDraft = value;
    _clearRuleTransient();
    _notify();
  }

  void setRuleScopeType(PolicyScopeType value) {
    if (_ruleScopeTypeDraft == value) {
      return;
    }
    _ruleScopeTypeDraft = value;
    _ruleScopeAccountIdDraft = null;
    _ruleScopeFriendGroupIdDraft = null;
    _clearRuleTransient();
    _notify();
  }

  void setRuleScopeAccountId(String? value) {
    final String? normalized = value == null || value.isEmpty ? null : value;
    if (_ruleScopeAccountIdDraft == normalized) {
      return;
    }
    _ruleScopeAccountIdDraft = normalized;
    _clearRuleTransient();
    _notify();
  }

  void setRuleScopeFriendGroupId(String? value) {
    final String? normalized = value == null || value.isEmpty ? null : value;
    if (_ruleScopeFriendGroupIdDraft == normalized) {
      return;
    }
    _ruleScopeFriendGroupIdDraft = normalized;
    _clearRuleTransient();
    _notify();
  }

  void setRuleEffect(PolicyEffect value) {
    if (_ruleEffectDraft == value) {
      return;
    }
    _ruleEffectDraft = value;
    _clearRuleTransient();
    _notify();
  }

  void _clearRuleTransient() {
    _ruleIssue = null;
    _ruleRetry = null;
    _ruleConflicts = const <PolicyRuleConflict>[];
    _awaitingConflictConfirmation = false;
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads controls, policy rules, response design, friends, and friend
  /// groups once; safe to call repeatedly.
  Future<void> initialize() => _initializeFuture ??= _runLoad(initial: true);

  /// Reloads live reads (inline retry or reconnect reconciliation), or reads
  /// the display cache while offline.
  Future<void> refresh() {
    final Future<void>? existing = _loadInFlight;
    if (existing != null) {
      return existing;
    }
    return _runLoad(initial: false);
  }

  Future<void> _runLoad({required bool initial}) {
    late final Future<void> future;
    future = _performLoad(initial: initial).whenComplete(() {
      if (identical(_loadInFlight, future)) {
        _loadInFlight = null;
      }
    });
    _loadInFlight = future;
    return future;
  }

  Future<void> _performLoad({required bool initial}) async {
    if (_disposed) {
      return;
    }
    if (initial) {
      _isInitialLoading = true;
    } else {
      _isRefreshing = true;
    }
    _loadIssue = null;
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      if (!_hasLoaded) {
        await _loadCache();
      }
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final List<PolicyRule> rules = await coreClient.listPolicyRules();
      final ResponseDesign design = await coreClient.getResponseDesign();
      final AccountView account = await coreClient.getAccount();
      final List<FriendshipView> friendships = await coreClient.listFriendships(
        view: FriendshipViewFilter.all,
      );
      final List<FriendGroupView> groups = await coreClient.listFriendGroups();
      if (_disposed) {
        return;
      }
      _policyRules = List<PolicyRule>.of(rules);
      _responseDesign = design;
      _account = account;
      _friendships = List<FriendshipView>.of(friendships);
      _friendGroups = List<FriendGroupView>.of(groups);
      _hasLoaded = true;
      _loadIssue = null;
      _requiresReauth = false;
      _reconciliationState = OfflineReconciliationState.ready;
      _syncControlDraftsFromServer();
      await _saveCache();
      if (_disposed) {
        return;
      }
      _notify();
    } on CoreApiException catch (error) {
      _handleLoadFailure(_issueForCore(error));
    } on CoreTransportException {
      _handleLoadFailure(
        const AgentControlsIssue(AgentControlsIssueKind.network),
      );
    } on CoreProtocolException {
      _handleLoadFailure(
        const AgentControlsIssue(AgentControlsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(
        const AgentControlsIssue(AgentControlsIssueKind.generic),
      );
    } finally {
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
    }
  }

  void _handleLoadFailure(AgentControlsIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
    _requiresReauth = issue.kind == AgentControlsIssueKind.unauthorized;
    _reconciliationState = OfflineReconciliationState.failed;
  }

  void _onConnectivityChange(ConnectionStatus status) {
    if (_disposed) {
      return;
    }
    final bool changed = _connection != status;
    _connection = status;
    if (status == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    if (changed) {
      unawaited(refresh());
    }
  }

  void _syncControlDraftsFromServer() {
    if (_controlsDirty) {
      return;
    }
    final AccountView? account = _account;
    if (account != null) {
      _spendLimitDraft = account.spendLimitMinor == null
          ? ''
          : _formatMinor(account.spendLimitMinor!);
      _spendCurrencyDraft = account.spendCurrency ?? '';
    }
    final ResponseDesign? design = _responseDesign;
    if (design != null) {
      _responseDesignDraft = design.instructionText;
    }
    _spendLimitFieldIssue = null;
    _spendCurrencyFieldIssue = null;
    _responseDesignFieldIssue = null;
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      _hasLoaded = false;
      return;
    }
    OfflineCacheEntry? entry;
    try {
      entry = await cache.readReadView(_cacheKey);
    } catch (_) {
      entry = null;
    }
    if (_disposed) {
      return;
    }
    if (entry == null) {
      _hasLoaded = false;
      return;
    }
    try {
      final Object? rawRules = entry.payload['policyRules'];
      final Object? rawDesign = entry.payload['responseDesign'];
      final Object? rawAccount = entry.payload['account'];
      final Object? rawGroups = entry.payload['friendGroups'];
      final Object? rawFriendships = entry.payload['friendships'];
      if (rawRules is! List ||
          rawDesign is! Map ||
          rawAccount is! Map ||
          rawGroups is! List ||
          rawFriendships is! List) {
        throw const FormatException('Incomplete Agent Controls cache.');
      }
      final List<PolicyRule> rules = <PolicyRule>[
        for (final Object? item in rawRules)
          PolicyRule.fromJson(item, contractId: 'C-035'),
      ];
      final ResponseDesign design = ResponseDesign.fromJson(
        rawDesign,
        contractId: 'C-038',
      );
      final AccountView account = AccountView.fromJson(
        rawAccount,
        contractId: 'C-011',
      );
      final List<FriendGroupView> groups = <FriendGroupView>[
        for (final Object? item in rawGroups)
          FriendGroupView.fromJson(item, contractId: 'C-023'),
      ];
      final List<FriendshipView> friendships = <FriendshipView>[
        for (final Object? item in rawFriendships)
          FriendshipView.fromJson(item, contractId: 'C-019'),
      ];
      if (_disposed) {
        return;
      }
      _policyRules = rules;
      _responseDesign = design;
      _account = account;
      _friendGroups = groups;
      _friendships = friendships;
      _hasLoaded = true;
      _loadIssue = null;
      _requiresReauth = false;
      _syncControlDraftsFromServer();
    } catch (_) {
      await _removeCache();
      _hasLoaded = false;
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    final AccountView? account = _account;
    final ResponseDesign? design = _responseDesign;
    if (cache == null || account == null || design == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          'policyRules': _policyRules
              .map((PolicyRule value) => value.toJson())
              .toList(growable: false),
          'responseDesign': design.toJson(),
          'account': account.toJson(),
          'friendGroups': _friendGroups
              .map((FriendGroupView value) => value.toJson())
              .toList(growable: false),
          'friendships': _friendships
              .map((FriendshipView value) => value.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks a server read.
    }
  }

  Future<void> _removeCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.remove(_cacheKey);
    } catch (_) {
      // Cache cleanup is best effort; state is already cleared in memory.
    }
  }

  // ---------------------------------------------------------------------------
  // Spend limit and response design (C-011, C-038)
  // ---------------------------------------------------------------------------

  /// Saves the paired spend limit and currency (C-011) together with the
  /// response design instruction text (C-038). Validation and offline
  /// preconditions run before any request; failures keep every unsaved edit.
  Future<AgentControlsActionResult> saveControls() async {
    if (_disposed) {
      return _failure(AgentControlsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failControls(
        const AgentControlsIssue(AgentControlsIssueKind.busy),
      );
    }
    final AgentControlsIssue? blocked = _controlsPreconditionIssue();
    if (blocked != null) {
      return _failControls(blocked, retryAvailable: false);
    }
    final AgentControlsIssue? validation = _validateControls();
    if (validation != null) {
      _controlsIssue = null;
      _controlsRetryAvailable = false;
      _notify();
      return AgentControlsActionResult.failure(validation);
    }
    final String limitText = _spendLimitDraft.trim();
    final String currencyText = _spendCurrencyDraft.trim().toUpperCase();
    final int? minor = limitText.isEmpty ? null : _parseMinorAmount(limitText);
    final AccountSettingsUpdate accountUpdate = limitText.isEmpty
        ? const AccountSettingsUpdate(clearSpendLimit: true)
        : AccountSettingsUpdate(
            spendLimitMinor: minor,
            spendCurrency: currencyText,
          );
    _isSavingControls = true;
    _controlsIssue = null;
    _controlsRetryAvailable = false;
    _notify();
    try {
      final AccountView updatedAccount = await coreClient.updateAccount(
        accountUpdate,
      );
      final ResponseDesign updatedDesign = await coreClient
          .updateResponseDesign(
            ResponseDesignUpdateRequest(instructionText: _responseDesignDraft),
          );
      if (_disposed) {
        return _failure(AgentControlsIssueKind.generic);
      }
      _account = updatedAccount;
      _responseDesign = updatedDesign;
      _controlsDirty = false;
      _syncControlDraftsFromServer();
      await _saveCache();
      _feedbackQueue.add(
        const AgentControlsFeedback(AgentControlsFeedbackKind.controlsSaved),
      );
      return const AgentControlsActionResult.success();
    } on CoreApiException catch (error) {
      return _failControls(_issueForCore(error));
    } on CoreTransportException {
      return _failControls(
        const AgentControlsIssue(AgentControlsIssueKind.network),
      );
    } on CoreProtocolException {
      return _failControls(
        const AgentControlsIssue(AgentControlsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return _failControls(
        const AgentControlsIssue(AgentControlsIssueKind.generic),
      );
    } finally {
      _isSavingControls = false;
      _notify();
    }
  }

  /// Retries the failed controls save with the preserved unsaved edits.
  Future<AgentControlsActionResult> retrySaveControls() => saveControls();

  AgentControlsActionResult _failControls(
    AgentControlsIssue issue, {
    bool retryAvailable = true,
  }) {
    _controlsIssue = issue;
    _controlsRetryAvailable = retryAvailable;
    _notify();
    return AgentControlsActionResult.failure(issue);
  }

  AgentControlsIssue? _validateControls() {
    _spendLimitFieldIssue = null;
    _spendCurrencyFieldIssue = null;
    _responseDesignFieldIssue = null;
    final String limitText = _spendLimitDraft.trim();
    final String currencyText = _spendCurrencyDraft.trim().toUpperCase();
    AgentControlsIssue? first;
    if (limitText.isNotEmpty || currencyText.isNotEmpty) {
      if (limitText.isEmpty) {
        _spendLimitFieldIssue = const AgentControlsIssue(
          AgentControlsIssueKind.spendLimitRequired,
        );
        first ??= _spendLimitFieldIssue;
      } else if (_parseMinorAmount(limitText) == null) {
        _spendLimitFieldIssue = const AgentControlsIssue(
          AgentControlsIssueKind.spendLimitInvalid,
        );
        first ??= _spendLimitFieldIssue;
      }
      if (currencyText.isEmpty) {
        _spendCurrencyFieldIssue = const AgentControlsIssue(
          AgentControlsIssueKind.spendCurrencyRequired,
        );
        first ??= _spendCurrencyFieldIssue;
      } else if (!_currencyPattern.hasMatch(currencyText)) {
        _spendCurrencyFieldIssue = const AgentControlsIssue(
          AgentControlsIssueKind.spendCurrencyInvalid,
        );
        first ??= _spendCurrencyFieldIssue;
      }
    }
    if (_responseDesignDraft.length > 2000) {
      _responseDesignFieldIssue = const AgentControlsIssue(
        AgentControlsIssueKind.responseDesignTooLong,
      );
      first ??= _responseDesignFieldIssue;
    }
    return first;
  }

  AgentControlsIssue? _controlsPreconditionIssue() {
    final OfflineWriteDecision accountDecision = _offlinePolicy.check(
      kind: OfflineActionKind.accountMutation,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
    if (!accountDecision.isAllowed) {
      return _issueForDecision(accountDecision);
    }
    final OfflineWriteDecision designDecision = _offlinePolicy.check(
      kind: OfflineActionKind.responseDesignMutation,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
    if (!designDecision.isAllowed) {
      return _issueForDecision(designDecision);
    }
    return null;
  }

  static String _formatMinor(int minor) {
    final int whole = minor ~/ 100;
    final int cents = minor % 100;
    return '$whole.${cents.toString().padLeft(2, '0')}';
  }

  static int? _parseMinorAmount(String raw) {
    final Match? match = _amountPattern.firstMatch(raw);
    if (match == null) {
      return null;
    }
    final String? wholeText = match.group(1);
    final String fractionText = match.group(2) ?? '';
    final int? whole = wholeText == null ? null : int.tryParse(wholeText);
    if (whole == null) {
      return null;
    }
    final int cents = int.parse(fractionText.padRight(2, '0'));
    const int safestWhole = 90071992547409;
    if (whole > safestWhole) {
      return null;
    }
    return whole * 100 + cents;
  }

  // ---------------------------------------------------------------------------
  // Policy rules (C-035, C-036, C-037)
  // ---------------------------------------------------------------------------

  /// Checks the candidate rule through C-036 and saves it through C-035 or
  /// C-037 when there is no overlapping conflict. A conflict returns
  /// [AgentControlsActionResult.requiresConflictConfirmation] without saving
  /// and names the broader and narrower rules for the warning.
  Future<AgentControlsActionResult> submitRule() {
    return _saveRuleFlow(validateFirst: true);
  }

  /// Saves a candidate rule after the owner acknowledges the conflict warning
  /// (`FEAT-006`; C-035 does not block storage). The narrower rule still
  /// governs until resolved.
  Future<AgentControlsActionResult> confirmConflictedRule() async {
    if (!_awaitingConflictConfirmation || _ruleConflicts.isEmpty) {
      return const AgentControlsActionResult.failure(
        AgentControlsIssue(AgentControlsIssueKind.conflict),
      );
    }
    return _saveRuleFlow(validateFirst: false);
  }

  /// Retries the failed rule validation or save while keeping the previous
  /// server-projected rule unchanged.
  Future<AgentControlsActionResult> retryRuleSave() {
    final Future<AgentControlsActionResult> Function()? retry = _ruleRetry;
    if (retry == null) {
      return Future<AgentControlsActionResult>.value(
        const AgentControlsActionResult.failure(
          AgentControlsIssue(AgentControlsIssueKind.generic),
        ),
      );
    }
    return retry();
  }

  Future<AgentControlsActionResult> _saveRuleFlow({
    required bool validateFirst,
  }) async {
    if (_disposed) {
      return _failure(AgentControlsIssueKind.generic);
    }
    if (!_isRuleEditorOpen) {
      return _failure(AgentControlsIssueKind.generic);
    }
    if (isSubmitting) {
      _ruleIssue = const AgentControlsIssue(AgentControlsIssueKind.busy);
      _notify();
      return const AgentControlsActionResult.failure(
        AgentControlsIssue(AgentControlsIssueKind.busy),
      );
    }
    final AgentControlsIssue? blocked = _rulePreconditionIssue();
    if (blocked != null) {
      _ruleIssue = blocked;
      _ruleRetry = null;
      _notify();
      return AgentControlsActionResult.failure(blocked);
    }
    final AgentControlsIssue? validation = _validateRuleDraft();
    if (validation != null) {
      _ruleIssue = validation;
      _ruleRetry = null;
      _notify();
      return AgentControlsActionResult.failure(validation);
    }
    _isSavingRule = true;
    _ruleIssue = null;
    _ruleRetry = null;
    if (validateFirst) {
      _ruleConflicts = const <PolicyRuleConflict>[];
      _awaitingConflictConfirmation = false;
    }
    _notify();
    bool validated = !validateFirst;
    try {
      if (validateFirst) {
        final PolicyRuleValidationResult result = await coreClient
            .validatePolicyRule(_validationRequest());
        if (_disposed) {
          return _failure(AgentControlsIssueKind.generic);
        }
        if (result.conflicts.isNotEmpty) {
          _ruleConflicts = List<PolicyRuleConflict>.unmodifiable(
            result.conflicts,
          );
          _awaitingConflictConfirmation = true;
          _notify();
          return const AgentControlsActionResult.conflict();
        }
        _ruleConflicts = const <PolicyRuleConflict>[];
        validated = true;
      }
      final PolicyRule saved = await _persistRuleRequest();
      if (_disposed) {
        return _failure(AgentControlsIssueKind.generic);
      }
      final bool wasEdit = _editingRuleId != null;
      _upsertRule(saved);
      if (_ruleConflicts.isNotEmpty) {
        _replaceConflictsForRule(saved.id, _ruleConflicts);
      } else {
        _removeConflictsForRule(saved.id);
      }
      await _saveCache();
      _feedbackQueue.add(
        AgentControlsFeedback(
          wasEdit
              ? AgentControlsFeedbackKind.ruleUpdated
              : AgentControlsFeedbackKind.ruleCreated,
        ),
      );
      _isRuleEditorOpen = false;
      _editingRuleId = null;
      _ruleIssue = null;
      _ruleRetry = null;
      _ruleConflicts = const <PolicyRuleConflict>[];
      _awaitingConflictConfirmation = false;
      return const AgentControlsActionResult.success();
    } on CoreApiException catch (error) {
      return _failRule(
        _issueForCore(error),
        retry: validated ? _retryPersistedRule : submitRule,
      );
    } on CoreTransportException {
      return _failRule(
        const AgentControlsIssue(AgentControlsIssueKind.network),
        retry: validated ? _retryPersistedRule : submitRule,
      );
    } on CoreProtocolException {
      return _failRule(
        const AgentControlsIssue(AgentControlsIssueKind.unexpectedResponse),
        retry: validated ? _retryPersistedRule : submitRule,
      );
    } catch (_) {
      return _failRule(
        const AgentControlsIssue(AgentControlsIssueKind.generic),
        retry: validated ? _retryPersistedRule : submitRule,
      );
    } finally {
      _isSavingRule = false;
      _notify();
    }
  }

  Future<AgentControlsActionResult> _retryPersistedRule() {
    return _saveRuleFlow(validateFirst: false);
  }

  AgentControlsActionResult _failRule(
    AgentControlsIssue issue, {
    required Future<AgentControlsActionResult> Function() retry,
  }) {
    _ruleIssue = issue;
    _ruleRetry = retry;
    _notify();
    return AgentControlsActionResult.failure(issue);
  }

  AgentControlsIssue? _validateRuleDraft() {
    switch (_ruleScopeTypeDraft) {
      case PolicyScopeType.friend:
        if (_ruleScopeAccountIdDraft == null ||
            _ruleScopeAccountIdDraft!.isEmpty) {
          return const AgentControlsIssue(
            AgentControlsIssueKind.ruleFriendRequired,
          );
        }
      case PolicyScopeType.friendGroup:
        if (_ruleScopeFriendGroupIdDraft == null ||
            _ruleScopeFriendGroupIdDraft!.isEmpty) {
          return const AgentControlsIssue(
            AgentControlsIssueKind.ruleFriendGroupRequired,
          );
        }
      case PolicyScopeType.allFriends:
        break;
    }
    return null;
  }

  PolicyRuleValidationRequest _validationRequest() {
    return PolicyRuleValidationRequest(
      policyRuleId: _editingRuleId,
      actionCategory: _ruleActionCategoryDraft,
      scopeType: _ruleScopeTypeDraft,
      scopeAccountId: _ruleScopeTypeDraft == PolicyScopeType.friend
          ? _ruleScopeAccountIdDraft
          : null,
      scopeFriendGroupId: _ruleScopeTypeDraft == PolicyScopeType.friendGroup
          ? _ruleScopeFriendGroupIdDraft
          : null,
      effect: _ruleEffectDraft,
    );
  }

  Future<PolicyRule> _persistRuleRequest() {
    final String? editingId = _editingRuleId;
    final String? accountId = _ruleScopeTypeDraft == PolicyScopeType.friend
        ? _ruleScopeAccountIdDraft
        : null;
    final String? groupId = _ruleScopeTypeDraft == PolicyScopeType.friendGroup
        ? _ruleScopeFriendGroupIdDraft
        : null;
    if (editingId == null) {
      return coreClient.createPolicyRule(
        PolicyRuleCreateRequest(
          actionCategory: _ruleActionCategoryDraft,
          scopeType: _ruleScopeTypeDraft,
          scopeAccountId: accountId,
          scopeFriendGroupId: groupId,
          effect: _ruleEffectDraft,
        ),
      );
    }
    return coreClient.updatePolicyRule(
      editingId,
      PolicyRuleUpdateRequest(
        actionCategory: _ruleActionCategoryDraft,
        scopeType: _ruleScopeTypeDraft,
        scopeAccountId: accountId,
        scopeFriendGroupId: groupId,
        effect: _ruleEffectDraft,
      ),
    );
  }

  void _upsertRule(PolicyRule rule) {
    final int index = _policyRules.indexWhere(
      (PolicyRule existing) => existing.id == rule.id,
    );
    if (index >= 0) {
      _policyRules[index] = rule;
    } else {
      _policyRules.add(rule);
    }
  }

  void _replaceConflictsForRule(
    String ruleId,
    List<PolicyRuleConflict> conflicts,
  ) {
    _policyConflicts = List<PolicyRuleConflict>.unmodifiable(
      <PolicyRuleConflict>[
        ..._policyConflicts.where(
          (PolicyRuleConflict pair) => !_conflictInvolves(pair, ruleId),
        ),
        ...conflicts,
      ],
    );
  }

  void _removeConflictsForRule(String ruleId) {
    _policyConflicts = List<PolicyRuleConflict>.unmodifiable(
      _policyConflicts.where(
        (PolicyRuleConflict pair) => !_conflictInvolves(pair, ruleId),
      ),
    );
  }

  bool _conflictInvolves(PolicyRuleConflict pair, String ruleId) {
    return pair.broaderRule.id == ruleId || pair.narrowerRule.id == ruleId;
  }

  /// Deletes one rule through C-037; the previous rule stays in place on
  /// failure so a retry can complete the same deletion.
  Future<AgentControlsActionResult> deletePolicyRule(
    String policyRuleId,
  ) async {
    if (_disposed) {
      return _failure(AgentControlsIssueKind.generic);
    }
    if (isSubmitting) {
      _deleteIssue = const AgentControlsIssue(AgentControlsIssueKind.busy);
      _deleteErrorRuleId = policyRuleId;
      _notify();
      return const AgentControlsActionResult.failure(
        AgentControlsIssue(AgentControlsIssueKind.busy),
      );
    }
    final AgentControlsIssue? blocked = _rulePreconditionIssue();
    if (blocked != null) {
      _deleteIssue = blocked;
      _deleteErrorRuleId = policyRuleId;
      _notify();
      return AgentControlsActionResult.failure(blocked);
    }
    if (policyRuleById(policyRuleId) == null) {
      const AgentControlsIssue missing = AgentControlsIssue(
        AgentControlsIssueKind.notFound,
      );
      _deleteIssue = missing;
      _deleteErrorRuleId = policyRuleId;
      _notify();
      return const AgentControlsActionResult.failure(missing);
    }
    _deletingRuleId = policyRuleId;
    _deleteIssue = null;
    _deleteErrorRuleId = null;
    _notify();
    try {
      await coreClient.deletePolicyRule(policyRuleId);
      if (_disposed) {
        return _failure(AgentControlsIssueKind.generic);
      }
      _policyRules.removeWhere((PolicyRule rule) => rule.id == policyRuleId);
      _removeConflictsForRule(policyRuleId);
      if (_editingRuleId == policyRuleId) {
        _isRuleEditorOpen = false;
        _editingRuleId = null;
        _clearRuleTransient();
      }
      await _saveCache();
      _feedbackQueue.add(
        const AgentControlsFeedback(AgentControlsFeedbackKind.ruleDeleted),
      );
      return const AgentControlsActionResult.success();
    } on CoreApiException catch (error) {
      return _failDelete(_issueForCore(error), policyRuleId);
    } on CoreTransportException {
      return _failDelete(
        const AgentControlsIssue(AgentControlsIssueKind.network),
        policyRuleId,
      );
    } on CoreProtocolException {
      return _failDelete(
        const AgentControlsIssue(AgentControlsIssueKind.unexpectedResponse),
        policyRuleId,
      );
    } catch (_) {
      return _failDelete(
        const AgentControlsIssue(AgentControlsIssueKind.generic),
        policyRuleId,
      );
    } finally {
      _deletingRuleId = null;
      _notify();
    }
  }

  /// Retries the failed rule deletion while the rule stays unchanged.
  Future<AgentControlsActionResult> retryDeleteRule() {
    final String? id = _deleteErrorRuleId;
    if (id == null) {
      return Future<AgentControlsActionResult>.value(
        const AgentControlsActionResult.failure(
          AgentControlsIssue(AgentControlsIssueKind.generic),
        ),
      );
    }
    return deletePolicyRule(id);
  }

  AgentControlsActionResult _failDelete(
    AgentControlsIssue issue,
    String policyRuleId,
  ) {
    _deleteIssue = issue;
    _deleteErrorRuleId = policyRuleId;
    _notify();
    return AgentControlsActionResult.failure(issue);
  }

  // ---------------------------------------------------------------------------
  // Feedback queue
  // ---------------------------------------------------------------------------

  /// Consumes one queued feedback item, or null when none is pending.
  AgentControlsFeedback? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  AgentControlsIssue? _rulePreconditionIssue() {
    final OfflineWriteDecision decision = _offlinePolicy.check(
      kind: OfflineActionKind.policyRuleMutation,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
    if (!decision.isAllowed) {
      return _issueForDecision(decision);
    }
    return null;
  }

  AgentControlsActionResult _failure(AgentControlsIssueKind kind) {
    return AgentControlsActionResult.failure(AgentControlsIssue(kind));
  }

  AgentControlsIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      _requiresReauth = true;
      return const AgentControlsIssue(AgentControlsIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const AgentControlsIssue(AgentControlsIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const AgentControlsIssue(AgentControlsIssueKind.notFound);
    }
    if (error.isConflict) {
      return const AgentControlsIssue(AgentControlsIssueKind.conflict);
    }
    if (error.isThrottled) {
      return AgentControlsIssue(
        AgentControlsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isRetryable) {
      return const AgentControlsIssue(
        AgentControlsIssueKind.serviceUnavailable,
      );
    }
    if (error.isUnprocessable) {
      return const AgentControlsIssue(AgentControlsIssueKind.conflict);
    }
    return const AgentControlsIssue(AgentControlsIssueKind.generic);
  }

  AgentControlsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const AgentControlsIssue(
        AgentControlsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const AgentControlsIssue(
        AgentControlsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const AgentControlsIssue(
        AgentControlsIssueKind.reconciliationFailed,
      ),
      null => const AgentControlsIssue(AgentControlsIssueKind.generic),
    };
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_connectivitySubscription?.cancel());
    _connectivitySubscription = null;
    super.dispose();
  }
}
