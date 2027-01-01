/// State controller for Screen 2 `/sessions`
/// (`docs/Envoy/screens/02-owner-sessions.md`; `FEAT-003`; `C-025`, `C-026`).
///
/// Owns the owner session list, fresh-session creation, inline rename, and
/// delete confirmation mutations. Every server-owned change uses the typed
/// Core Service client, is never confirmed optimistically, and refreshes the
/// list read before reporting success. Offline reads come from the
/// display-only cache (`lib/core/offline/offline_cache.dart`) and keep every
/// server mutation disabled until reconnected and reconciled.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';

/// Structured failure categories rendered with feature-local copy.
enum OwnerSessionsIssueKind {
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
  titleRequired,
  titleTooLong,
  invalidRequest,
  busy,
  generic,
}

/// One failure surfaced inline on Screen 2 or inside its delete overlay.
@immutable
class OwnerSessionsIssue {
  const OwnerSessionsIssue(this.kind, {this.retryAfterSeconds});

  final OwnerSessionsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one session mutation. Failures never mutate server-owned state.
@immutable
class OwnerSessionsActionResult {
  const OwnerSessionsActionResult.success({this.session})
    : isSuccess = true,
      issue = null;

  const OwnerSessionsActionResult.failure(this.issue)
    : isSuccess = false,
      session = null;

  final bool isSuccess;
  final OwnerSessionsIssue? issue;

  /// The created or renamed session the server returned, when applicable.
  final OwnerSession? session;
}

/// Success feedback queued for presentation after the server confirms it.
enum OwnerSessionsFeedbackKind { renamed, deleted }

/// One queued success feedback item naming the affected session title.
@immutable
class OwnerSessionsFeedback {
  const OwnerSessionsFeedback(this.kind, {required this.title});

  final OwnerSessionsFeedbackKind kind;
  final String title;
}

/// Drives every Screen 2 state without navigation.
class OwnerSessionsController extends ChangeNotifier {
  OwnerSessionsController({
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
      _onConnectivityChanged,
    );
  }

  static const String _cacheKey = 'sessions.owner.v1';
  static const int _maxTitleLength = 100;

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  List<OwnerSession> _sessions = <OwnerSession>[];
  final Set<String> _deletingSessionIds = <String>{};
  final List<OwnerSessionsFeedback> _feedbackQueue = <OwnerSessionsFeedback>[];

  bool _isInitialLoading = true;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _requiresReauth = false;
  OwnerSessionsIssue? _loadIssue;

  bool _isCreating = false;
  OwnerSessionsIssue? _createIssue;

  String? _renamingSessionId;
  String _renameDraft = '';
  bool _isRenaming = false;
  OwnerSessionsIssue? _renameIssue;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  /// Loaded sessions in server order (newest activity first); deleted records
  /// never appear in the list (`C-025`, `FEAT-003`).
  List<OwnerSession> get sessions => List<OwnerSession>.unmodifiable(_sessions);

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isInitialLoading => _isInitialLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoading => _isInitialLoading || _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get requiresReauth => _requiresReauth;
  OwnerSessionsIssue? get loadIssue => _loadIssue;

  bool get isCreating => _isCreating;
  OwnerSessionsIssue? get createIssue => _createIssue;

  String? get renamingSessionId => _renamingSessionId;
  String get renameDraft => _renameDraft;
  bool get isRenaming => _isRenaming;
  OwnerSessionsIssue? get renameIssue => _renameIssue;

  /// True when a retry of the failed rename can be attempted right now.
  bool get canRetryRename =>
      _renameIssue != null && !_isRenaming && _renamingSessionId != null;

  /// True when a retry of the failed create can be attempted right now.
  bool get canRetryCreate => _createIssue != null && !_isCreating;

  OwnerSession? sessionById(String id) {
    for (final OwnerSession session in _sessions) {
      if (session.id == id) {
        return session;
      }
    }
    return null;
  }

