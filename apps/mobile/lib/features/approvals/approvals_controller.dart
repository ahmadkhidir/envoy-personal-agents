/// State controller for Screen 8 `/approvals`
/// (`docs/Envoy/screens/08-approvals.md`; `FEAT-007`;
/// `docs/Envoy/user-flow/04-approve-and-inspect-connected-action.md`;
/// `C-045`, `C-046`).
///
/// Owns the pending/decided request list, the pending badge count, the exact
/// request overlay state, approval decisions, display-only offline cache, and
/// reconnect reconciliation. Every decision requires connectivity and
/// reconciled server state; failures leave the request pending and never
/// confirm a server-owned change optimistically.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';

/// Approval request list tabs declared on Screen 8.
enum ApprovalsTab { pending, decided }

/// Structured failure categories rendered with feature-local copy.
enum ApprovalsIssueKind {
  offline,
  awaitingRefresh,
  reconciliationFailed,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  notFound,
  alreadyDecided,
  throttled,
  busy,
  notPending,
  generic,
}

/// One failure surfaced inline on the list or inside the overlay.
@immutable
class ApprovalsIssue {
  const ApprovalsIssue(this.kind, {this.retryAfterSeconds});

  final ApprovalsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one owner decision. Failures never mutate server-owned state.
@immutable
class ApprovalActionResult {
  const ApprovalActionResult.success() : isSuccess = true, issue = null;

  const ApprovalActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final ApprovalsIssue? issue;
}

/// Success feedback queued after the server confirms a recorded decision.
enum ApprovalsFeedbackKind { approved, denied }

@immutable
class ApprovalsFeedback {
  const ApprovalsFeedback(this.kind);

