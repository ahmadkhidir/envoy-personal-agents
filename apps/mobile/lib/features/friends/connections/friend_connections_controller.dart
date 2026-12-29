/// State controller for Screen 4 `/friends` Phase 1 slice
/// (`docs/Envoy/screens/04-friend-connections.md`; `FEAT-002`, `FEAT-011`).
///
/// Owns friendship list tabs, exact-email invitations, per-owner consent
/// responses, pending invitation actions, safety controls, and friend group
/// management. Every server exchange uses the typed Core Service client
/// (`C-019`–`C-024`, `C-054`) so no server-owned consent is ever confirmed
/// optimistically; failures leave state unchanged and expose an inline retry.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';

/// Per-screen configuration for the Friend Connections controller.
typedef FriendConnectionsControllerConfig = ({
  ScopedPolicyRuleLoader? scopedPolicyLoader,
});

final friendConnectionsControllerConfigProvider =
    Provider<FriendConnectionsControllerConfig>((ref) {
      return (scopedPolicyLoader: null);
    });

final friendConnectionsControllerProvider =
    NotifierProvider<FriendConnectionsController, int>(
      FriendConnectionsController.new,
    );

/// Friendship list tabs from Screen 4 (`docs/Envoy/screens.md`).
enum FriendConnectionsTab { all, received, sent }

/// Result of one owner action. Failures are presented inline with retry and
/// never mutate the server-owned friendship or group state.
class FriendActionResult {
  const FriendActionResult.success(this.message) : isSuccess = true;

  const FriendActionResult.failure(this.message) : isSuccess = false;

  final bool isSuccess;
  final String message;
}

/// Failure surfaced through the shared destructive confirmation callback.
class FriendActionFailure implements Exception {
  const FriendActionFailure(this.message);

  final String message;

  @override
  String toString() => 'FriendActionFailure: $message';
}

/// One policy rule scoped to a friend group, named before group deletion
/// (`FEAT-006`; C-024). Phase 1 friend-groups can carry these through the
/// scoped loader seam until the Phase 2 owner-controls contract (`C-035`) is
/// wired into the mobile client.
class ScopedPolicyRule {
  const ScopedPolicyRule({
    required this.id,
    required this.actionCategory,
    required this.effect,
  });

  final String id;

  /// Wire action category (`messaging`, `scheduling`, `dataSharing`,
  /// `purchases`).
  final String actionCategory;

  /// Wire effect (`allow`, `deny`, `approvalRequired`).
  final String effect;

  String get actionLabel => switch (actionCategory) {
    'messaging' => 'Messaging',
    'scheduling' => 'Scheduling',
    'dataSharing' => 'Data sharing',
    'purchases' => 'Purchases',
    _ => actionCategory,
  };

  String get effectLabel => switch (effect) {
    'allow' => 'Allow',
    'deny' => 'Deny',
    'approvalRequired' => 'Approval required',
    _ => effect,
  };

  String get description => '$actionLabel — $effectLabel';
}

/// Reads policy rules scoped to one friend group before deletion.
typedef ScopedPolicyRuleLoader = Future<List<ScopedPolicyRule>> Function(
  String friendGroupId,
);

/// Choice shown in the Report and block sheet; `noReason` files the report
/// with no `reasonCode` (`FEAT-011` edge case).
enum ReportReasonChoice {
  noReason,
  impersonation,
  unwantedContact,
  harmfulContent,
  spam,
  other;

  SafetyReportReason? get reasonCode => switch (this) {
    ReportReasonChoice.noReason => null,
    ReportReasonChoice.impersonation => SafetyReportReason.impersonation,
    ReportReasonChoice.unwantedContact => SafetyReportReason.unwantedContact,
    ReportReasonChoice.harmfulContent => SafetyReportReason.harmfulContent,
    ReportReasonChoice.spam => SafetyReportReason.spam,
    ReportReasonChoice.other => SafetyReportReason.other,
  };
}

/// Which consent decision is selected in a received invitation's radio group.
enum ConsentChoice { consent, decline, withdraw }

/// Drives every Phase 1 Screen 4 state without navigation.
class FriendConnectionsController extends EnvoyNotifier {
  static const String _cacheKey = 'friends.connections.v1';
  static const String _connectionMessage =
      "Couldn't connect to Envoy. Check your connection and try again.";
  static const String _unexpectedResponseMessage =
      'Envoy returned an unexpected response. Try again.';
  static const String _genericErrorMessage =
      "We couldn't complete that. Try again.";

