/// State controller for Screen 4 `/friends` Phase 1 slice
/// (`docs/Envoy/screens/04-friend-connections.md`; `FEAT-002`, `FEAT-011`;
/// `C-019`–`C-024`, `C-054`).
///
/// Owns the friendship list tabs, exact-email invitations, per-owner consent
/// responses, pending invitation actions, safety controls, and friend group
/// management. Every server exchange uses the typed Core Service client so no
/// server-owned consent, block, or group state is confirmed optimistically;
/// failures leave the last server-projected state unchanged and expose an
/// inline retry or an overlay error.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';

/// Friendship list tabs from Screen 4 (`docs/Envoy/screens.md`).
enum FriendConnectionsTab { all, received, sent }

/// Structured failure categories rendered with feature-local copy.
enum FriendsIssueKind {
  offline,
  awaitingRefresh,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  emailNotFound,
  notFound,
  conflict,
  throttled,
  invalidEmailRequired,
  invalidEmailFormat,
  invalidGroupNameRequired,
  invalidGroupNameTooLong,
  descriptionTooLong,
  busy,
  noConsentChoice,
  generic,
}

/// One failure surfaced inline or inside an overlay.
@immutable
class FriendsIssue {
  const FriendsIssue(this.kind, {this.retryAfterSeconds});

  final FriendsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one owner action. Failures never mutate server-owned state.
@immutable
class FriendActionResult {
  const FriendActionResult.success() : isSuccess = true, issue = null;

  const FriendActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final FriendsIssue? issue;
}

/// Success feedback queued for presentation after the server confirms it.
enum FriendsFeedbackKind {
  invitationSent,
  invitationResent,
  alreadyConnected,
  consentRecorded,
  bothConsented,
  invitationDeclined,
  consentWithdrawn,
  invitationCanceled,
  friendRemoved,
  blocked,
  unblocked,
  reportSubmitted,
  groupSaved,
  groupDeleted,
}

/// One queued success feedback item naming the affected owner or group.
@immutable
class FriendsFeedback {
  const FriendsFeedback(this.kind, {this.name});

  final FriendsFeedbackKind kind;
  final String? name;
}

/// One policy rule scoped to a friend group, named before group deletion
/// (`FEAT-006`; C-024). Phase 1 friend groups can carry these through the
/// scoped loader seam until the owner-controls contract is wired into the
/// mobile client.
@immutable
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

/// Which consent decision is selected for one received invitation.
enum ConsentChoice {
  consent,
  decline,
  withdraw;

  FriendshipConsentDecision get decision => switch (this) {
    ConsentChoice.consent => FriendshipConsentDecision.consent,
    ConsentChoice.decline => FriendshipConsentDecision.decline,
    ConsentChoice.withdraw => FriendshipConsentDecision.withdraw,
  };
}

/// Drives every Phase 1 Screen 4 state without navigation.
class FriendConnectionsController extends ChangeNotifier {
  FriendConnectionsController({
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
    this.scopedPolicyLoader,
  }) : _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling {
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChanged,
    );
  }

  static const String _cacheKey = 'friends.connections.v1';

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final ScopedPolicyRuleLoader? scopedPolicyLoader;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  List<FriendshipView> _allFriendships = <FriendshipView>[];
  List<FriendGroupView> _friendGroups = <FriendGroupView>[];
  final Map<String, String> _rememberedInviteEmails = <String, String>{};
  final Map<String, ConsentChoice> _consentSelections =
      <String, ConsentChoice>{};
  final Set<String> _busyFriendIds = <String>{};
  final Set<String> _busyGroupIds = <String>{};

  FriendConnectionsTab _selectedTab = FriendConnectionsTab.all;
  bool _isInitialLoading = true;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _requiresReauth = false;
  FriendsIssue? _loadIssue;

  bool _isInviteComposerOpen = false;
  bool _isInviting = false;
  String _inviteEmail = '';
  FriendsIssue? _inviteIssue;
  bool _inviteRetryAvailable = false;

  FriendsIssue? _inlineIssue;
  Future<void> Function()? _inlineRetry;
  final List<FriendsFeedback> _feedbackQueue = <FriendsFeedback>[];

