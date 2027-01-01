/// State controller for Screen 3 `/sessions/:id` Phase 2 slice
/// (`docs/Envoy/screens/03-owner-session.md`; `FEAT-003`, `FEAT-010`;
/// `C-026`, `C-027`, `C-043`;
/// `docs/Envoy/user-flow/02-direct-personal-agent.md`).
///
/// Owns the session title and rename flow, current-session message list and
/// composer turn submission, current-session search, remembered-detail prompt
/// confirmation or dismissal, Agent activity working state, display-only
/// offline cache, and reconnect reconciliation. Every server-owned change waits
/// for the Core Service response and never confirms optimistically; failures
/// preserve the previous title, the composer draft, and any unconfirmed
/// remembered detail. Friend-thread and add-participant proposal overlays are
/// Phase 3 surfaces and are intentionally not stored or confirmed here.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';

/// Structured failure categories rendered with feature-local copy.
enum OwnerSessionIssueKind {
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
  messageRequired,
  messageTooLong,
  titleRequired,
  titleTooLong,
  memoryLabelRequired,
  memoryLabelTooLong,
  memoryDetailRequired,
  memoryDetailTooLong,
  turnFailed,
  generic,
}

/// One failure surfaced inline on Screen 3 or inside a form.
@immutable
class OwnerSessionIssue {
  const OwnerSessionIssue(this.kind, {this.retryAfterSeconds});

  final OwnerSessionIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one owner action. Failures never mutate server-owned state.
@immutable
class OwnerSessionActionResult {
  const OwnerSessionActionResult.success() : isSuccess = true, issue = null;