  late final CoreServiceClient coreClient;
  late final OfflineCache? offlineCache;
  late final ScopedPolicyRuleLoader? scopedPolicyLoader;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  late ConnectionStatus _connection;
  late OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    final FriendConnectionsControllerConfig config = ref.watch(
      friendConnectionsControllerConfigProvider,
    );
    coreClient = ref.watch(coreServiceClientProvider);
    offlineCache = ref.watch(offlineCacheProvider);
    scopedPolicyLoader = config.scopedPolicyLoader;
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    _connection = connectivity.current;
    _reconciliationState =
        connectivity.current == ConnectionStatus.offline
        ? OfflineReconciliationState.offline
        : OfflineReconciliationState.reconciling;
    _connectivitySubscription = connectivity.changes.listen(
      _onConnectivityChanged,
    );
    ref.onDispose(() {
      _disposed = true;
      markDisposed();
      unawaited(_connectivitySubscription?.cancel());
    });
    return revision;
  }

  List<FriendshipView> _allFriendships = <FriendshipView>[];
  List<FriendGroupView> _friendGroups = <FriendGroupView>[];
  final Map<String, String> _rememberedInviteEmails = <String, String>{};
  final Map<String, ConsentChoice> _consentSelections =
      <String, ConsentChoice>{};
  final Set<String> _busyFriendIds = <String>{};
  final Set<String> _busyGroupIds = <String>{};

  FriendConnectionsTab _selectedTab = FriendConnectionsTab.all;
  bool _isInitialLoading = true;
  bool _hasLoaded = false;
  bool _isReconciling = false;
  bool _requiresReauth = false;
  String? _loadError;

  bool _isInviteComposerOpen = false;
  bool _isInviting = false;
  String _inviteEmail = '';
  String? _inviteError;
  bool _inviteRetryAvailable = false;

  String? _inlineError;
  Future<void> Function()? _inlineRetry;
  final List<String> _feedbackQueue = <String>[];

  String? _editingGroupId;
  bool _isGroupComposerOpen = false;
  bool _isSavingGroup = false;
  String _groupNameDraft = '';
  final Set<String> _selectedMemberIds = <String>{};
  String? _groupNameError;
  String? _groupError;
  bool _groupRetryAvailable = false;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  FriendConnectionsTab get selectedTab => _selectedTab;
  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isReconciling => _isReconciling;
  bool get isInitialLoading => _isInitialLoading;
  bool get hasLoaded => _hasLoaded;
  bool get requiresReauth => _requiresReauth;
  String? get loadError => _loadError;
  String? get inlineError => _inlineError;
  bool get canRetryInlineError => _inlineRetry != null;

  bool get isInviteComposerOpen => _isInviteComposerOpen;
  bool get isInviting => _isInviting;
  String get inviteEmail => _inviteEmail;
  String? get inviteError => _inviteError;
  bool get inviteRetryAvailable => _inviteRetryAvailable;

  bool get isGroupComposerOpen => _isGroupComposerOpen;
  bool get isSavingGroup => _isSavingGroup;
  String? get editingGroupId => _editingGroupId;
  String get groupNameDraft => _groupNameDraft;
  String? get groupNameError => _groupNameError;
  String? get groupError => _groupError;
  bool get groupRetryAvailable => _groupRetryAvailable;
  Set<String> get selectedMemberIds =>
      Set<String>.unmodifiable(_selectedMemberIds);

  /// The acting owner's account id when the session carries it.
  String? get actingAccountId =>
      coreClient.sessionManager.session?.accountSession?.accountId;

  /// All loaded friendships in server order.
  List<FriendshipView> get allFriendships =>
      List<FriendshipView>.unmodifiable(_allFriendships);

  /// Friend groups owned by the acting owner.
  List<FriendGroupView> get friendGroups =>
      List<FriendGroupView>.unmodifiable(_friendGroups);

  /// Count of sent invitations still waiting for the other owner's consent.
  int get sentPendingCount => _allFriendships
      .where((FriendshipView view) => _matchesSentPending(view))
      .length;

  /// Friendships visible under the selected tab.
  List<FriendshipView> get visibleFriendships {
    return List<FriendshipView>.unmodifiable(
      _allFriendships.where((FriendshipView view) => _matchesTab(view)),
    );
  }

  /// Active mutual friends who both consented to personal agent contact.
  ///
  /// These are the only accounts eligible to be added to a friend group
  /// (`FEAT-002`, `C-023`).
  List<AccountSummary> get consentingFriends {
    final Map<String, AccountSummary> byId = <String, AccountSummary>{};
    for (final FriendshipView view in _allFriendships) {
      if (view.friendship.status == FriendshipStatus.active &&
          _ownConsent(view) == ConsentStatus.consented &&
          _otherConsent(view) == ConsentStatus.consented) {
        byId[view.otherAccount.id] = view.otherAccount;
      }
    }
    final List<AccountSummary> friends = byId.values.toList();
    friends.sort(
      (AccountSummary a, AccountSummary b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    return List<AccountSummary>.unmodifiable(friends);
  }

  /// The consent selection currently staged for one received invitation.
  ConsentChoice? consentChoiceFor(String friendshipId) =>
      _consentSelections[friendshipId];

  bool isFriendBusy(String friendshipId) =>
      _busyFriendIds.contains(friendshipId);

  bool isGroupBusy(String friendGroupId) =>
      _busyGroupIds.contains(friendGroupId);

  /// Email used earlier in this session to invite the friendship, if known.
  String? rememberedInviteEmail(String friendshipId) =>
      _rememberedInviteEmails[friendshipId];

  FriendshipView? friendshipById(String friendshipId) {
    for (final FriendshipView view in _allFriendships) {
      if (view.friendship.id == friendshipId) {
        return view;
      }
    }
    return null;
  }

  String? _actingIsA(FriendshipView view) {
    final String? id = actingAccountId;
    if (id == null) {
      return null;
    }
    if (view.friendship.accountAId == id) {
      return 'a';
    }
    if (view.friendship.accountBId == id) {
      return 'b';
    }
    return null;
  }

  /// The acting owner's consent state for [view].
  ConsentStatus ownConsent(FriendshipView view) => _ownConsent(view);

  ConsentStatus _ownConsent(FriendshipView view) {
    final Friendship friendship = view.friendship;
    final String? side = _actingIsA(view);
    if (side == 'a') {
      return friendship.accountAConsentStatus;
    }
    if (side == 'b') {
      return friendship.accountBConsentStatus;
    }
    if (friendship.status == FriendshipStatus.pending) {
      return view.direction == FriendshipDirection.received
          ? ConsentStatus.pending
          : ConsentStatus.consented;
    }
    if (friendship.status == FriendshipStatus.active) {
      return ConsentStatus.consented;
    }
    return friendship.accountAConsentStatus;
  }

  /// The other owner's consent state for [view].
  ConsentStatus otherConsent(FriendshipView view) => _otherConsent(view);

  ConsentStatus _otherConsent(FriendshipView view) {
    final Friendship friendship = view.friendship;
    final String? side = _actingIsA(view);
    if (side == 'a') {
      return friendship.accountBConsentStatus;
    }
    if (side == 'b') {
      return friendship.accountAConsentStatus;
    }
    if (friendship.status == FriendshipStatus.pending) {
      return view.direction == FriendshipDirection.received
          ? ConsentStatus.consented
          : ConsentStatus.pending;
    }
    if (friendship.status == FriendshipStatus.active) {
      return ConsentStatus.consented;
    }
    return friendship.accountBConsentStatus;
  }

  /// Whether the acting owner recorded the block on [view].
  bool blockedByActingOwner(FriendshipView view) {
    final String? blockedBy = view.friendship.blockedByAccountId;
    if (blockedBy == null) {
      return false;
    }
    if (blockedBy == view.otherAccount.id) {
      return false;
    }
    final String? id = actingAccountId;
    if (id != null) {
      return blockedBy == id;
    }
    return true;
  }

  bool isReceivedPending(FriendshipView view) {
    return view.friendship.status == FriendshipStatus.pending &&
        view.direction == FriendshipDirection.received &&
        _ownConsent(view) == ConsentStatus.pending &&
        _otherConsent(view) == ConsentStatus.consented;
  }

  bool isSentPending(FriendshipView view) => _matchesSentPending(view);

  bool _matchesSentPending(FriendshipView view) {
    return view.friendship.status == FriendshipStatus.pending &&
        _ownConsent(view) == ConsentStatus.consented &&
        _otherConsent(view) == ConsentStatus.pending;
  }

  bool _matchesTab(FriendshipView view) {
    switch (_selectedTab) {
      case FriendConnectionsTab.all:
        return true;
      case FriendConnectionsTab.received:
        return isReceivedPending(view);
      case FriendConnectionsTab.sent:
        return _matchesSentPending(view);
    }
  }

  /// Whether a server-owned write of [kind] may be sent right now.
  bool canWrite(OfflineActionKind kind) {
    return _offlinePolicy
        .check(
          kind: kind,
          connection: _connection,
          reconciliation: _reconciliationState,
        )
        .isAllowed;
  }

  /// Owner-readable reason a write is blocked, or null when allowed.
  String? writeBlockReason(OfflineActionKind kind) {
    return _offlinePolicy
        .check(
          kind: kind,
          connection: _connection,
          reconciliation: _reconciliationState,
        )
        .reason;
  }

  /// Whether the friend list is visible with cached or loaded content.
  bool get canShowContent => _hasLoaded;

  /// Consumes one queued snackbar message, or null when none is pending.
  String? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads friendships and friend groups once; safe to call repeatedly.
  Future<void> initialize() {
    return _initializeFuture ??= _load(initial: true);
  }

  /// Reloads from the Core Service (pull-to-refresh or inline retry).
  Future<void> refresh() {
    if (_isReconciling) {
      return Future<void>.value();
    }
    return _load(initial: false);
  }

  Future<void> _load({required bool initial}) async {
    if (_disposed) {
      return;
    }
    if (initial) {
      _isInitialLoading = true;
      notifyChanged();
    }
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _isInitialLoading = false;
      _isReconciling = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _isReconciling = true;
    _notify();
    try {
      final List<FriendshipView> friendships = await coreClient.listFriendships(
        view: FriendshipViewFilter.all,
      );
      final List<FriendGroupView> groups = await coreClient.listFriendGroups();
      if (_disposed) {
        return;
      }
      _allFriendships = List<FriendshipView>.of(friendships);
      _friendGroups = List<FriendGroupView>.of(groups);
      _hasLoaded = true;
      _loadError = null;
      _requiresReauth = false;
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
      if (_disposed) {
        return;
      }
      _notify();
    } on CoreApiException catch (error) {
      _handleLoadError(_describeCoreError(error));
    } on CoreTransportException {
      _handleLoadError(_connectionMessage);
    } on CoreProtocolException {
      _handleLoadError(_unexpectedResponseMessage);
    } catch (_) {
      _handleLoadError(_genericErrorMessage);
    } finally {
      _isInitialLoading = false;
      _isReconciling = false;
      _notify();
    }
  }

  void _handleLoadError(String message) {
    if (_disposed) {
      return;
    }
    _loadError = message;
    _reconciliationState = OfflineReconciliationState.failed;
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      _hasLoaded = false;
      return;
    }
    final OfflineCacheEntry? entry = await cache.readReadView(_cacheKey);
    if (entry == null) {
      _hasLoaded = false;
      return;
    }
    final List<FriendshipView> friendships = <FriendshipView>[];
    final List<FriendGroupView> groups = <FriendGroupView>[];
    try {
      final Object? rawFriendships = entry.payload['friendships'];
      final Object? rawGroups = entry.payload['friendGroups'];
      if (rawFriendships is List) {
        for (final Object? item in rawFriendships) {
          friendships.add(FriendshipView.fromJson(item));
        }
      }
      if (rawGroups is List) {
        for (final Object? item in rawGroups) {
          groups.add(FriendGroupView.fromJson(item));
        }
      }
    } on ContractValidationException {
      _hasLoaded = false;
      return;
    }
    _allFriendships = friendships;
    _friendGroups = groups;
    _hasLoaded = true;
    _loadError = null;
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          'friendships': _allFriendships
              .map((FriendshipView view) => view.toJson())
              .toList(growable: false),
          'friendGroups': _friendGroups
              .map((FriendGroupView view) => view.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks a server read.
    }
  }

  void _onConnectivityChanged(ConnectionStatus status) {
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
    if (changed || _reconciliationState != OfflineReconciliationState.ready) {
      unawaited(refresh());
    } else {
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Tabs and invite composer
  // ---------------------------------------------------------------------------

  void selectTab(FriendConnectionsTab tab) {
    if (_selectedTab == tab) {
      return;
    }
    _selectedTab = tab;
    _notify();
  }

  void setInviteComposerOpen(bool open) {
    if (_isInviteComposerOpen == open) {
      return;
    }
    _isInviteComposerOpen = open;
    if (!open) {
      _inviteError = null;
      _inviteRetryAvailable = false;
    }
    _notify();
  }

  void updateInviteEmail(String value) {
    if (_inviteEmail == value) {
      return;
    }
    _inviteEmail = value;
    _inviteError = null;
    _inviteRetryAvailable = false;
    _notify();
  }

  /// Invites the exact email through `C-019` (`FEAT-002`).
  ///
  /// A 404 creates no friendship and leaves the inline error with retry. A
  /// repeated invite returns the existing state and reports whether the friend
  /// is already active or still pending.
  Future<FriendActionResult> submitInvite() async {
    if (_isInviting) {
      return const FriendActionResult.failure(
        'Please wait for the current invite to finish.',
      );
    }
    final String email = _inviteEmail.trim();
    if (email.isEmpty) {
      _inviteError = "Enter your friend's email address.";
      _inviteRetryAvailable = false;
      _notify();
      return FriendActionResult.failure(_inviteError!);
    }
    if (!contractEmailPattern.hasMatch(email)) {
      _inviteError = 'Enter a valid email address.';
      _inviteRetryAvailable = false;
      _notify();
      return FriendActionResult.failure(_inviteError!);
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      _inviteError = decision.reason ?? _connectionMessage;
      _inviteRetryAvailable = false;
      _notify();
      return FriendActionResult.failure(_inviteError!);
    }
    _isInviting = true;
    _inviteError = null;
    _inviteRetryAvailable = false;
    _notify();
    try {
      final FriendshipView view = await coreClient.inviteFriend(
        FriendInviteRequest(email: email),
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      final bool previouslyKnown = _allFriendships.any(
        (FriendshipView item) => item.friendship.id == view.friendship.id,
      );
      _upsertFriendship(view);
      _rememberedInviteEmails[view.friendship.id] = email;
      _inviteEmail = '';
      _isInviteComposerOpen = false;
      _inviteError = null;
      _inviteRetryAvailable = false;
      await _saveCache();
      final String message;
      if (view.friendship.status == FriendshipStatus.active) {
        message =
            "You're already connected with ${view.otherAccount.displayName}.";
      } else if (previouslyKnown) {
        message = 'Invitation resent to ${view.otherAccount.displayName}.';
      } else {
        message =
            'Invitation sent to ${view.otherAccount.displayName}. They need '
            'to consent before personal agents can connect.';
      }
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = error.isNotFound
          ? 'No account uses that email address. Check the spelling and try '
                'again.'
          : _describeCoreError(error);
      _inviteError = message;
      _inviteRetryAvailable = true;
      _notify();
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _inviteError = _connectionMessage;
      _inviteRetryAvailable = true;
      _notify();
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _inviteError = _unexpectedResponseMessage;
      _inviteRetryAvailable = true;
      _notify();
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _inviteError = _genericErrorMessage;
      _inviteRetryAvailable = true;
      _notify();
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _isInviting = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Consent and friendship actions
  // ---------------------------------------------------------------------------

  /// Stages the selected consent decision for one received invitation.
  void selectConsentChoice(String friendshipId, ConsentChoice choice) {
    if (_consentSelections[friendshipId] == choice) {
      return;
    }
    _consentSelections[friendshipId] = choice;
    _notify();
  }

  /// Records only the acting owner's consent decision through `C-020`.
  Future<FriendActionResult> respondToConsent(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final ConsentChoice? choice = _consentSelections[friendshipId];
    if (choice == null) {
      return const FriendActionResult.failure(
        'Choose accept, decline, or withdraw first.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.consent,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
    }
    return _respondToConsentInternal(friendshipId, choice);
  }

  Future<FriendActionResult> _respondToConsentInternal(
    String friendshipId,
    ConsentChoice choice,
  ) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipConsentDecision wireDecision = switch (choice) {
        ConsentChoice.consent => FriendshipConsentDecision.consent,
        ConsentChoice.decline => FriendshipConsentDecision.decline,
        ConsentChoice.withdraw => FriendshipConsentDecision.withdraw,
      };
      final FriendshipView view = await coreClient.respondToFriendshipConsent(
        friendshipId,
        FriendshipConsentRequest(decision: wireDecision),
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      final String name = view.otherAccount.displayName;
      final String message = switch (choice) {
        ConsentChoice.consent =>
          view.friendship.status == FriendshipStatus.active
              ? 'You and $name both consented. Personal agents can connect.'
              : 'Consent recorded. $name still needs to consent before '
                    'personal agents can connect.',
        ConsentChoice.decline => 'Invitation from $name declined.',
        ConsentChoice.withdraw =>
          'Consent withdrawn. Personal agent contact with $name is stopped.',
      };
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(
        message,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Cancels a pending sent invitation through `C-021`.
  Future<FriendActionResult> cancelInvitation(String friendshipId) {
    return _removeOrCancel(
      friendshipId,
      kind: OfflineActionKind.ordinaryServerMutation,
      successMessage: (String name) => 'Invitation for $name canceled.',
    );
  }

  /// Removes an active friend through `C-021`; server contact stops at once.
  Future<FriendActionResult> removeFriend(String friendshipId) {
    return _removeOrCancel(
      friendshipId,
      kind: OfflineActionKind.safetyMutation,
      successMessage: (String name) =>
          'Removed $name. Personal agent contact is stopped.',
    );
  }

  Future<FriendActionResult> _removeOrCancel(
    String friendshipId, {
    required OfflineActionKind kind,
    required String Function(String name) successMessage,
  }) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(kind);
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          successMessage: successMessage,
        ),
      );
    }
    return _removeOrCancelInternal(
      friendshipId,
      kind: kind,
      successMessage: successMessage,
    );
  }

  Future<FriendActionResult> _removeOrCancelInternal(
    String friendshipId, {
    required OfflineActionKind kind,
    required String Function(String name) successMessage,
  }) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipView view = await coreClient.cancelOrRemoveFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      final String message = successMessage(view.otherAccount.displayName);
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(
        message,
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          successMessage: successMessage,
        ),
      );
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          successMessage: successMessage,
        ),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          successMessage: successMessage,
        ),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          successMessage: successMessage,
        ),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Resends a pending invitation through `C-019` using the exact email.
  Future<FriendActionResult> resendInvitation(
    String friendshipId,
    String email,
  ) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final String address = email.trim();
    if (address.isEmpty) {
      return const FriendActionResult.failure(
        "Enter the friend's exact email address.",
      );
    }
    if (!contractEmailPattern.hasMatch(address)) {
      return const FriendActionResult.failure('Enter a valid email address.');
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _resendInvitationInternal(friendshipId, address),
      );
    }
    return _resendInvitationInternal(friendshipId, address);
  }

  Future<FriendActionResult> _resendInvitationInternal(
    String friendshipId,
    String address,
  ) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipView view = await coreClient.inviteFriend(
        FriendInviteRequest(email: address),
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      _rememberedInviteEmails[view.friendship.id] = address;
      _rememberedInviteEmails[friendshipId] = address;
      await _saveCache();
      final String message = view.friendship.status == FriendshipStatus.active
          ? "You're already connected with ${view.otherAccount.displayName}."
          : 'Invitation resent to ${view.otherAccount.displayName}.';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = error.isNotFound
          ? 'No account uses that email address. Check the spelling and try '
                'again.'
          : _describeCoreError(error);
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Blocks personal agent contact with another owner through `C-022`.
  Future<FriendActionResult> blockFriendship(String friendshipId) {
    return _blockUnlessBlocked(friendshipId);
  }

  Future<FriendActionResult> _blockUnlessBlocked(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _blockInternal(friendshipId),
      );
    }
    return _blockInternal(friendshipId);
  }

  Future<FriendActionResult> _blockInternal(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipView view = await coreClient.blockFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      await _saveCache();
      final String message =
          'Blocked ${view.otherAccount.displayName}. Personal agent contact '
          'is stopped.';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(message, retry: () => _blockInternal(friendshipId));
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _blockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _blockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _blockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Clears the acting owner's block through `C-022`; both owners must consent
  /// again before contact is eligible.
  Future<FriendActionResult> unblockFriendship(String friendshipId) {
    return _unblockInternal(friendshipId);
  }

  Future<FriendActionResult> _unblockInternal(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _unblockInternal(friendshipId),
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipView view = await coreClient.unblockFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      await _saveCache();
      final String message =
          'Unblocked ${view.otherAccount.displayName}. Both of you need to '
          'consent again before personal agents can connect.';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(message, retry: () => _unblockInternal(friendshipId));
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _unblockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _unblockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _unblockInternal(friendshipId),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Withdraws the acting owner's consent through `C-020`.
  Future<FriendActionResult> withdrawConsent(String friendshipId) {
    return _withdrawInternal(friendshipId);
  }

  Future<FriendActionResult> _withdrawInternal(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.consent,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () => _withdrawInternal(friendshipId),
      );
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineError();
    _notify();
    try {
      final FriendshipView view = await coreClient.respondToFriendshipConsent(
        friendshipId,
        const FriendshipConsentRequest(
          decision: FriendshipConsentDecision.withdraw,
        ),
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      final String message =
          'Consent withdrawn. Personal agent contact with '
          '${view.otherAccount.displayName} is stopped.';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(message, retry: () => _withdrawInternal(friendshipId));
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _withdrawInternal(friendshipId),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _withdrawInternal(friendshipId),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _withdrawInternal(friendshipId),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Files a safety report against a friendship through `C-054` (`FEAT-011`).
  Future<FriendActionResult> submitSafetyReport(
    FriendshipView view, {
    required ReportReasonChoice reason,
    String? description,
  }) async {
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return _failWithInlineError(
        decision.reason ?? _connectionMessage,
        retry: () =>
            submitSafetyReport(view, reason: reason, description: description),
      );
    }
    final String? trimmedDescription = description?.trim();
    if (trimmedDescription != null && trimmedDescription.length > 2000) {
      return const FriendActionResult.failure(
        'Keep details to 2,000 characters or fewer.',
      );
    }
    _clearInlineError();
    try {
      await coreClient.createSafetyReport(
        SafetyReportRequest(
          reportedAccountId: view.otherAccount.id,
          reportedFriendshipId: view.friendship.id,
          reasonCode: reason.reasonCode,
          descriptionText:
              trimmedDescription == null || trimmedDescription.isEmpty
              ? null
              : trimmedDescription,
        ),
      );
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      const String message =
          "Report submitted. Envoy's safety team will review it.";
      _enqueueFeedback(message);
      _notify();
      return const FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(
        message,
        retry: () async {
          await submitSafetyReport(
            view,
            reason: reason,
            description: description,
          );
        },
      );
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () async {
          await submitSafetyReport(
            view,
            reason: reason,
            description: description,
          );
        },
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () async {
          await submitSafetyReport(
            view,
            reason: reason,
            description: description,
          );
        },
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () async {
          await submitSafetyReport(
            view,
            reason: reason,
            description: description,
          );
        },
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    }
  }

  // ---------------------------------------------------------------------------
  // Friend groups
  // ---------------------------------------------------------------------------

  void startCreateGroup() {
    _editingGroupId = null;
    _isGroupComposerOpen = true;
    _groupNameDraft = '';
    _selectedMemberIds.clear();
    _groupNameError = null;
    _groupError = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void startEditGroup(FriendGroupView group) {
    _editingGroupId = group.friendGroup.id;
    _isGroupComposerOpen = true;
    _groupNameDraft = group.friendGroup.name;
    final Set<String> activeFriendIds = consentingFriends
        .map((AccountSummary friend) => friend.id)
        .toSet();
    _selectedMemberIds
      ..clear()
      ..addAll(
        group.members
            .map(
              (FriendGroupMemberView member) =>
                  member.membership.memberAccountId,
            )
            .where(activeFriendIds.contains),
      );
    _groupNameError = null;
    _groupError = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void closeGroupComposer() {
    if (_isSavingGroup) {
      return;
    }
    _isGroupComposerOpen = false;
    _editingGroupId = null;
    _groupNameError = null;
    _groupError = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void updateGroupName(String value) {
    if (_groupNameDraft == value) {
      return;
    }
    _groupNameDraft = value;
    _groupNameError = null;
    _groupError = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void toggleGroupMember(String accountId, bool selected) {
    if (selected) {
      _selectedMemberIds.add(accountId);
    } else {
      _selectedMemberIds.remove(accountId);
    }
    _groupError = null;
    _groupRetryAvailable = false;
    _notify();
  }

  /// Creates (`C-023`) or updates (`C-024`) the edited friend group.
  Future<FriendActionResult> saveGroup() async {
    if (_isSavingGroup) {
      return const FriendActionResult.failure(
        'Please wait for the current save to finish.',
      );
    }
    final String name = _groupNameDraft.trim();
    if (name.isEmpty) {
      _groupNameError = 'Enter a group name.';
      _notify();
      return const FriendActionResult.failure('Enter a group name.');
    }
    if (name.length > 50) {
      _groupNameError = 'Group names must be 50 characters or fewer.';
      _notify();
      return const FriendActionResult.failure(
        'Group names must be 50 characters or fewer.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      _groupError = decision.reason ?? _connectionMessage;
      _groupRetryAvailable = true;
      _notify();
      return FriendActionResult.failure(_groupError!);
    }
    return _saveGroupInternal(name);
  }

  Future<FriendActionResult> _saveGroupInternal(String name) async {
    if (_isSavingGroup) {
      return const FriendActionResult.failure(
        'Please wait for the current save to finish.',
      );
    }
    _isSavingGroup = true;
    _groupNameError = null;
    _groupError = null;
    _groupRetryAvailable = false;
    _clearInlineError();
    _notify();
    final String? editingId = _editingGroupId;
    final List<String> memberIds = _selectedMemberIds.toList()..sort();
    try {
      final FriendGroupView view;
      if (editingId == null) {
        view = await coreClient.createFriendGroup(
          FriendGroupCreateRequest(name: name, memberAccountIds: memberIds),
        );
      } else {
        view = await coreClient.updateFriendGroup(
          editingId,
          FriendGroupUpdateRequest(name: name, memberAccountIds: memberIds),
        );
      }
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _upsertFriendGroup(view);
      await _saveCache();
      _isGroupComposerOpen = false;
      _editingGroupId = null;
      _groupNameDraft = '';
      _selectedMemberIds.clear();
      final String message = 'Saved friend group "${view.friendGroup.name}".';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _groupError = message;
      _groupRetryAvailable = true;
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _groupError = _connectionMessage;
      _groupRetryAvailable = true;
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _groupError = _unexpectedResponseMessage;
      _groupRetryAvailable = true;
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _groupError = _genericErrorMessage;
      _groupRetryAvailable = true;
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _isSavingGroup = false;
      _notify();
    }
  }

  /// Loads the policy rules scoped to [friendGroupId] for deletion confirmation.
  ///
  /// Returns null and exposes an inline retry when the scoped rule read fails.
  Future<List<ScopedPolicyRule>?> loadScopedPolicyRules(
    String friendGroupId,
  ) async {
    final ScopedPolicyRuleLoader? loader = scopedPolicyLoader;
    if (loader == null) {
      return const <ScopedPolicyRule>[];
    }
    try {
      return await loader(friendGroupId);
    } catch (error) {
      _setInlineError(
        _describeCoreError(error),
        retry: () async {
          await loadScopedPolicyRules(friendGroupId);
        },
      );
      _notify();
      return null;
    }
  }

  /// Deletes one friend group through `C-024`; server deletes memberships and
  /// scoped policy rules atomically.
  Future<FriendActionResult> deleteFriendGroup(String friendGroupId) async {
    if (_busyGroupIds.contains(friendGroupId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    final OfflineWriteDecision decision = _writeDecision(
      OfflineActionKind.confirmation,
    );
    if (!decision.isAllowed) {
      final String message = decision.reason ?? _connectionMessage;
      _setInlineError(
        message,
        retry: () => _deleteFriendGroupInternal(friendGroupId),
      );
      return FriendActionResult.failure(message);
    }
    return _deleteFriendGroupInternal(friendGroupId);
  }

  Future<FriendActionResult> _deleteFriendGroupInternal(
    String friendGroupId,
  ) async {
    if (_busyGroupIds.contains(friendGroupId)) {
      return const FriendActionResult.failure(
        'Please wait for the current action to finish.',
      );
    }
    String groupName = 'friend group';
    for (final FriendGroupView group in _friendGroups) {
      if (group.friendGroup.id == friendGroupId) {
        groupName = group.friendGroup.name;
        break;
      }
    }
    _busyGroupIds.add(friendGroupId);
    _clearInlineError();
    _notify();
    try {
      await coreClient.deleteFriendGroup(friendGroupId);
      if (_disposed) {
        return const FriendActionResult.failure('The screen closed.');
      }
      _friendGroups.removeWhere(
        (FriendGroupView group) => group.friendGroup.id == friendGroupId,
      );
      if (_editingGroupId == friendGroupId) {
        _editingGroupId = null;
        _isGroupComposerOpen = false;
      }
      await _saveCache();
      final String message = 'Deleted friend group "$groupName".';
      _enqueueFeedback(message);
      _notify();
      return FriendActionResult.success(message);
    } on CoreApiException catch (error) {
      final String message = _describeCoreError(error);
      _setInlineError(
        message,
        retry: () => _deleteFriendGroupInternal(friendGroupId),
      );
      return FriendActionResult.failure(message);
    } on CoreTransportException {
      _setInlineError(
        _connectionMessage,
        retry: () => _deleteFriendGroupInternal(friendGroupId),
      );
      return const FriendActionResult.failure(_connectionMessage);
    } on CoreProtocolException {
      _setInlineError(
        _unexpectedResponseMessage,
        retry: () => _deleteFriendGroupInternal(friendGroupId),
      );
      return const FriendActionResult.failure(_unexpectedResponseMessage);
    } catch (_) {
      _setInlineError(
        _genericErrorMessage,
        retry: () => _deleteFriendGroupInternal(friendGroupId),
      );
      return const FriendActionResult.failure(_genericErrorMessage);
    } finally {
      _busyGroupIds.remove(friendGroupId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  OfflineWriteDecision _writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  FriendActionResult _failWithInlineError(
    String message, {
    required Future<FriendActionResult> Function() retry,
  }) {
    _setInlineError(
      message,
      retry: () async {
        await retry();
      },
    );
    _notify();
    return FriendActionResult.failure(message);
  }

  void _setInlineError(String message, {Future<void> Function()? retry}) {
    _inlineError = message;
    _inlineRetry = retry;
  }

  void _clearInlineError() {
    _inlineError = null;
    _inlineRetry = null;
  }

  /// Retries the failed inline action once.
  Future<void> retryInlineAction() async {
    final Future<void> Function()? retry = _inlineRetry;
    if (retry == null) {
      return;
    }
    _clearInlineError();
    _notify();
    await retry();
  }

  void clearInlineError() {
    if (_inlineError == null && _inlineRetry == null) {
      return;
    }
    _clearInlineError();
    _notify();
  }

  void _enqueueFeedback(String message) {
    _feedbackQueue.add(message);
  }

  void _upsertFriendship(FriendshipView view) {
    final int index = _allFriendships.indexWhere(
      (FriendshipView item) => item.friendship.id == view.friendship.id,
    );
    if (index >= 0) {
      _allFriendships[index] = view;
    } else {
      _allFriendships.insert(0, view);
    }
  }

  void _upsertFriendGroup(FriendGroupView view) {
    final int index = _friendGroups.indexWhere(
      (FriendGroupView item) => item.friendGroup.id == view.friendGroup.id,
    );
    if (index >= 0) {
      _friendGroups[index] = view;
    } else {
      _friendGroups.add(view);
    }
  }

  String _describeCoreError(Object error) {
    if (error is FriendActionFailure) {
      return error.message;
    }
    if (error is CoreApiException) {
      if (error.isUnauthorized) {
        _requiresReauth = true;
        return 'Your session ended. Sign in again to continue.';
      }
      if (error.isForbidden) {
        return error.message.isEmpty
            ? "You don't have permission to make that change."
            : error.message;
      }
      if (error.isConflict || error.isUnprocessable) {
        return error.message.isEmpty
            ? "That change isn't allowed right now."
            : error.message;
      }
      if (error.isNotFound) {
        return error.message.isEmpty
            ? 'That connection is no longer available.'
            : error.message;
      }
      if (error.isThrottled) {
        return 'Too many requests. Wait a moment and try again.';
      }
      if (error.isServerError || error.statusCode == 408) {
        return 'Envoy is having trouble right now. Try again in a moment.';
      }
      return error.message.isEmpty ? _genericErrorMessage : error.message;
    }
    if (error is CoreTransportException) {
      return _connectionMessage;
    }
    if (error is CoreProtocolException) {
      return _unexpectedResponseMessage;
    }
    return _genericErrorMessage;
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }
}