  final ApprovalsFeedbackKind kind;
}

/// Drives every Screen 8 state without navigation.
class ApprovalsController extends ChangeNotifier {
  ApprovalsController({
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

  static const String _cacheKey = 'approvals.requests.v1';

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;
  Future<void>? _refreshInFlight;

  List<ApprovalRequestView> _items = <ApprovalRequestView>[];
  int _pendingCount = 0;
  ApprovalsTab _selectedTab = ApprovalsTab.pending;
  bool _isInitialLoading = true;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _requiresReauth = false;
  ApprovalsIssue? _loadIssue;

  String? _overlayRequestId;
  ApprovalRequestView? _overlayView;
  bool _detailLoading = false;
  int _detailEpoch = 0;
  ApprovalsIssue? _detailIssue;
  bool _isDeciding = false;
  ApprovalDecision? _decidingDecision;
  ApprovalDecision? _lastDecision;
  ApprovalsIssue? _decisionIssue;
  final List<ApprovalsFeedback> _feedbackQueue = <ApprovalsFeedback>[];

  // ---------------------------------------------------------------------------
  // List state
  // ---------------------------------------------------------------------------

  ApprovalsTab get selectedTab => _selectedTab;
  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isInitialLoading => _isInitialLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoading => _isInitialLoading || _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get requiresReauth => _requiresReauth;
  ApprovalsIssue? get loadIssue => _loadIssue;

  /// Pending count for the app-shell Approvals badge (`C-045` pendingCount).
  int get pendingCount => _pendingCount;

  /// Every loaded request in server-derived order.
  List<ApprovalRequestView> get allRequests =>
      List<ApprovalRequestView>.unmodifiable(_items);

  /// Pending requests, newest first.
  List<ApprovalRequestView> get pendingRequests =>
      List<ApprovalRequestView>.unmodifiable(
        _sorted(
          _items.where(
            (ApprovalRequestView view) =>
                view.approvalRequest.status == ApprovalRequestStatus.pending,
          ),
        ),
      );

  /// Approved and denied requests, most recent decision first.
  List<ApprovalRequestView> get decidedRequests =>
      List<ApprovalRequestView>.unmodifiable(
        _sorted(
          _items.where(
            (ApprovalRequestView view) =>
                view.approvalRequest.status != ApprovalRequestStatus.pending,
          ),
          byDecisionTime: true,
        ),
      );

  /// Requests visible under the selected tab.
  List<ApprovalRequestView> get visibleRequests =>
      _selectedTab == ApprovalsTab.pending ? pendingRequests : decidedRequests;

  bool get hasAnyRequests => _items.isNotEmpty;

  /// Approval request overlay state.
  bool get isOverlayOpen => _overlayRequestId != null;
  String? get overlayRequestId => _overlayRequestId;
  ApprovalRequestView? get overlayView => _overlayView;
  bool get isDetailLoading => _detailLoading;
  ApprovalsIssue? get detailIssue => _detailIssue;
  bool get isDeciding => _isDeciding;
  ApprovalDecision? get decidingDecision => _decidingDecision;
  ApprovalDecision? get lastDecision => _lastDecision;
  ApprovalsIssue? get decisionIssue => _decisionIssue;

  /// Offline policy decision for recording an approval decision.
  OfflineWriteDecision get approvalDecisionWrite =>
      writeDecision(OfflineActionKind.approvalDecision);

  /// Whether the overlay may submit approve/deny right now.
  bool get canSubmitDecision =>
      !_isDeciding &&
      !_detailLoading &&
      _detailIssue == null &&
      _overlayView?.approvalRequest.status == ApprovalRequestStatus.pending &&
      _decisionIssue?.kind != ApprovalsIssueKind.alreadyDecided &&
      approvalDecisionWrite.isAllowed;

  /// Whether a recorded decision is pending retry after a failure.
  bool get canRetryDecision =>
      _decisionIssue != null &&
      _decisionIssue!.kind != ApprovalsIssueKind.alreadyDecided &&
      _lastDecision != null &&
      !_isDeciding &&
      _overlayView?.approvalRequest.status == ApprovalRequestStatus.pending &&
      approvalDecisionWrite.isAllowed;

  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  /// Consumes one queued feedback item, or null when none is pending.
  ApprovalsFeedback? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  void selectTab(ApprovalsTab tab) {
    if (_selectedTab == tab) {
      return;
    }
    _selectedTab = tab;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads approval requests once; safe to call repeatedly.
  Future<void> initialize() {
    return _initializeFuture ??= _load();
  }

  /// Reloads from Core Service (inline retry or reconnect reconciliation).
  Future<void> refresh() {
    final Future<void>? existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _load().whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
    _refreshInFlight = future;
    return future;
  }

  Future<void> _load() async {
    if (_disposed) {
      return;
    }
    final bool initial = !_hasLoaded;
    if (initial) {
      _isInitialLoading = true;
    } else {
      _isRefreshing = true;
    }
    _loadIssue = null;
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final ApprovalRequestPage page = await coreClient.listApprovals();
      if (_disposed) {
        return;
      }
      _items = _dedupe(page.items);
      _pendingCount = page.pendingCount;
      _hasLoaded = true;
      _loadIssue = null;
      _requiresReauth = false;
      _reconciliationState = OfflineReconciliationState.ready;
      await _saveCache();
      if (_disposed) {
        return;
      }
    } on CoreApiException catch (error) {
      _handleLoadFailure(_issueForCore(error));
    } on CoreTransportException {
      _handleLoadFailure(const ApprovalsIssue(ApprovalsIssueKind.network));
    } on CoreProtocolException {
      _handleLoadFailure(
        const ApprovalsIssue(ApprovalsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(const ApprovalsIssue(ApprovalsIssueKind.generic));
    } finally {
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
    }
  }

  void _handleLoadFailure(ApprovalsIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
    _requiresReauth = issue.kind == ApprovalsIssueKind.unauthorized;
    _reconciliationState = OfflineReconciliationState.failed;
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    final OfflineCacheEntry? entry = await cache.readReadView(_cacheKey);
    if (entry == null || _disposed) {
      return;
    }
    try {
      final Object? rawItems = entry.payload['items'];
      if (rawItems is! List) {
        return;
      }
      final List<ApprovalRequestView> parsed = <ApprovalRequestView>[
        for (final Object? raw in rawItems)
          ApprovalRequestView.fromJson(raw, contractId: 'C-045'),
      ];
      _items = _dedupe(parsed);
      final Object? rawPending = entry.payload['pendingCount'];
      _pendingCount = rawPending is int && rawPending >= 0
          ? rawPending
          : parsed
                .where(
                  (ApprovalRequestView view) =>
                      view.approvalRequest.status ==
                      ApprovalRequestStatus.pending,
                )
                .length;
      _hasLoaded = true;
      _loadIssue = null;
      _requiresReauth = false;
    } on ContractValidationException {
      // A malformed cache is ignored; live state stays unavailable.
    } catch (_) {
      // The display-only cache never breaks the screen.
    }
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
          'items': _items
              .map((ApprovalRequestView view) => view.toJson())
              .toList(growable: false),
          'pendingCount': _pendingCount,
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks server state.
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
  // Overlay detail and decision
  // ---------------------------------------------------------------------------

  /// Opens the exact approval request overlay and loads its C-046 detail.
  ///
  /// Offline uses the cached list view read-only without a network request.
  Future<void> openApproval(ApprovalRequestView view) async {
    if (_disposed) {
      return;
    }
    final String id = view.approvalRequest.id;
    final int epoch = ++_detailEpoch;
    _overlayRequestId = id;
    _overlayView = _viewById(id) ?? view;
    _detailIssue = null;
    _decisionIssue = null;
    _lastDecision = null;
    _isDeciding = false;
    _decidingDecision = null;
    if (_connection == ConnectionStatus.offline) {
      _detailLoading = false;
      _notify();
      return;
    }
    _detailLoading = true;
    _notify();
    await _loadDetail(id, epoch: epoch);
  }

  /// Retries loading the open request detail after an overlay load failure.
  Future<void> retryDetail() async {
    if (_disposed) {
      return;
    }
    final String? id = _overlayRequestId;
    if (id == null || _isDeciding) {
      return;
    }
    if (_connection == ConnectionStatus.offline) {
      _detailLoading = false;
      _detailIssue = null;
      _notify();
      return;
    }
    final int epoch = ++_detailEpoch;
    _detailLoading = true;
    _detailIssue = null;
    _notify();
    await _loadDetail(id, epoch: epoch);
  }

  Future<void> _loadDetail(String id, {required int epoch}) async {
    try {
      final ApprovalRequestView detail = await coreClient.getApproval(id);
      if (_disposed || epoch != _detailEpoch || _overlayRequestId != id) {
        return;
      }
      _applyView(detail);
      await _saveCache();
      _overlayView = detail;
      _detailLoading = false;
      _detailIssue = null;
      _notify();
    } on CoreApiException catch (error) {
      _handleDetailFailure(id, epoch, _issueForCore(error));
    } on CoreTransportException {
      _handleDetailFailure(
        id,
        epoch,
        const ApprovalsIssue(ApprovalsIssueKind.network),
      );
    } on CoreProtocolException {
      _handleDetailFailure(
        id,
        epoch,
        const ApprovalsIssue(ApprovalsIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleDetailFailure(
        id,
        epoch,
        const ApprovalsIssue(ApprovalsIssueKind.generic),
      );
    }
  }

  void _handleDetailFailure(String id, int epoch, ApprovalsIssue issue) {
    if (_disposed || epoch != _detailEpoch || _overlayRequestId != id) {
      return;
    }
    _detailLoading = false;
    _detailIssue = issue;
    _requiresReauth =
        _requiresReauth || issue.kind == ApprovalsIssueKind.unauthorized;
    _notify();
  }

  /// Cancels the overlay without recording a decision.
  void closeOverlay() {
    if (_isDeciding || _overlayRequestId == null) {
      return;
    }
    _detailEpoch++;
    _clearOverlay();
    _notify();
  }

  /// Records approve or deny through `C-046 PATCH /approvals/{id}`.
  Future<ApprovalActionResult> submitDecision(ApprovalDecision decision) async {
    if (_disposed) {
      return const ApprovalActionResult.failure(
        ApprovalsIssue(ApprovalsIssueKind.generic),
      );
    }
    final String? id = _overlayRequestId;
    final ApprovalRequestView? view = _overlayView;
    if (id == null || view == null) {
      return const ApprovalActionResult.failure(
        ApprovalsIssue(ApprovalsIssueKind.notFound),
      );
    }
    if (_isDeciding) {
      return const ApprovalActionResult.failure(
        ApprovalsIssue(ApprovalsIssueKind.busy),
      );
    }
    if (_detailLoading || _detailIssue != null) {
      return const ApprovalActionResult.failure(
        ApprovalsIssue(ApprovalsIssueKind.awaitingRefresh),
      );
    }
    if (view.approvalRequest.status != ApprovalRequestStatus.pending) {
      const ApprovalsIssue issue = ApprovalsIssue(
        ApprovalsIssueKind.notPending,
      );
      _decisionIssue = issue;
      _notify();
      return const ApprovalActionResult.failure(issue);
    }
    final OfflineWriteDecision write = approvalDecisionWrite;
    if (!write.isAllowed) {
      return ApprovalActionResult.failure(_issueForDecision(write));
    }
    _isDeciding = true;
    _decidingDecision = decision;
    _lastDecision = decision;
    _decisionIssue = null;
    _notify();
    try {
      final ApprovalDecisionResult result = await coreClient.decideApproval(
        id,
        ApprovalDecisionRequest(decision: decision),
      );
      if (_disposed) {
        return const ApprovalActionResult.failure(
          ApprovalsIssue(ApprovalsIssueKind.generic),
        );
      }
      final ApprovalRequestView updated = ApprovalRequestView(
        approvalRequest: result.approvalRequest,
        requester: view.requester,
        sourceAvailable: view.sourceAvailable,
        connectedAction: result.connectedAction ?? view.connectedAction,
      );
      _applyView(updated);
      await _saveCache();
      _feedbackQueue.add(
        ApprovalsFeedback(
          decision == ApprovalDecision.approve
              ? ApprovalsFeedbackKind.approved
              : ApprovalsFeedbackKind.denied,
        ),
      );
      _detailEpoch++;
      _clearOverlay();
      _notify();
      return const ApprovalActionResult.success();
    } on CoreApiException catch (error) {
      final ApprovalsIssue issue = _issueForCore(error);
      _decisionIssue = issue;
      _requiresReauth =
          _requiresReauth || issue.kind == ApprovalsIssueKind.unauthorized;
      _notify();
      if (issue.kind == ApprovalsIssueKind.alreadyDecided) {
        await _reconcileAfterConflict(id);
      }
      return ApprovalActionResult.failure(issue);
    } on CoreTransportException {
      const ApprovalsIssue issue = ApprovalsIssue(ApprovalsIssueKind.network);
      _decisionIssue = issue;
      _notify();
      return const ApprovalActionResult.failure(issue);
    } on CoreProtocolException {
      const ApprovalsIssue issue = ApprovalsIssue(
        ApprovalsIssueKind.unexpectedResponse,
      );
      _decisionIssue = issue;
      _notify();
      return const ApprovalActionResult.failure(issue);
    } catch (_) {
      const ApprovalsIssue issue = ApprovalsIssue(ApprovalsIssueKind.generic);
      _decisionIssue = issue;
      _notify();
      return const ApprovalActionResult.failure(issue);
    } finally {
      if (!_disposed) {
        _isDeciding = false;
        _decidingDecision = null;
        _notify();
      }
    }
  }

  /// Retries the failed decision while the request stays pending.
  Future<ApprovalActionResult> retryDecision() {
    final ApprovalDecision? decision = _lastDecision;
    if (decision == null) {
      return Future<ApprovalActionResult>.value(
        const ApprovalActionResult.failure(
          ApprovalsIssue(ApprovalsIssueKind.generic),
        ),
      );
    }
    return submitDecision(decision);
  }

  Future<void> _reconcileAfterConflict(String id) async {
    try {
      final ApprovalRequestView detail = await coreClient.getApproval(id);
      if (_disposed) {
        return;
      }
      _applyView(detail);
      await _saveCache();
      if (_overlayRequestId == id) {
        _overlayView = detail;
      }
      _notify();
    } catch (_) {
      // The conflict notice already explains that the request was decided.
    }
  }

  void _applyView(ApprovalRequestView updated) {
    final String id = updated.approvalRequest.id;
    final ApprovalRequestView? previous = _viewById(id);
    final bool wasPending =
        previous?.approvalRequest.status == ApprovalRequestStatus.pending;
    final bool isPending =
        updated.approvalRequest.status == ApprovalRequestStatus.pending;
    if (wasPending && !isPending && _pendingCount > 0) {
      _pendingCount--;
    } else if (!wasPending && isPending && previous != null) {
      _pendingCount++;
    }
    final List<ApprovalRequestView> next = List<ApprovalRequestView>.of(_items);
    final int index = next.indexWhere(
      (ApprovalRequestView view) => view.approvalRequest.id == id,
    );
    if (index >= 0) {
      next[index] = updated;
    } else {
      next.insert(0, updated);
    }
    _items = next;
  }

  ApprovalRequestView? _viewById(String id) {
    for (final ApprovalRequestView view in _items) {
      if (view.approvalRequest.id == id) {
        return view;
      }
    }
    return null;
  }

  void _clearOverlay() {
    _overlayRequestId = null;
    _overlayView = null;
    _detailLoading = false;
    _detailIssue = null;
    _decisionIssue = null;
    _lastDecision = null;
    _decidingDecision = null;
    _isDeciding = false;
  }

  List<ApprovalRequestView> _dedupe(Iterable<ApprovalRequestView> views) {
    final Map<String, ApprovalRequestView> byId =
        <String, ApprovalRequestView>{};
    for (final ApprovalRequestView view in views) {
      byId[view.approvalRequest.id] = view;
    }
    return byId.values.toList(growable: false);
  }

  List<ApprovalRequestView> _sorted(
    Iterable<ApprovalRequestView> views, {
    bool byDecisionTime = false,
  }) {
    final List<ApprovalRequestView> list = views.toList();
    list.sort((ApprovalRequestView a, ApprovalRequestView b) {
      if (byDecisionTime) {
        final DateTime? aDecided = a.approvalRequest.decidedAt;
        final DateTime? bDecided = b.approvalRequest.decidedAt;
        if (aDecided != null && bDecided != null) {
          final int byTime = bDecided.compareTo(aDecided);
          if (byTime != 0) {
            return byTime;
          }
        }
      }
      final int byCreated = b.approvalRequest.createdAt.compareTo(
        a.approvalRequest.createdAt,
      );
      if (byCreated != 0) {
        return byCreated;
      }
      return a.approvalRequest.id.compareTo(b.approvalRequest.id);
    });
    return list;
  }

  // ---------------------------------------------------------------------------
  // Error mapping
  // ---------------------------------------------------------------------------

  ApprovalsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const ApprovalsIssue(
        ApprovalsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const ApprovalsIssue(
        ApprovalsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const ApprovalsIssue(
        ApprovalsIssueKind.reconciliationFailed,
      ),
      null => const ApprovalsIssue(ApprovalsIssueKind.generic),
    };
  }

  ApprovalsIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const ApprovalsIssue(ApprovalsIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const ApprovalsIssue(ApprovalsIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const ApprovalsIssue(ApprovalsIssueKind.notFound);
    }
    if (error.isConflict) {
      return const ApprovalsIssue(ApprovalsIssueKind.alreadyDecided);
    }
    if (error.isThrottled) {
      return ApprovalsIssue(
        ApprovalsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnprocessable) {
      return const ApprovalsIssue(ApprovalsIssueKind.generic);
    }
    if (error.isRetryable) {
      return const ApprovalsIssue(ApprovalsIssueKind.serviceUnavailable);
    }
    return const ApprovalsIssue(ApprovalsIssueKind.generic);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _detailEpoch++;
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }
}