  const OwnerSessionActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final OwnerSessionIssue? issue;
}

/// Drives every Phase 2 Screen 3 state without navigation.
class OwnerSessionController extends ChangeNotifier {
  OwnerSessionController({
    required this.coreClient,
    required this.sessionId,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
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

  final CoreServiceClient coreClient;
  final String sessionId;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;
  Future<void>? _loadFuture;

  OwnerSession? _session;
  List<SessionMessage> _messages = <SessionMessage>[];
  bool _hasLoaded = false;
  bool _isLoading = false;
  OwnerSessionIssue? _loadIssue;

  String _composerDraft = '';
  bool _isSubmittingTurn = false;
  OwnerSessionIssue? _turnIssue;
  bool _turnRetryAvailable = false;

  String _searchQuery = '';
  List<SessionMessage>? _searchResults;
  bool _isSearching = false;
  OwnerSessionIssue? _searchIssue;
  bool _searchRetryAvailable = false;

  bool _isRenamingTitle = false;
  String _titleDraft = '';
  bool _isSavingTitle = false;
  OwnerSessionIssue? _titleIssue;
  bool _titleRetryAvailable = false;

  bool _hasMemoryPrompt = false;
  String _memoryLabelDraft = '';
  String _memoryDetailDraft = '';
  OwnerSessionIssue? _memoryLabelIssue;
  OwnerSessionIssue? _memoryDetailIssue;
  OwnerSessionIssue? _memorySaveIssue;
  bool _memoryRetryAvailable = false;
  bool _isSavingMemory = false;
  bool _memorySavedNotice = false;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get hasLoaded => _hasLoaded;
  bool get isLoading => _isLoading;
  bool get isInitialLoading => !_hasLoaded && _isLoading;
  bool get isRefreshing => _hasLoaded && _isLoading;
  OwnerSessionIssue? get loadIssue => _loadIssue;
  bool get requiresReauth =>
      _loadIssue?.kind == OwnerSessionIssueKind.unauthorized;

  OwnerSession? get session => _session;
  String get sessionTitle => _session?.title ?? '';
  List<SessionMessage> get messages =>
      List<SessionMessage>.unmodifiable(_messages);

  String get composerDraft => _composerDraft;
  bool get isSubmittingTurn => _isSubmittingTurn;
  bool get isAgentWorking => _isSubmittingTurn;
  OwnerSessionIssue? get turnIssue => _turnIssue;
  bool get turnRetryAvailable => _turnRetryAvailable;

  String get searchQuery => _searchQuery;
  bool get hasSearchResults => _searchResults != null;
  List<SessionMessage>? get searchResults => _searchResults == null
      ? null
      : List<SessionMessage>.unmodifiable(_searchResults!);
  bool get isSearching => _isSearching;
  OwnerSessionIssue? get searchIssue => _searchIssue;
  bool get searchRetryAvailable => _searchRetryAvailable;

  bool get isRenamingTitle => _isRenamingTitle;
  String get titleDraft => _titleDraft;
  bool get isSavingTitle => _isSavingTitle;
  OwnerSessionIssue? get titleIssue => _titleIssue;
  bool get titleRetryAvailable => _titleRetryAvailable;

  bool get hasMemoryPrompt => _hasMemoryPrompt;
  String get memoryLabelDraft => _memoryLabelDraft;
  String get memoryDetailDraft => _memoryDetailDraft;
  OwnerSessionIssue? get memoryLabelIssue => _memoryLabelIssue;
  OwnerSessionIssue? get memoryDetailIssue => _memoryDetailIssue;
  OwnerSessionIssue? get memorySaveIssue => _memorySaveIssue;
  bool get memoryRetryAvailable => _memoryRetryAvailable;
  bool get isSavingMemory => _isSavingMemory;
  bool get memorySavedNotice => _memorySavedNotice;

  /// Offline policy decision for a write or search of [kind].
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  bool canWrite(OfflineActionKind kind) => writeDecision(kind).isAllowed;

  bool get canRetryLoad => !_disposed && !_isLoading && !isOffline;

  /// Whether the title editor may open or save right now.
  bool get canRenameTitle =>
      !_disposed &&
      _hasLoaded &&
      _session != null &&
      !_isSavingTitle &&
      canWrite(OfflineActionKind.ownerSessionMutation);

  /// Whether the composer turn may be submitted right now.
  bool get canSubmitTurn =>
      !_disposed &&
      _hasLoaded &&
      !_isSubmittingTurn &&
      canWrite(OfflineActionKind.ownerSessionTurn);

  /// Whether the current-session search may run right now.
  bool get canSearch =>
      !_disposed &&
      _hasLoaded &&
      !_isSearching &&
      canWrite(OfflineActionKind.ownerSessionTurn);

  /// Remembered-detail fields stay editable while connected and reconciled.
  bool get canEditMemoryPrompt =>
      !_disposed &&
      _hasMemoryPrompt &&
      !_isSavingMemory &&
      canWrite(OfflineActionKind.memoryMutation);

  bool get canConfirmMemory => canEditMemoryPrompt;

  /// Dismissing an unconfirmed prompt saves nothing and stays local.
  bool get canDismissMemoryPrompt =>
      !_disposed && _hasMemoryPrompt && !_isSavingMemory;

  bool get canRetryTitle =>
      !_disposed && !_isSavingTitle && _titleRetryAvailable;

  bool get canRetryTurn =>
      !_disposed && !_isSubmittingTurn && _turnRetryAvailable;

  bool get canRetrySearch =>
      !_disposed && !_isSearching && _searchRetryAvailable && canSearch;

  bool get canRetryMemory =>
      !_disposed && !_isSavingMemory && _memoryRetryAvailable;

  // ---------------------------------------------------------------------------
  // Loading, display-only offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  String get _cacheKey => 'sessions.owner-session.$sessionId.v1';

  /// Loads the session and its messages once; safe to call repeatedly.
  Future<void> initialize() {
    final Future<void>? existing = _initializeFuture;
    if (existing != null) {
      return existing;
    }
    final Future<void> future = _startLoad(initial: true);
    _initializeFuture = future;
    return future;
  }

  /// Reloads the session and its messages from the Core Service.
  Future<void> refresh() => _startLoad(initial: false);

  Future<void> _startLoad({required bool initial}) {
    final Future<void>? existing = _loadFuture;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _load(initial: initial).whenComplete(() {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    });
    _loadFuture = future;
    return future;
  }

  Future<void> _load({required bool initial}) async {
    if (_disposed) {
      return;
    }
    _isLoading = true;
    _loadIssue = null;
    _notify();
    if (sessionId.trim().isEmpty) {
      _loadIssue = const OwnerSessionIssue(OwnerSessionIssueKind.generic);
      _reconciliationState = OfflineReconciliationState.failed;
      _isLoading = false;
      _notify();
      return;
    }
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _isLoading = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final OwnerSession loadedSession = await coreClient.getOwnerSession(
        sessionId,
      );
      final SessionMessagePage page = await coreClient.listOwnerSessionMessages(
        sessionId,
      );
      if (_disposed) {
        return;
      }
      _session = loadedSession;
      _messages = _filterSessionMessages(page.items);
      _hasLoaded = true;
      _loadIssue = null;
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
      if (_disposed) {
        return;
      }
      _notify();
    } on CoreApiException catch (error) {
      _handleLoadFailure(_issueForCore(error));
    } on CoreTransportException {
      _handleLoadFailure(
        const OwnerSessionIssue(OwnerSessionIssueKind.network),
      );
    } on CoreProtocolException {
      _handleLoadFailure(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
      );
    } on ContractValidationException {
      _handleLoadFailure(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  void _handleLoadFailure(OwnerSessionIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
    _reconciliationState = OfflineReconciliationState.failed;
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      if (!_hasLoaded) {
        _session = null;
        _messages = <SessionMessage>[];
      }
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
      if (!_hasLoaded) {
        _session = null;
        _messages = <SessionMessage>[];
      }
      return;
    }
    try {
      final Object? rawSession = entry.payload['session'];
      final Object? rawMessages = entry.payload['messages'];
      if (rawSession is! Map) {
        return;
      }
      final OwnerSession cachedSession = OwnerSession.fromJson(
        rawSession,
        contractId: 'C-026',
      );
      if (cachedSession.id != sessionId) {
        return;
      }
      final List<SessionMessage> cachedMessages = <SessionMessage>[];
      if (rawMessages is List) {
        for (final Object? item in rawMessages) {
          cachedMessages.add(
            SessionMessage.fromJson(item, contractId: 'C-027'),
          );
        }
      }
      _session = cachedSession;
      _messages = _filterSessionMessages(cachedMessages);
      _hasLoaded = true;
      _loadIssue = null;
    } on ContractValidationException {
      // A corrupt display-only cache never becomes product state.
    } catch (_) {
      // A corrupt display-only cache never becomes product state.
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    final OwnerSession? current = _session;
    if (cache == null || current == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          'session': current.toJson(),
          'messages': _messages
              .map((SessionMessage message) => message.toJson())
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
      _reconciliationState = OfflineReconciliationState.reconciling;
      _notify();
      unawaited(refresh());
    } else {
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Session title rename (`C-026`)
  // ---------------------------------------------------------------------------

  /// Opens the inline rename editor with the current title as the draft.
  void startRenameTitle() {
    final OwnerSession? current = _session;
    if (_disposed || current == null) {
      return;
    }
    _isRenamingTitle = true;
    _titleDraft = current.title;
    _titleIssue = null;
    _titleRetryAvailable = false;
    _notify();
  }

  /// Closes the rename editor without changing the saved title.
  void cancelRenameTitle() {
    if (_disposed || _isSavingTitle) {
      return;
    }
    _isRenamingTitle = false;
    _titleDraft = '';
    _titleIssue = null;
    _titleRetryAvailable = false;
    _notify();
  }

  void updateTitleDraft(String value) {
    if (_titleDraft == value) {
      return;
    }
    _titleDraft = value;
    if (_titleIssue != null) {
      _titleIssue = null;
      _titleRetryAvailable = false;
    }
    _notify();
  }

  /// Saves a non-empty title through `C-026`; the previous title stays on
  /// validation or server failure and duplicate saves are prevented.
  Future<OwnerSessionActionResult> saveTitle() async {
    if (_disposed) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    }
    if (_isSavingTitle) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.busy),
      );
    }
    if (_session == null || !_isRenamingTitle) {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
        retryAvailable: false,
      );
    }
    final String title = _titleDraft.trim();
    if (title.isEmpty) {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.titleRequired),
        retryAvailable: false,
      );
    }
    if (title.length > 100) {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.titleTooLong),
        retryAvailable: false,
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    if (!decision.isAllowed) {
      return _failTitle(_issueForDecision(decision), retryAvailable: true);
    }
    _isSavingTitle = true;
    _titleIssue = null;
    _titleRetryAvailable = false;
    _notify();
    try {
      final OwnerSession updated = await coreClient.renameOwnerSession(
        sessionId,
        OwnerSessionRenameRequest(title: title),
      );
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _session = updated;
      _isRenamingTitle = false;
      _titleDraft = '';
      _titleIssue = null;
      _titleRetryAvailable = false;
      await _saveCache();
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _notify();
      return const OwnerSessionActionResult.success();
    } on CoreApiException catch (error) {
      return _failTitle(_issueForCore(error), retryAvailable: true);
    } on CoreTransportException {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.network),
        retryAvailable: true,
      );
    } on CoreProtocolException {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } on ContractValidationException {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } catch (_) {
      return _failTitle(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
        retryAvailable: true,
      );
    } finally {
      _isSavingTitle = false;
      _notify();
    }
  }

  /// Retries the failed `C-026` title rename with the same draft.
  Future<OwnerSessionActionResult> retryTitleRename() {
    if (!_titleRetryAvailable || !_isRenamingTitle) {
      return Future<OwnerSessionActionResult>.value(
        const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.busy),
        ),
      );
    }
    return saveTitle();
  }

  OwnerSessionActionResult _failTitle(
    OwnerSessionIssue issue, {
    required bool retryAvailable,
  }) {
    if (!_disposed) {
      _titleIssue = issue;
      _titleRetryAvailable = retryAvailable;
      _notify();
    }
    return OwnerSessionActionResult.failure(issue);
  }

  // ---------------------------------------------------------------------------
  // Message composer and turn submission (`C-027`)
  // ---------------------------------------------------------------------------

  /// Updates the local composer draft; always allowed because owner-typed text
  /// stays a local draft even offline.
  void updateComposerDraft(String value) {
    if (_composerDraft == value) {
      return;
    }
    _composerDraft = value;
    if (_turnIssue?.kind == OwnerSessionIssueKind.messageRequired ||
        _turnIssue?.kind == OwnerSessionIssueKind.messageTooLong) {
      _turnIssue = null;
      _turnRetryAvailable = false;
      _notify();
      return;
    }
    _notify();
  }

  /// Submits one owner turn through `C-027`.
  ///
  /// The working state is shown for the whole request. On failure the draft
  /// stays in the composer, no message or proposal is applied, and an explicit
  /// retry sends the same turn once without duplicate submission.
  Future<OwnerSessionActionResult> submitTurn() async {
    if (_disposed) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    }
    if (_isSubmittingTurn) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.busy),
      );
    }
    if (!_hasLoaded) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.busy),
      );
    }
    final String body = _composerDraft.trim();
    if (body.isEmpty) {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.messageRequired),
        retryAvailable: false,
      );
    }
    if (body.length > 10000) {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.messageTooLong),
        retryAvailable: false,
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionTurn,
    );
    if (!decision.isAllowed) {
      return _failTurn(_issueForDecision(decision), retryAvailable: false);
    }
    _isSubmittingTurn = true;
    _turnIssue = null;
    _turnRetryAvailable = false;
    _memorySavedNotice = false;
    _notify();
    try {
      final SessionTurnResult result = await coreClient
          .submitOwnerSessionMessage(
            sessionId,
            OwnerSessionMessageRequest(body: body),
          );
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _appendMessage(result.ownerMessage);
      final SessionMessage? agentMessage = result.agentMessage;
      if (agentMessage != null) {
        _appendMessage(agentMessage);
      }
      final List<SessionMessage>? searchResults = result.searchResults;
      if (searchResults != null) {
        _searchResults = _filterSessionMessages(searchResults);
        _searchIssue = null;
        _searchRetryAvailable = false;
      }
      final MemoryProposal? memoryProposal = result.memoryProposal;
      if (memoryProposal != null) {
        _hasMemoryPrompt = true;
        _memoryLabelDraft = memoryProposal.label;
        _memoryDetailDraft = memoryProposal.detailText;
        _memoryLabelIssue = null;
        _memoryDetailIssue = null;
        _memorySaveIssue = null;
        _memoryRetryAvailable = false;
      }
      // C-027 friend-thread and add-participant proposal drafts belong to
      // FEAT-004/Phase 3. They are intentionally not stored, rendered, or
      // confirmed here, and no invitation, message, or thread is created.
      if (result.status == SessionTurnStatus.completed) {
        // C-027 defaults the session title from the first owner message and
        // its preview from the latest message server-side; C-026 refreshes
        // that server-owned state so Screen 3 shares it without a reload.
        await _refreshSessionAfterTurn();
        if (_disposed) {
          return const OwnerSessionActionResult.failure(
            OwnerSessionIssue(OwnerSessionIssueKind.generic),
          );
        }
      }
      _composerDraft = '';
      if (result.status == SessionTurnStatus.failed) {
        _turnIssue = const OwnerSessionIssue(OwnerSessionIssueKind.turnFailed);
        _turnRetryAvailable = false;
      } else {
        _turnIssue = null;
        _turnRetryAvailable = false;
      }
      await _saveCache();
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _notify();
      return const OwnerSessionActionResult.success();
    } on CoreApiException catch (error) {
      return _failTurn(_issueForCore(error), retryAvailable: true);
    } on CoreTransportException {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.network),
        retryAvailable: true,
      );
    } on CoreProtocolException {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } on ContractValidationException {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } catch (_) {
      return _failTurn(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
        retryAvailable: true,
      );
    } finally {
      _isSubmittingTurn = false;
      _notify();
    }
  }

  /// Retries the failed turn with the kept composer draft; no automatic retry
  /// occurs and duplicate concurrent submits are refused.
  Future<OwnerSessionActionResult> retryTurn() {
    if (!_turnRetryAvailable || _isSubmittingTurn) {
      return Future<OwnerSessionActionResult>.value(
        const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.busy),
        ),
      );
    }
    return submitTurn();
  }

  OwnerSessionActionResult _failTurn(
    OwnerSessionIssue issue, {
    required bool retryAvailable,
  }) {
    if (!_disposed) {
      _turnIssue = issue;
      _turnRetryAvailable = retryAvailable;
      _notify();
    }
    return OwnerSessionActionResult.failure(issue);
  }

  /// Re-reads this session after a completed `C-027` turn so the server-defaulted
  /// title and latest-message preview replace the pre-turn values immediately.
  Future<void> _refreshSessionAfterTurn() async {
    try {
      final OwnerSession refreshed = await coreClient.getOwnerSession(
        sessionId,
      );
      if (_disposed) {
        return;
      }
      if (refreshed.id != sessionId) {
        _loadIssue = const OwnerSessionIssue(
          OwnerSessionIssueKind.unexpectedResponse,
        );
        _reconciliationState = OfflineReconciliationState.failed;
        return;
      }
      _session = refreshed;
      _loadIssue = null;
      _reconciliationState = OfflineReconciliationState.ready;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _loadIssue = _issueForCore(error);
      _reconciliationState = OfflineReconciliationState.failed;
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionIssue(OwnerSessionIssueKind.network);
      _reconciliationState = OfflineReconciliationState.failed;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.unexpectedResponse,
      );
      _reconciliationState = OfflineReconciliationState.failed;
    } on ContractValidationException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.unexpectedResponse,
      );
      _reconciliationState = OfflineReconciliationState.failed;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionIssue(OwnerSessionIssueKind.generic);
      _reconciliationState = OfflineReconciliationState.failed;
    }
  }

  void _appendMessage(SessionMessage message) {
    if (message.ownerSessionId != sessionId) {
      return;
    }
    if (_messages.any((SessionMessage existing) => existing.id == message.id)) {
      return;
    }
    _messages = <SessionMessage>[..._messages, message];
  }

  List<SessionMessage> _filterSessionMessages(
    Iterable<SessionMessage> messages,
  ) {
    return List<SessionMessage>.unmodifiable(
      messages.where((SessionMessage message) {
        return message.ownerSessionId == sessionId;
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // Current-session search (`C-027` GET with q)
  // ---------------------------------------------------------------------------

  void updateSearchQuery(String value) {
    if (_searchQuery == value) {
      return;
    }
    _searchQuery = value;
    _searchIssue = null;
    _searchRetryAvailable = false;
    _searchResults = null;
    _notify();
  }

  /// Clears the search input and current-session match results.
  void clearSearch() {
    if (_searchQuery.isEmpty &&
        _searchResults == null &&
        _searchIssue == null) {
      return;
    }
    _searchQuery = '';
    _searchResults = null;
    _searchIssue = null;
    _searchRetryAvailable = false;
    _notify();
  }

  /// Searches this session only through `C-027` with the `q` query parameter.
  ///
  /// The shared client and this controller both reject or drop any message
  /// that does not belong to this session.
  Future<OwnerSessionActionResult> submitSearch() async {
    if (_disposed) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    }
    if (_isSearching) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.busy),
      );
    }
    final String query = _searchQuery.trim();
    if (query.isEmpty) {
      clearSearch();
      return const OwnerSessionActionResult.success();
    }
    if (!_hasLoaded) {
      return _failSearch(
        const OwnerSessionIssue(OwnerSessionIssueKind.busy),
        retryAvailable: false,
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionTurn,
    );
    if (!decision.isAllowed) {
      return _failSearch(_issueForDecision(decision), retryAvailable: true);
    }
    _isSearching = true;
    _searchIssue = null;
    _searchRetryAvailable = false;
    _searchResults = null;
    _notify();
    try {
      final SessionMessagePage page = await coreClient.listOwnerSessionMessages(
        sessionId,
        q: query,
      );
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _searchResults = _filterSessionMessages(page.items);
      _searchIssue = null;
      _searchRetryAvailable = false;
      return const OwnerSessionActionResult.success();
    } on CoreApiException catch (error) {
      return _failSearch(_issueForCore(error), retryAvailable: true);
    } on CoreTransportException {
      return _failSearch(
        const OwnerSessionIssue(OwnerSessionIssueKind.network),
        retryAvailable: true,
      );
    } on CoreProtocolException {
      return _failSearch(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } catch (_) {
      return _failSearch(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
        retryAvailable: true,
      );
    } finally {
      _isSearching = false;
      _notify();
    }
  }

  /// Retries the failed current-session search.
  Future<OwnerSessionActionResult> retrySearch() {
    if (!searchRetryAvailable || _isSearching) {
      return Future<OwnerSessionActionResult>.value(
        const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.busy),
        ),
      );
    }
    return submitSearch();
  }

  OwnerSessionActionResult _failSearch(
    OwnerSessionIssue issue, {
    required bool retryAvailable,
  }) {
    if (!_disposed) {
      _searchIssue = issue;
      _searchRetryAvailable = retryAvailable;
      _searchResults = null;
      _notify();
    }
    return OwnerSessionActionResult.failure(issue);
  }

  // ---------------------------------------------------------------------------
  // Remembered detail prompt (`C-027` proposal; `C-043` confirmation)
  // ---------------------------------------------------------------------------

  void updateMemoryLabelDraft(String value) {
    if (_memoryLabelDraft == value) {
      return;
    }
    _memoryLabelDraft = value;
    _memoryLabelIssue = null;
    if (_memorySaveIssue != null) {
      _memorySaveIssue = null;
      _memoryRetryAvailable = false;
    }
    _notify();
  }

  void updateMemoryDetailDraft(String value) {
    if (_memoryDetailDraft == value) {
      return;
    }
    _memoryDetailDraft = value;
    _memoryDetailIssue = null;
    if (_memorySaveIssue != null) {
      _memorySaveIssue = null;
      _memoryRetryAvailable = false;
    }
    _notify();
  }

  /// Dismisses the proposed detail without saving a ConfirmedMemory.
  void dismissMemoryPrompt() {
    if (_disposed || _isSavingMemory || !_hasMemoryPrompt) {
      return;
    }
    _clearMemoryPrompt();
    _memorySavedNotice = false;
    _notify();
  }

  /// Confirms the proposed or corrected detail through `C-043` with this
  /// session as `sourceOwnerSessionId`.
  Future<OwnerSessionActionResult> saveMemory() async {
    if (_disposed) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    }
    if (_isSavingMemory) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.busy),
      );
    }
    if (!_hasMemoryPrompt) {
      return const OwnerSessionActionResult.failure(
        OwnerSessionIssue(OwnerSessionIssueKind.generic),
      );
    }
    final String label = _memoryLabelDraft.trim();
    final String detail = _memoryDetailDraft.trim();
    OwnerSessionIssue? labelIssue;
    if (label.isEmpty) {
      labelIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.memoryLabelRequired,
      );
    } else if (label.length > 100) {
      labelIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.memoryLabelTooLong,
      );
    }
    OwnerSessionIssue? detailIssue;
    if (detail.isEmpty) {
      detailIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.memoryDetailRequired,
      );
    } else if (detail.length > 5000) {
      detailIssue = const OwnerSessionIssue(
        OwnerSessionIssueKind.memoryDetailTooLong,
      );
    }
    if (labelIssue != null || detailIssue != null) {
      if (!_disposed) {
        _memoryLabelIssue = labelIssue;
        _memoryDetailIssue = detailIssue;
        _memorySaveIssue = null;
        _memoryRetryAvailable = false;
        _notify();
      }
      return OwnerSessionActionResult.failure(labelIssue ?? detailIssue!);
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.memoryMutation,
    );
    if (!decision.isAllowed) {
      return _failMemorySave(_issueForDecision(decision), retryAvailable: true);
    }
    _isSavingMemory = true;
    _memoryLabelIssue = null;
    _memoryDetailIssue = null;
    _memorySaveIssue = null;
    _memoryRetryAvailable = false;
    _memorySavedNotice = false;
    _notify();
    try {
      await coreClient.createMemory(
        ConfirmedMemoryCreateRequest(
          label: label,
          detailText: detail,
          sourceOwnerSessionId: sessionId,
        ),
      );
      if (_disposed) {
        return const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.generic),
        );
      }
      _clearMemoryPrompt();
      _memorySavedNotice = true;
      _notify();
      return const OwnerSessionActionResult.success();
    } on CoreApiException catch (error) {
      return _failMemorySave(_issueForCore(error), retryAvailable: true);
    } on CoreTransportException {
      return _failMemorySave(
        const OwnerSessionIssue(OwnerSessionIssueKind.network),
        retryAvailable: true,
      );
    } on CoreProtocolException {
      return _failMemorySave(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } on ContractValidationException {
      return _failMemorySave(
        const OwnerSessionIssue(OwnerSessionIssueKind.unexpectedResponse),
        retryAvailable: true,
      );
    } catch (_) {
      return _failMemorySave(
        const OwnerSessionIssue(OwnerSessionIssueKind.generic),
        retryAvailable: true,
      );
    } finally {
      _isSavingMemory = false;
      _notify();
    }
  }

  /// Retries the failed `C-043` confirmation with the kept unconfirmed draft.
  Future<OwnerSessionActionResult> retrySaveMemory() {
    if (!_memoryRetryAvailable || _isSavingMemory) {
      return Future<OwnerSessionActionResult>.value(
        const OwnerSessionActionResult.failure(
          OwnerSessionIssue(OwnerSessionIssueKind.busy),
        ),
      );
    }
    return saveMemory();
  }

  OwnerSessionActionResult _failMemorySave(
    OwnerSessionIssue issue, {
    required bool retryAvailable,
  }) {
    if (!_disposed) {
      _memorySaveIssue = issue;
      _memoryRetryAvailable = retryAvailable;
      _notify();
    }
    return OwnerSessionActionResult.failure(issue);
  }

  void _clearMemoryPrompt() {
    _hasMemoryPrompt = false;
    _memoryLabelDraft = '';
    _memoryDetailDraft = '';
    _memoryLabelIssue = null;
    _memoryDetailIssue = null;
    _memorySaveIssue = null;
    _memoryRetryAvailable = false;
  }

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  OwnerSessionIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const OwnerSessionIssue(
        OwnerSessionIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const OwnerSessionIssue(
        OwnerSessionIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const OwnerSessionIssue(
        OwnerSessionIssueKind.reconciliationFailed,
      ),
      null => const OwnerSessionIssue(OwnerSessionIssueKind.generic),
    };
  }

  OwnerSessionIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const OwnerSessionIssue(OwnerSessionIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const OwnerSessionIssue(OwnerSessionIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const OwnerSessionIssue(OwnerSessionIssueKind.notFound);
    }
    if (error.isConflict) {
      return const OwnerSessionIssue(OwnerSessionIssueKind.conflict);
    }
    if (error.isThrottled) {
      return OwnerSessionIssue(
        OwnerSessionIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.isRetryable) {
      return const OwnerSessionIssue(OwnerSessionIssueKind.serviceUnavailable);
    }
    return const OwnerSessionIssue(OwnerSessionIssueKind.generic);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    super.dispose();
  }
}