  String? _editingGroupId;
  bool _isGroupComposerOpen = false;
  bool _isSavingGroup = false;
  String _groupNameDraft = '';
  final Set<String> _selectedMemberIds = <String>{};
  FriendsIssue? _groupNameIssue;
  FriendsIssue? _groupIssue;
  bool _groupRetryAvailable = false;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  FriendConnectionsTab get selectedTab => _selectedTab;
  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isInitialLoading => _isInitialLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoading => _isInitialLoading || _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get requiresReauth => _requiresReauth;
  FriendsIssue? get loadIssue => _loadIssue;
  FriendsIssue? get inlineIssue => _inlineIssue;
  bool get canRetryInlineIssue => _inlineRetry != null;

  bool get isInviteComposerOpen => _isInviteComposerOpen;
  bool get isInviting => _isInviting;
  String get inviteEmail => _inviteEmail;
  FriendsIssue? get inviteIssue => _inviteIssue;
  bool get inviteRetryAvailable => _inviteRetryAvailable;

  bool get isGroupComposerOpen => _isGroupComposerOpen;
  bool get isSavingGroup => _isSavingGroup;
  String? get editingGroupId => _editingGroupId;
  String get groupNameDraft => _groupNameDraft;
  FriendsIssue? get groupNameIssue => _groupNameIssue;
  FriendsIssue? get groupIssue => _groupIssue;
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
      .where((FriendshipView view) => isSentPending(view))
      .length;

  /// Friendships visible under the selected tab.
  List<FriendshipView> get visibleFriendships {
    return List<FriendshipView>.unmodifiable(
      _allFriendships.where(_matchesTab),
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
          ownConsent(view) == ConsentStatus.consented &&
          otherConsent(view) == ConsentStatus.consented) {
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
  ConsentStatus ownConsent(FriendshipView view) {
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
  ConsentStatus otherConsent(FriendshipView view) {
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
        ownConsent(view) == ConsentStatus.pending &&
        otherConsent(view) == ConsentStatus.consented;
  }

  bool isSentPending(FriendshipView view) {
    return view.friendship.status == FriendshipStatus.pending &&
        ownConsent(view) == ConsentStatus.consented &&
        otherConsent(view) == ConsentStatus.pending;
  }

  bool _matchesTab(FriendshipView view) {
    switch (_selectedTab) {
      case FriendConnectionsTab.all:
        return true;
      case FriendConnectionsTab.received:
        return isReceivedPending(view);
      case FriendConnectionsTab.sent:
        return isSentPending(view);
    }
  }

  /// Whether a server-owned write of [kind] may be sent right now.
  bool canWrite(OfflineActionKind kind) => writeDecision(kind).isAllowed;

  /// Offline policy decision for a write of [kind], including the block reason.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  /// Consumes one queued feedback item, or null when none is pending.
  FriendsFeedback? takeFeedback() {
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

  /// Reloads from the Core Service (inline retry or reconnect reconciliation).
  Future<void> refresh() {
    if (_isRefreshing) {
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
    } else {
      _isRefreshing = true;
    }
    notifyListeners();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    notifyListeners();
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
      _loadIssue = null;
      _requiresReauth = false;
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
      if (_disposed) {
        return;
      }
      _notify();
    } on CoreApiException catch (error) {
      _handleLoadFailure(_issueForCore(error));
    } on CoreTransportException {
      _handleLoadFailure(const FriendsIssue(FriendsIssueKind.network));
    } on CoreProtocolException {
      _handleLoadFailure(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(const FriendsIssue(FriendsIssueKind.generic));
    } finally {
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
    }
  }

  void _handleLoadFailure(FriendsIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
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
          friendships.add(FriendshipView.fromJson(item, contractId: 'C-019'));
        }
      }
      if (rawGroups is List) {
        for (final Object? item in rawGroups) {
          groups.add(FriendGroupView.fromJson(item, contractId: 'C-023'));
        }
      }
    } on ContractValidationException {
      _hasLoaded = false;
      return;
    }
    _allFriendships = friendships;
    _friendGroups = groups;
    _hasLoaded = true;
    _loadIssue = null;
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
      _inviteIssue = null;
      _inviteRetryAvailable = false;
    }
    _notify();
  }