  bool isDeleting(String id) => _deletingSessionIds.contains(id);

  /// Offline policy decision for an owner session write, with its block reason.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  /// Whether a server-owned write of [kind] may be sent right now.
  bool canWrite(OfflineActionKind kind) => writeDecision(kind).isAllowed;

  /// Consumes one queued feedback item, or null when none is pending.
  OwnerSessionsFeedback? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads owner sessions once; safe to call repeatedly.
  Future<void> initialize() {
    return _initializeFuture ??= _load(initial: true);
  }

  /// Reloads the owner session list from the Core Service.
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
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      _loadIssue = null;
      await _loadCache();
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final List<OwnerSession> items = await coreClient.listOwnerSessions();
      if (_disposed) {
        return;
      }
      _applySessions(items);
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
      _handleLoadFailure(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.network),
      );
    } on CoreProtocolException {
      _handleLoadFailure(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
      );
    } finally {
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
    }
  }

  void _handleLoadFailure(OwnerSessionsIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
    _reconciliationState = OfflineReconciliationState.failed;
  }

  void _applySessions(List<OwnerSession> items) {
    _sessions = items
        .where((OwnerSession item) => item.status != OwnerSessionStatus.deleted)
        .toList(growable: false);
    final String? renaming = _renamingSessionId;
    if (renaming != null && sessionById(renaming) == null) {
      _clearRenameState();
    }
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
    final List<OwnerSession> sessions = <OwnerSession>[];
    try {
      final Object? rawSessions = entry.payload['sessions'];
      if (rawSessions is! List) {
        _hasLoaded = false;
        return;
      }
      for (final Object? item in rawSessions) {
        final OwnerSession session = OwnerSession.fromJson(
          item,
          contractId: 'C-025',
        );
        if (session.status != OwnerSessionStatus.deleted) {
          sessions.add(session);
        }
      }
    } on ContractValidationException {
      _hasLoaded = false;
      return;
    }
    _sessions = List<OwnerSession>.unmodifiable(sessions);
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
          'sessions': _sessions
              .map((OwnerSession session) => session.toJson())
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
  // Fresh session creation (`C-025`)
  // ---------------------------------------------------------------------------

  /// Starts a fresh owner session (`C-025` `POST /owner-sessions`).
  ///
  /// The title is omitted so the Core Service defaults it from the first owner
  /// message. Success refreshes the session list before returning the created
  /// session for navigation to `/sessions/:id`.
  Future<OwnerSessionsActionResult> createSession() async {
    if (_isCreating) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    if (!decision.isAllowed) {
      final OwnerSessionsIssue issue = _issueForDecision(decision);
      _createIssue = issue;
      _notify();
      return OwnerSessionsActionResult.failure(issue);
    }
    _isCreating = true;
    _createIssue = null;
    _notify();
    try {
      final OwnerSession created = await coreClient.createOwnerSession(
        const OwnerSessionCreateRequest(),
      );
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      _upsertSession(created);
      await _refreshAfterMutation();
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      return OwnerSessionsActionResult.success(session: created);
    } on CoreApiException catch (error) {
      final OwnerSessionsIssue issue = _issueForCore(error);
      _createIssue = issue;
      return OwnerSessionsActionResult.failure(issue);
    } on CoreTransportException {
      const OwnerSessionsIssue issue = OwnerSessionsIssue(
        OwnerSessionsIssueKind.network,
      );
      _createIssue = issue;
      return const OwnerSessionsActionResult.failure(issue);
    } on CoreProtocolException {
      const OwnerSessionsIssue issue = OwnerSessionsIssue(
        OwnerSessionsIssueKind.unexpectedResponse,
      );
      _createIssue = issue;
      return const OwnerSessionsActionResult.failure(issue);
    } catch (_) {
      const OwnerSessionsIssue issue = OwnerSessionsIssue(
        OwnerSessionsIssueKind.generic,
      );
      _createIssue = issue;
      return const OwnerSessionsActionResult.failure(issue);
    } finally {
      _isCreating = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Inline rename (`C-026`)
  // ---------------------------------------------------------------------------

  /// Opens the inline rename composer for one session, starting from its
  /// current server title.
  void startRename(String ownerSessionId) {
    if (_isRenaming) {
      return;
    }
    final OwnerSession? session = sessionById(ownerSessionId);
    if (session == null) {
      return;
    }
    _renamingSessionId = ownerSessionId;
    _renameDraft = session.title;
    _renameIssue = null;
    _notify();
  }

  /// Updates the local rename draft without touching the session title.
  void updateRenameDraft(String value) {
    if (_renameDraft == value) {
      return;
    }
    _renameDraft = value;
    _renameIssue = null;
    _notify();
  }

  /// Closes the inline rename composer, discarding the local draft.
  void cancelRename() {
    if (_renamingSessionId == null && _renameIssue == null) {
      return;
    }
    _clearRenameState();
    _notify();
  }

  void _clearRenameState() {
    _renamingSessionId = null;
    _renameDraft = '';
    _isRenaming = false;
    _renameIssue = null;
  }

  /// Saves the rename through `C-026` `PATCH /owner-sessions/{id}`.
  ///
  /// A blank or overlong title is refused locally without a request. On
  /// failure the previous server title stays and the composer keeps the draft
  /// with an inline retry.
  Future<OwnerSessionsActionResult> saveRename() async {
    final String? id = _renamingSessionId;
    if (id == null) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.busy),
      );
    }
    if (_isRenaming) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.busy),
      );
    }
    final String title = _renameDraft.trim();
    if (title.isEmpty) {
      return _failRename(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.titleRequired),
      );
    }
    if (title.length > _maxTitleLength) {
      return _failRename(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.titleTooLong),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    if (!decision.isAllowed) {
      return _failRename(_issueForDecision(decision));
    }
    _isRenaming = true;
    _renameIssue = null;
    _notify();
    try {
      final OwnerSession updated = await coreClient.renameOwnerSession(
        id,
        OwnerSessionRenameRequest(title: title),
      );
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      _upsertSession(updated);
      await _refreshAfterMutation();
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      _clearRenameState();
      _feedbackQueue.add(
        OwnerSessionsFeedback(
          OwnerSessionsFeedbackKind.renamed,
          title: updated.title,
        ),
      );
      return OwnerSessionsActionResult.success(session: updated);
    } on CoreApiException catch (error) {
      return _failRename(_issueForCore(error));
    } on CoreTransportException {
      return _failRename(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.network),
      );
    } on CoreProtocolException {
      return _failRename(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return _failRename(
        const OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
      );
    } finally {
      _isRenaming = false;
      _notify();
    }
  }

  OwnerSessionsActionResult _failRename(OwnerSessionsIssue issue) {
    _renameIssue = issue;
    _notify();
    return OwnerSessionsActionResult.failure(issue);
  }

  // ---------------------------------------------------------------------------
  // Delete confirmation action (`C-026`)
  // ---------------------------------------------------------------------------

  /// Soft-deletes one owner session through `C-026`
  /// `DELETE /owner-sessions/{id}`.
  ///
  /// The session stays listed until the server confirms deletion and the
  /// refreshed read excludes it. A failure returns the issue so the delete
  /// confirmation keeps the session and offers retry.
  Future<OwnerSessionsActionResult> deleteSession(String ownerSessionId) async {
    if (_deletingSessionIds.contains(ownerSessionId)) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.busy),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.ownerSessionMutation,
    );
    if (!decision.isAllowed) {
      return OwnerSessionsActionResult.failure(_issueForDecision(decision));
    }
    final OwnerSession? target = sessionById(ownerSessionId);
    if (target == null) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.notFound),
      );
    }
    _deletingSessionIds.add(ownerSessionId);
    _notify();
    try {
      final OwnerSession deleted = await coreClient.deleteOwnerSession(
        ownerSessionId,
      );
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      _sessions = List<OwnerSession>.unmodifiable(
        _sessions.where((OwnerSession item) => item.id != ownerSessionId),
      );
      if (_renamingSessionId == ownerSessionId) {
        _clearRenameState();
      }
      await _refreshAfterMutation();
      if (_disposed) {
        return const OwnerSessionsActionResult.failure(
          OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
        );
      }
      _feedbackQueue.add(
        OwnerSessionsFeedback(
          OwnerSessionsFeedbackKind.deleted,
          title: target.title,
        ),
      );
      return OwnerSessionsActionResult.success(session: deleted);
    } on CoreApiException catch (error) {
      return OwnerSessionsActionResult.failure(_issueForCore(error));
    } on CoreTransportException {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.network),
      );
    } on CoreProtocolException {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return const OwnerSessionsActionResult.failure(
        OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
      );
    } finally {
      _deletingSessionIds.remove(ownerSessionId);
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Mutation refresh and error mapping
  // ---------------------------------------------------------------------------

  /// Refreshes the list read after a confirmed mutation so the server remains
  /// the authority for the rendered session list.
  Future<void> _refreshAfterMutation() async {
    try {
      final List<OwnerSession> items = await coreClient.listOwnerSessions();
      if (_disposed) {
        return;
      }
      _applySessions(items);
      _hasLoaded = true;
      _loadIssue = null;
      _requiresReauth = false;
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
      _loadIssue = const OwnerSessionsIssue(OwnerSessionsIssueKind.network);
      _reconciliationState = OfflineReconciliationState.failed;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionsIssue(
        OwnerSessionsIssueKind.unexpectedResponse,
      );
      _reconciliationState = OfflineReconciliationState.failed;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _loadIssue = const OwnerSessionsIssue(OwnerSessionsIssueKind.generic);
      _reconciliationState = OfflineReconciliationState.failed;
    }
    await _saveCache();
  }

  void _upsertSession(OwnerSession session) {
    if (session.status == OwnerSessionStatus.deleted) {
      _sessions = List<OwnerSession>.unmodifiable(
        _sessions.where((OwnerSession item) => item.id != session.id),
      );
      return;
    }
    final List<OwnerSession> next = List<OwnerSession>.of(_sessions);
    final int index = next.indexWhere(
      (OwnerSession item) => item.id == session.id,
    );
    if (index >= 0) {
      next[index] = session;
    } else {
      next.insert(0, session);
    }
    _sessions = List<OwnerSession>.unmodifiable(next);
  }

  OwnerSessionsIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized) {
      _requiresReauth = true;
      return const OwnerSessionsIssue(OwnerSessionsIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const OwnerSessionsIssue(OwnerSessionsIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const OwnerSessionsIssue(OwnerSessionsIssueKind.notFound);
    }
    if (error.isConflict) {
      return const OwnerSessionsIssue(OwnerSessionsIssueKind.conflict);
    }
    if (error.isThrottled) {
      return OwnerSessionsIssue(
        OwnerSessionsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnprocessable || error.statusCode == 400) {
      return const OwnerSessionsIssue(OwnerSessionsIssueKind.invalidRequest);
    }
    if (error.isServerError || error.statusCode == 408) {
      return const OwnerSessionsIssue(
        OwnerSessionsIssueKind.serviceUnavailable,
      );
    }
    return const OwnerSessionsIssue(OwnerSessionsIssueKind.generic);
  }

  OwnerSessionsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const OwnerSessionsIssue(
        OwnerSessionsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const OwnerSessionsIssue(
        OwnerSessionsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const OwnerSessionsIssue(
        OwnerSessionsIssueKind.reconciliationFailed,
      ),
      null => const OwnerSessionsIssue(OwnerSessionsIssueKind.generic),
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
    final StreamSubscription<ConnectionStatus>? subscription =
        _connectivitySubscription;
    _connectivitySubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
