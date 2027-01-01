/// State controller for Screen 7 `/memory`
/// (`docs/Envoy/screens/07-memory.md`; `FEAT-010`; `C-043`, `C-044`).
///
/// Owns the active confirmed memory list, the blank and in-place correction
/// editor, the delete confirmation action, and the offline display cache.
/// Every server exchange goes through the typed Core Service client so no
/// created, corrected, or deleted detail is confirmed optimistically: failures
/// leave the previous list and detail unchanged and expose an inline retry.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';

/// Structured failure categories rendered with feature-local copy.
enum MemoryIssueKind {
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
  validation,
  labelRequired,
  detailRequired,
  labelTooLong,
  detailTooLong,
  busy,
  generic,
}

/// One failure surfaced inline on the Memory screen or inside an editor.
@immutable
class MemoryIssue {
  const MemoryIssue(this.kind, {this.retryAfterSeconds});

  final MemoryIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one server-owned Memory action.
@immutable
class MemoryActionResult {
  const MemoryActionResult.success() : isSuccess = true, issue = null;

  const MemoryActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final MemoryIssue? issue;
}

/// Success feedback queued after the server confirms a change.
enum MemoryFeedbackKind { added, corrected, deleted }

/// One queued success feedback item.
@immutable
class MemoryFeedback {
  const MemoryFeedback(this.kind, {this.label});