  void updateInviteEmail(String value) {
    if (_inviteEmail == value) {
      return;
    }
    _inviteEmail = value;
    _inviteIssue = null;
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
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final String email = _inviteEmail.trim();
    if (email.isEmpty) {
      return _failInvite(
        const FriendsIssue(FriendsIssueKind.invalidEmailRequired),
        retryAvailable: false,
      );
    }
    if (!contractEmailPattern.hasMatch(email)) {
      return _failInvite(
        const FriendsIssue(FriendsIssueKind.invalidEmailFormat),
        retryAvailable: false,
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      return _failInvite(_issueForDecision(decision), retryAvailable: false);
    }
    _isInviting = true;
    _inviteIssue = null;
    _inviteRetryAvailable = false;
    _notify();
    try {
      final FriendshipView view = await coreClient.inviteFriend(
        FriendInviteRequest(email: email),
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      final bool previouslyKnown = _allFriendships.any(
        (FriendshipView item) => item.friendship.id == view.friendship.id,
      );
      _upsertFriendship(view);
      _rememberedInviteEmails[view.friendship.id] = email;
      _inviteEmail = '';
      _isInviteComposerOpen = false;
      _inviteIssue = null;
      _inviteRetryAvailable = false;
      await _saveCache();
      final FriendsFeedback feedback;
      if (view.friendship.status == FriendshipStatus.active) {
        feedback = FriendsFeedback(
          FriendsFeedbackKind.alreadyConnected,
          name: view.otherAccount.displayName,
        );
      } else if (previouslyKnown) {
        feedback = FriendsFeedback(
          FriendsFeedbackKind.invitationResent,
          name: view.otherAccount.displayName,
        );
      } else {
        feedback = FriendsFeedback(
          FriendsFeedbackKind.invitationSent,
          name: view.otherAccount.displayName,
        );
      }
      _feedbackQueue.add(feedback);
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return _failInvite(
        _issueForCore(error, emailNotFound: error.isNotFound),
        retryAvailable: true,
      );
    } on CoreTransportException {
      return _failInvite(
        const FriendsIssue(FriendsIssueKind.network),
        retryAvailable: true,
      );
    } on CoreProtocolException {
      return _failInvite(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } catch (_) {
      return _failInvite(
        const FriendsIssue(FriendsIssueKind.generic),
        retryAvailable: true,
      );
    } finally {
      _isInviting = false;
      _notify();
    }
  }

  FriendActionResult _failInvite(
    FriendsIssue issue, {
    required bool retryAvailable,
  }) {
    _inviteIssue = issue;
    _inviteRetryAvailable = retryAvailable;
    _notify();
    return FriendActionResult.failure(issue);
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
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final ConsentChoice? choice = _consentSelections[friendshipId];
    if (choice == null) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.noConsentChoice),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.consent,
    );
    if (!decision.isAllowed) {
      final FriendsIssue issue = _issueForDecision(decision);
      _setInlineIssue(
        issue,
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
      _notify();
      return FriendActionResult.failure(issue);
    }
    return _respondToConsentInternal(friendshipId, choice);
  }

  Future<FriendActionResult> _respondToConsentInternal(
    String friendshipId,
    ConsentChoice choice,
  ) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.consent,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.respondToFriendshipConsent(
        friendshipId,
        FriendshipConsentRequest(decision: choice.decision),
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      final String name = view.otherAccount.displayName;
      final FriendsFeedback feedback = switch (choice) {
        ConsentChoice.consent => FriendsFeedback(
          view.friendship.status == FriendshipStatus.active
              ? FriendsFeedbackKind.bothConsented
              : FriendsFeedbackKind.consentRecorded,
          name: name,
        ),
        ConsentChoice.decline => FriendsFeedback(
          FriendsFeedbackKind.invitationDeclined,
          name: name,
        ),
        ConsentChoice.withdraw => FriendsFeedback(
          FriendsFeedbackKind.consentWithdrawn,
          name: name,
        ),
      };
      _feedbackQueue.add(feedback);
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return _failWithInlineIssue(
        _issueForCore(error),
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
    } on CoreTransportException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.network),
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
    } on CoreProtocolException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
    } catch (_) {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.generic),
        retry: () => _respondToConsentInternal(friendshipId, choice),
      );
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
      feedbackKind: FriendsFeedbackKind.invitationCanceled,
    );
  }

  /// Removes an active friend through `C-021`; server contact stops at once.
  Future<FriendActionResult> removeFriend(String friendshipId) {
    return _removeOrCancel(
      friendshipId,
      kind: OfflineActionKind.safetyMutation,
      feedbackKind: FriendsFeedbackKind.friendRemoved,
    );
  }

  Future<FriendActionResult> _removeOrCancel(
    String friendshipId, {
    required OfflineActionKind kind,
    required FriendsFeedbackKind feedbackKind,
  }) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(kind);
    if (!decision.isAllowed) {
      return _failWithInlineIssue(
        _issueForDecision(decision),
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          feedbackKind: feedbackKind,
        ),
      );
    }
    return _removeOrCancelInternal(
      friendshipId,
      kind: kind,
      feedbackKind: feedbackKind,
    );
  }

  Future<FriendActionResult> _removeOrCancelInternal(
    String friendshipId, {
    required OfflineActionKind kind,
    required FriendsFeedbackKind feedbackKind,
  }) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(kind);
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.cancelOrRemoveFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(feedbackKind, name: view.otherAccount.displayName),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return _failWithInlineIssue(
        _issueForCore(error),
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          feedbackKind: feedbackKind,
        ),
      );
    } on CoreTransportException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.network),
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          feedbackKind: feedbackKind,
        ),
      );
    } on CoreProtocolException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          feedbackKind: feedbackKind,
        ),
      );
    } catch (_) {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.generic),
        retry: () => _removeOrCancelInternal(
          friendshipId,
          kind: kind,
          feedbackKind: feedbackKind,
        ),
      );
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Resends a pending invitation through `C-019` using the exact email.
  Future<FriendActionResult> resendInvitation(
    String friendshipId,
    String rawEmail,
  ) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final String address = rawEmail.trim();
    if (address.isEmpty) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.invalidEmailRequired),
      );
    }
    if (!contractEmailPattern.hasMatch(address)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.invalidEmailFormat),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.inviteFriend(
        FriendInviteRequest(email: address),
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      _rememberedInviteEmails[view.friendship.id] = address;
      _rememberedInviteEmails[friendshipId] = address;
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(
          view.friendship.status == FriendshipStatus.active
              ? FriendsFeedbackKind.alreadyConnected
              : FriendsFeedbackKind.invitationResent,
          name: view.otherAccount.displayName,
        ),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return FriendActionResult.failure(
        _issueForCore(error, emailNotFound: error.isNotFound),
      );
    } on CoreTransportException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.network),
      );
    } on CoreProtocolException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.generic),
      );
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Blocks personal agent contact with another owner through `C-022`.
  Future<FriendActionResult> blockFriendship(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.blockFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(
          FriendsFeedbackKind.blocked,
          name: view.otherAccount.displayName,
        ),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return FriendActionResult.failure(_issueForCore(error));
    } on CoreTransportException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.network),
      );
    } on CoreProtocolException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.generic),
      );
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Clears the acting owner's block through `C-022`; both owners must consent
  /// again before contact is eligible.
  Future<FriendActionResult> unblockFriendship(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return _failWithInlineIssue(
        _issueForDecision(decision),
        retry: () => _unblockInternal(friendshipId),
      );
    }
    return _unblockInternal(friendshipId);
  }

  Future<FriendActionResult> _unblockInternal(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.unblockFriendship(
        friendshipId,
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(
          FriendsFeedbackKind.unblocked,
          name: view.otherAccount.displayName,
        ),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return _failWithInlineIssue(
        _issueForCore(error),
        retry: () => _unblockInternal(friendshipId),
      );
    } on CoreTransportException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.network),
        retry: () => _unblockInternal(friendshipId),
      );
    } on CoreProtocolException {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
        retry: () => _unblockInternal(friendshipId),
      );
    } catch (_) {
      return _failWithInlineIssue(
        const FriendsIssue(FriendsIssueKind.generic),
        retry: () => _unblockInternal(friendshipId),
      );
    } finally {
      _busyFriendIds.remove(friendshipId);
      _notify();
    }
  }

  /// Withdraws the acting owner's consent through `C-020`.
  Future<FriendActionResult> withdrawConsent(String friendshipId) async {
    if (_busyFriendIds.contains(friendshipId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.consent,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    _busyFriendIds.add(friendshipId);
    _clearInlineIssue();
    _notify();
    try {
      final FriendshipView view = await coreClient.respondToFriendshipConsent(
        friendshipId,
        const FriendshipConsentRequest(
          decision: FriendshipConsentDecision.withdraw,
        ),
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendship(view);
      _consentSelections.remove(friendshipId);
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(
          FriendsFeedbackKind.consentWithdrawn,
          name: view.otherAccount.displayName,
        ),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return FriendActionResult.failure(_issueForCore(error));
    } on CoreTransportException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.network),
      );
    } on CoreProtocolException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.generic),
      );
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
    if (_busyFriendIds.contains(view.friendship.id)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.safetyMutation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    final String? trimmed = description?.trim();
    if (trimmed != null && trimmed.length > 2000) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.descriptionTooLong),
      );
    }
    _busyFriendIds.add(view.friendship.id);
    _clearInlineIssue();
    _notify();
    try {
      await coreClient.createSafetyReport(
        SafetyReportRequest(
          reportedAccountId: view.otherAccount.id,
          reportedFriendshipId: view.friendship.id,
          reasonCode: reason.reasonCode,
          descriptionText: trimmed == null || trimmed.isEmpty ? null : trimmed,
        ),
      );
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _feedbackQueue.add(
        const FriendsFeedback(FriendsFeedbackKind.reportSubmitted),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return FriendActionResult.failure(_issueForCore(error));
    } on CoreTransportException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.network),
      );
    } on CoreProtocolException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.generic),
      );
    } finally {
      _busyFriendIds.remove(view.friendship.id);
      _notify();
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
    _groupNameIssue = null;
    _groupIssue = null;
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
    _groupNameIssue = null;
    _groupIssue = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void closeGroupComposer() {
    if (_isSavingGroup) {
      return;
    }
    _isGroupComposerOpen = false;
    _editingGroupId = null;
    _groupNameIssue = null;
    _groupIssue = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void updateGroupName(String value) {
    if (_groupNameDraft == value) {
      return;
    }
    _groupNameDraft = value;
    _groupNameIssue = null;
    _groupIssue = null;
    _groupRetryAvailable = false;
    _notify();
  }

  void toggleGroupMember(String accountId, bool selected) {
    if (selected) {
      _selectedMemberIds.add(accountId);
    } else {
      _selectedMemberIds.remove(accountId);
    }
    _groupIssue = null;
    _groupRetryAvailable = false;
    _notify();
  }

  /// Creates (`C-023`) or updates (`C-024`) the edited friend group.
  Future<FriendActionResult> saveGroup() async {
    if (_isSavingGroup) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final String name = _groupNameDraft.trim();
    if (name.isEmpty) {
      _groupNameIssue = const FriendsIssue(
        FriendsIssueKind.invalidGroupNameRequired,
      );
      _notify();
      return FriendActionResult.failure(_groupNameIssue!);
    }
    if (name.length > 50) {
      _groupNameIssue = const FriendsIssue(
        FriendsIssueKind.invalidGroupNameTooLong,
      );
      _notify();
      return FriendActionResult.failure(_groupNameIssue!);
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ordinaryServerMutation,
    );
    if (!decision.isAllowed) {
      _groupIssue = _issueForDecision(decision);
      _groupRetryAvailable = true;
      _notify();
      return FriendActionResult.failure(_groupIssue!);
    }
    return _saveGroupInternal(name);
  }

  Future<FriendActionResult> _saveGroupInternal(String name) async {
    if (_isSavingGroup) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    _isSavingGroup = true;
    _groupNameIssue = null;
    _groupIssue = null;
    _groupRetryAvailable = false;
    _clearInlineIssue();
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
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _upsertFriendGroup(view);
      await _saveCache();
      _isGroupComposerOpen = false;
      _editingGroupId = null;
      _groupNameDraft = '';
      _selectedMemberIds.clear();
      _feedbackQueue.add(
        FriendsFeedback(
          FriendsFeedbackKind.groupSaved,
          name: view.friendGroup.name,
        ),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      _groupIssue = _issueForCore(error);
      _groupRetryAvailable = true;
      return FriendActionResult.failure(_groupIssue!);
    } on CoreTransportException {
      _groupIssue = const FriendsIssue(FriendsIssueKind.network);
      _groupRetryAvailable = true;
      return FriendActionResult.failure(_groupIssue!);
    } on CoreProtocolException {
      _groupIssue = const FriendsIssue(FriendsIssueKind.unexpectedResponse);
      _groupRetryAvailable = true;
      return FriendActionResult.failure(_groupIssue!);
    } catch (_) {
      _groupIssue = const FriendsIssue(FriendsIssueKind.generic);
      _groupRetryAvailable = true;
      return FriendActionResult.failure(_groupIssue!);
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
    } on CoreApiException catch (error) {
      final FriendsIssue issue = _issueForCore(error);
      _setInlineIssue(
        issue,
        retry: () async {
          await loadScopedPolicyRules(friendGroupId);
        },
      );
      _notify();
      return null;
    } on CoreTransportException {
      _setInlineIssue(
        const FriendsIssue(FriendsIssueKind.network),
        retry: () async {
          await loadScopedPolicyRules(friendGroupId);
        },
      );
      _notify();
      return null;
    } on CoreProtocolException {
      _setInlineIssue(
        const FriendsIssue(FriendsIssueKind.unexpectedResponse),
        retry: () async {
          await loadScopedPolicyRules(friendGroupId);
        },
      );
      _notify();
      return null;
    } catch (_) {
      _setInlineIssue(
        const FriendsIssue(FriendsIssueKind.generic),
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
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.confirmation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    return _deleteFriendGroupInternal(friendGroupId);
  }

  Future<FriendActionResult> _deleteFriendGroupInternal(
    String friendGroupId,
  ) async {
    if (_busyGroupIds.contains(friendGroupId)) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.confirmation,
    );
    if (!decision.isAllowed) {
      return FriendActionResult.failure(_issueForDecision(decision));
    }
    String groupName = '';
    for (final FriendGroupView group in _friendGroups) {
      if (group.friendGroup.id == friendGroupId) {
        groupName = group.friendGroup.name;
        break;
      }
    }
    _busyGroupIds.add(friendGroupId);
    _clearInlineIssue();
    _notify();
    try {
      await coreClient.deleteFriendGroup(friendGroupId);
      if (_disposed) {
        return const FriendActionResult.failure(
          FriendsIssue(FriendsIssueKind.generic),
        );
      }
      _friendGroups.removeWhere(
        (FriendGroupView group) => group.friendGroup.id == friendGroupId,
      );
      if (_editingGroupId == friendGroupId) {
        _editingGroupId = null;
        _isGroupComposerOpen = false;
      }
      await _saveCache();
      _feedbackQueue.add(
        FriendsFeedback(FriendsFeedbackKind.groupDeleted, name: groupName),
      );
      _notify();
      return const FriendActionResult.success();
    } on CoreApiException catch (error) {
      return FriendActionResult.failure(_issueForCore(error));
    } on CoreTransportException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.network),
      );
    } on CoreProtocolException {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const FriendActionResult.failure(
        FriendsIssue(FriendsIssueKind.generic),
      );
    } finally {
      _busyGroupIds.remove(friendGroupId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  FriendsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const FriendsIssue(
        FriendsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const FriendsIssue(
        FriendsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const FriendsIssue(
        FriendsIssueKind.awaitingRefresh,
      ),
      null => const FriendsIssue(FriendsIssueKind.generic),
    };
  }

  FriendsIssue _issueForCore(
    CoreApiException error, {
    bool emailNotFound = false,
  }) {
    if (error.isUnauthorized || error.sessionEnded) {
      _requiresReauth = true;
      return const FriendsIssue(FriendsIssueKind.unauthorized);
    }
    if (emailNotFound) {
      return const FriendsIssue(FriendsIssueKind.emailNotFound);
    }
    if (error.isForbidden) {
      return const FriendsIssue(FriendsIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const FriendsIssue(FriendsIssueKind.notFound);
    }
    if (error.isConflict) {
      return const FriendsIssue(FriendsIssueKind.conflict);
    }
    if (error.isThrottled) {
      return FriendsIssue(
        FriendsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isRetryable) {
      return const FriendsIssue(FriendsIssueKind.serviceUnavailable);
    }
    if (error.isUnprocessable) {
      return const FriendsIssue(FriendsIssueKind.conflict);
    }
    return const FriendsIssue(FriendsIssueKind.generic);
  }

  FriendActionResult _failWithInlineIssue(
    FriendsIssue issue, {
    required Future<FriendActionResult> Function() retry,
  }) {
    _setInlineIssue(
      issue,
      retry: () async {
        await retry();
      },
    );
    _notify();
    return FriendActionResult.failure(issue);
  }

  void _setInlineIssue(FriendsIssue issue, {Future<void> Function()? retry}) {
    _inlineIssue = issue;
    _inlineRetry = retry;
  }

  void _clearInlineIssue() {
    _inlineIssue = null;
    _inlineRetry = null;
  }

  /// Retries the failed inline action once.
  Future<void> retryInlineAction() async {
    final Future<void> Function()? retry = _inlineRetry;
    if (retry == null) {
      return;
    }
    _clearInlineIssue();
    _notify();
    await retry();
  }

  void clearInlineIssue() {
    if (_inlineIssue == null && _inlineRetry == null) {
      return;
    }
    _clearInlineIssue();
    _notify();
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
      (FriendGroupView group) => group.friendGroup.id == view.friendGroup.id,
    );
    if (index >= 0) {
      _friendGroups[index] = view;
    } else {
      _friendGroups.add(view);
    }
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
    super.dispose();
  }
}