  final MemoryFeedbackKind kind;
  final String? label;
}

/// Drives every declared Screen 7 state without navigation.
class MemoryController extends ChangeNotifier {
  MemoryController({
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

  static const String _cacheKey = 'memory.list.v1';
  static const int labelMaxLength = 100;
  static const int detailMaxLength = 5000;

  final CoreServiceClient coreClient;
  final OfflineCache? offlineCache;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;

  List<ConfirmedMemory> _memories = <ConfirmedMemory>[];
  bool _isInitialLoading = true;
  bool _isRefreshing = false;
  bool _hasLoaded = false;
  bool _requiresReauth = false;
  MemoryIssue? _loadIssue;

  bool _isCreatingNew = false;
  String? _selectedMemoryId;
  String _labelDraft = '';
  String _detailDraft = '';
  bool _isSaving = false;
  MemoryIssue? _labelIssue;
  MemoryIssue? _detailIssue;
  MemoryIssue? _saveIssue;

  String? _deletingMemoryId;
  MemoryIssue? _deleteIssue;

  final List<MemoryFeedback> _feedbackQueue = <MemoryFeedback>[];

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get isInitialLoading => _isInitialLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoading => _isInitialLoading || _isRefreshing;
  bool get hasLoaded => _hasLoaded;
  bool get requiresReauth => _requiresReauth;
  MemoryIssue? get loadIssue => _loadIssue;

  /// Whether the load read can be retried right now.
  bool get canRetryLoad => !_disposed && !isLoading && !isOffline;

  /// Active confirmed details the personal agent carries across sessions.
  List<ConfirmedMemory> get memories =>
      List<ConfirmedMemory>.unmodifiable(_memories);

  bool get isEmpty => _hasLoaded && _memories.isEmpty;

  ConfirmedMemory? memoryById(String memoryId) {
    for (final ConfirmedMemory memory in _memories) {
      if (memory.id == memoryId) {
        return memory;
      }
    }
    return null;
  }

  bool get isCreatingNew => _isCreatingNew;
  String? get selectedMemoryId => _selectedMemoryId;
  bool get isEditorOpen => _isCreatingNew || _selectedMemoryId != null;

  /// The detail being corrected in place, when one is selected.
  ConfirmedMemory? get editingMemory {
    final String? id = _selectedMemoryId;
    if (id == null) {
      return null;
    }
    return memoryById(id);
  }

  String get labelDraft => _labelDraft;
  String get detailDraft => _detailDraft;
  MemoryIssue? get labelIssue => _labelIssue;
  MemoryIssue? get detailIssue => _detailIssue;
  MemoryIssue? get saveIssue => _saveIssue;
  bool get isSaving => _isSaving;

  String? get deletingMemoryId => _deletingMemoryId;
  MemoryIssue? get deleteIssue => _deleteIssue;
  bool get isDeleting => _deletingMemoryId != null;
  bool isMemoryDeleting(String memoryId) => _deletingMemoryId == memoryId;

  /// Offline policy decision for a memory write, including the block reason.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  /// Whether a server-owned memory write may be sent right now.
  bool canWrite(OfflineActionKind kind) => writeDecision(kind).isAllowed;

  /// Whether adding a new detail is available right now.
  bool get canStartCreate =>
      !_disposed &&
      !_isSaving &&
      !isDeleting &&
      canWrite(OfflineActionKind.memoryMutation);

  /// Whether selecting a detail for in-place correction is available.
  bool get canEditSelection =>
      !_disposed &&
      !_isSaving &&
      !isDeleting &&
      canWrite(OfflineActionKind.memoryMutation);

  /// Whether the open editor may submit to C-043 or C-044.
  bool get canSaveEditor =>
      !_disposed &&
      !_isSaving &&
      isEditorOpen &&
      canWrite(OfflineActionKind.memoryMutation);

  /// Whether the last editor save failure can be retried.
  bool get canRetrySave =>
      _saveIssue != null && !_isSaving && isEditorOpen && !isOffline;

  /// Consumes one queued feedback item, or null when none is pending.
  MemoryFeedback? takeFeedback() {
    if (_feedbackQueue.isEmpty) {
      return null;
    }
    return _feedbackQueue.removeAt(0);
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads active confirmed memory once; safe to call repeatedly.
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

  /// Retries the failed list read while keeping any existing detail.
  Future<void> retryLoad() {
    if (!canRetryLoad) {
      return Future<void>.value();
    }
    return refresh();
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
      await _loadCache();
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    try {
      final List<ConfirmedMemory> loaded = await coreClient.listMemories(
        status: ConfirmedMemoryStatus.active,
      );
      if (_disposed) {
        return;
      }
      _memories = <ConfirmedMemory>[
        for (final ConfirmedMemory memory in loaded)
          if (memory.status == ConfirmedMemoryStatus.active) memory,
      ];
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
      _handleLoadFailure(const MemoryIssue(MemoryIssueKind.network));
    } on CoreProtocolException {
      _handleLoadFailure(
        const MemoryIssue(MemoryIssueKind.unexpectedResponse),
      );
    } catch (_) {
      _handleLoadFailure(const MemoryIssue(MemoryIssueKind.generic));
    } finally {
      _isInitialLoading = false;
      _isRefreshing = false;
      _notify();
    }
  }

  void _handleLoadFailure(MemoryIssue issue) {
    if (_disposed) {
      return;
    }
    _loadIssue = issue;
    _requiresReauth = issue.kind == MemoryIssueKind.unauthorized;
    _reconciliationState = OfflineReconciliationState.failed;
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
    final List<ConfirmedMemory> cached = <ConfirmedMemory>[];
    try {
      final Object? rawMemories = entry.payload['memories'];
      if (rawMemories is List) {
        for (final Object? item in rawMemories) {
          final ConfirmedMemory memory = ConfirmedMemory.fromJson(
            item,
            contractId: 'C-043',
          );
          if (memory.status == ConfirmedMemoryStatus.active) {
            cached.add(memory);
          }
        }
      }
    } on ContractValidationException {
      _hasLoaded = false;
      return;
    }
    _memories = cached;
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
          'memories': _memories
              .map((ConfirmedMemory memory) => memory.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // The display-only cache is best effort and never blocks a server write.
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
  // Editor selection and drafts
  // ---------------------------------------------------------------------------

  /// Opens a blank memory editor for a new detail.
  void startCreate() {
    if (_isSaving) {
      return;
    }
    _isCreatingNew = true;
    _selectedMemoryId = null;
    _labelDraft = '';
    _detailDraft = '';
    _labelIssue = null;
    _detailIssue = null;
    _saveIssue = null;
    _notify();
  }

  /// Selects one active detail for in-place correction.
  void selectMemory(String memoryId) {
    if (_isSaving) {
      return;
    }
    final ConfirmedMemory? memory = memoryById(memoryId);
    if (memory == null) {
      return;
    }
    _isCreatingNew = false;
    _selectedMemoryId = memory.id;
    _labelDraft = memory.label;
    _detailDraft = memory.detailText;
    _labelIssue = null;
    _detailIssue = null;
    _saveIssue = null;
    _notify();
  }

  void updateLabelDraft(String value) {
    if (_labelDraft == value) {
      return;
    }
    _labelDraft = value;
    if (_labelIssue?.kind == MemoryIssueKind.labelRequired ||
        _labelIssue?.kind == MemoryIssueKind.labelTooLong) {
      _labelIssue = null;
    }
    _saveIssue = null;
    _notify();
  }

  void updateDetailDraft(String value) {
    if (_detailDraft == value) {
      return;
    }
    _detailDraft = value;
    if (_detailIssue?.kind == MemoryIssueKind.detailRequired ||
        _detailIssue?.kind == MemoryIssueKind.detailTooLong) {
      _detailIssue = null;
    }
    _saveIssue = null;
    _notify();
  }

  /// Closes the editor and discards unsaved text; the server detail is
  /// unchanged.
  void closeEditor() {
    if (_isSaving) {
      return;
    }
    _clearEditor();
    _notify();
  }

  void _clearEditor() {
    _isCreatingNew = false;
    _selectedMemoryId = null;
    _labelDraft = '';
    _detailDraft = '';
    _labelIssue = null;
    _detailIssue = null;
    _saveIssue = null;
  }

  /// Validates the open editor's label and detail against the C-043/C-044
  /// bounds. Empty values are refused before any request is sent.
  bool _validateEditor() {
    final String label = _labelDraft.trim();
    final String detail = _detailDraft.trim();
    if (label.isEmpty) {
      _labelIssue = const MemoryIssue(MemoryIssueKind.labelRequired);
    } else if (label.length > labelMaxLength) {
      _labelIssue = const MemoryIssue(MemoryIssueKind.labelTooLong);
    } else {
      _labelIssue = null;
    }
    if (detail.isEmpty) {
      _detailIssue = const MemoryIssue(MemoryIssueKind.detailRequired);
    } else if (detail.length > detailMaxLength) {
      _detailIssue = const MemoryIssue(MemoryIssueKind.detailTooLong);
    } else {
      _detailIssue = null;
    }
    return _labelIssue == null && _detailIssue == null;
  }

  // ---------------------------------------------------------------------------
  // Create and correct (C-043, C-044)
  // ---------------------------------------------------------------------------

  /// Saves the blank or corrected detail through C-043 or C-044.
  ///
  /// An empty label or detail is refused by UI validation; server failures
  /// keep the previous detail and drafts in place with an inline retry.
  Future<MemoryActionResult> saveEditor() async {
    if (_isSaving) {
      return const MemoryActionResult.failure(
        MemoryIssue(MemoryIssueKind.busy),
      );
    }
    if (!isEditorOpen) {
      return const MemoryActionResult.failure(
        MemoryIssue(MemoryIssueKind.generic),
      );
    }
    if (!_validateEditor()) {
      _notify();
      return MemoryActionResult.failure(_labelIssue ?? _detailIssue!);
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.memoryMutation,
    );
    if (!decision.isAllowed) {
      final MemoryIssue issue = _issueForDecision(decision);
      _saveIssue = issue;
      _notify();
      return MemoryActionResult.failure(issue);
    }
    final bool creating = _isCreatingNew;
    final String? editingId = _selectedMemoryId;
    final String label = _labelDraft.trim();
    final String detail = _detailDraft.trim();
    _isSaving = true;
    _saveIssue = null;
    _notify();
    try {
      final ConfirmedMemory saved;
      if (creating) {
        saved = await coreClient.createMemory(
          ConfirmedMemoryCreateRequest(label: label, detailText: detail),
        );
      } else {
        saved = await coreClient.updateMemory(
          editingId!,
          ConfirmedMemoryUpdateRequest(label: label, detailText: detail),
        );
      }
      if (_disposed) {
        return const MemoryActionResult.failure(
          MemoryIssue(MemoryIssueKind.generic),
        );
      }
      _upsertMemory(saved);
      _clearEditor();
      await _saveCache();
      _feedbackQueue.add(
        MemoryFeedback(
          creating ? MemoryFeedbackKind.added : MemoryFeedbackKind.corrected,
          label: saved.label,
        ),
      );
      _notify();
      return const MemoryActionResult.success();
    } on CoreApiException catch (error) {
      return _failSave(_mapSaveCoreError(error));
    } on CoreTransportException {
      return _failSave(const MemoryIssue(MemoryIssueKind.network));
    } on CoreProtocolException {
      return _failSave(
        const MemoryIssue(MemoryIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return _failSave(const MemoryIssue(MemoryIssueKind.generic));
    } finally {
      _isSaving = false;
      _notify();
    }
  }

  /// Retries the last failed editor save with the same drafts.
  Future<MemoryActionResult> retrySave() {
    if (_isSaving) {
      return Future<MemoryActionResult>.value(
        const MemoryActionResult.failure(
          MemoryIssue(MemoryIssueKind.busy),
        ),
      );
    }
    return saveEditor();
  }

  MemoryActionResult _failSave(MemoryIssue issue) {
    _saveIssue = issue;
    _notify();
    return MemoryActionResult.failure(issue);
  }

  void _upsertMemory(ConfirmedMemory saved) {
    final int index = _memories.indexWhere(
      (ConfirmedMemory memory) => memory.id == saved.id,
    );
    if (index == -1) {
      _memories = <ConfirmedMemory>[..._memories, saved];
    } else {
      final List<ConfirmedMemory> next = List<ConfirmedMemory>.of(_memories);
      next[index] = saved;
      _memories = next;
    }
  }

  // ---------------------------------------------------------------------------
  // Delete (C-044)
  // ---------------------------------------------------------------------------

  /// Deletes one remembered detail through C-044 only after its confirmation.
  ///
  /// A failed deletion keeps the detail active and returns the mapped issue so
  /// the confirmation overlay can show an inline retry.
  Future<MemoryActionResult> deleteMemory(String memoryId) async {
    if (isDeleting) {
      return const MemoryActionResult.failure(
        MemoryIssue(MemoryIssueKind.busy),
      );
    }
    final ConfirmedMemory? memory = memoryById(memoryId);
    if (memory == null) {
      _deleteIssue = const MemoryIssue(MemoryIssueKind.notFound);
      _notify();
      return const MemoryActionResult.failure(
        MemoryIssue(MemoryIssueKind.notFound),
      );
    }
    final OfflineWriteDecision decision = writeDecision(
      OfflineActionKind.memoryMutation,
    );
    if (!decision.isAllowed) {
      final MemoryIssue issue = _issueForDecision(decision);
      _deleteIssue = issue;
      _notify();
      return MemoryActionResult.failure(issue);
    }
    _deletingMemoryId = memoryId;
    _deleteIssue = null;
    _notify();
    try {
      final ConfirmedMemory deleted = await coreClient.deleteMemory(memoryId);
      if (_disposed) {
        return const MemoryActionResult.failure(
          MemoryIssue(MemoryIssueKind.generic),
        );
      }
      _memories = <ConfirmedMemory>[
        for (final ConfirmedMemory item in _memories)
          if (item.id != memoryId) item,
      ];
      if (_selectedMemoryId == memoryId) {
        _clearEditor();
      }
      await _saveCache();
      _feedbackQueue.add(
        MemoryFeedback(MemoryFeedbackKind.deleted, label: deleted.label),
      );
      _notify();
      return const MemoryActionResult.success();
    } on CoreApiException catch (error) {
      return _failDelete(_issueForCore(error));
    } on CoreTransportException {
      return _failDelete(const MemoryIssue(MemoryIssueKind.network));
    } on CoreProtocolException {
      return _failDelete(
        const MemoryIssue(MemoryIssueKind.unexpectedResponse),
      );
    } catch (_) {
      return _failDelete(const MemoryIssue(MemoryIssueKind.generic));
    } finally {
      _deletingMemoryId = null;
      _notify();
    }
  }

  MemoryActionResult _failDelete(MemoryIssue issue) {
    _deleteIssue = issue;
    _notify();
    return MemoryActionResult.failure(issue);
  }

  /// Clears a previous delete failure before opening a new confirmation.
  void clearDeleteIssue() {
    if (_deleteIssue == null) {
      return;
    }
    _deleteIssue = null;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Issue mapping
  // ---------------------------------------------------------------------------

  MemoryIssue _mapSaveCoreError(CoreApiException error) {
    if (error.isUnprocessable || error.statusCode == 400) {
      return const MemoryIssue(MemoryIssueKind.validation);
    }
    return _issueForCore(error);
  }

  MemoryIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const MemoryIssue(MemoryIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const MemoryIssue(MemoryIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const MemoryIssue(MemoryIssueKind.notFound);
    }
    if (error.isConflict) {
      return const MemoryIssue(MemoryIssueKind.conflict);
    }
    if (error.isThrottled) {
      return MemoryIssue(
        MemoryIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnprocessable) {
      return const MemoryIssue(MemoryIssueKind.validation);
    }
    if (error.isServerError || error.isRetryable) {
      return const MemoryIssue(MemoryIssueKind.serviceUnavailable);
    }
    return const MemoryIssue(MemoryIssueKind.generic);
  }

  MemoryIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const MemoryIssue(
        MemoryIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const MemoryIssue(
        MemoryIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const MemoryIssue(
        MemoryIssueKind.reconciliationFailed,
      ),
      null => const MemoryIssue(MemoryIssueKind.generic),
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
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    super.dispose();
  }
}
