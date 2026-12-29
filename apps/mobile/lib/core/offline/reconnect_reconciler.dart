/// Reconnect reconciliation seam.
///
/// On reconnect the reconciler refreshes read views and only then enables
/// server-owned writes; it never queues or auto-retries a write and never
/// confirms a server-owned state change optimistically.
library;

import 'dart:async';

import 'connectivity.dart';
import 'offline_policy.dart';

class ReconnectReconciler {
  ReconnectReconciler({
    required this.connectivity,
    required this.refreshReadViews,
    this.policy = const OfflinePolicy(),
  }) {
    _state = connectivity.current == ConnectionStatus.online
        ? OfflineReconciliationState.reconciling
        : OfflineReconciliationState.offline;
  }

  final ConnectivityMonitor connectivity;
  final Future<void> Function() refreshReadViews;
  final OfflinePolicy policy;
  final StreamController<OfflineReconciliationState> _states =
      StreamController<OfflineReconciliationState>.broadcast(sync: true);

  late OfflineReconciliationState _state;
  StreamSubscription<ConnectionStatus>? _subscription;
  Future<void>? _reconcileInFlight;
  bool _disposed = false;

  OfflineReconciliationState get state => _state;

  ConnectionStatus get connection => connectivity.current;

  /// True only after a reconnect refresh completed while online.
  bool get isReconciled =>
      _state == OfflineReconciliationState.ready &&
      connectivity.current == ConnectionStatus.online;

  Stream<OfflineReconciliationState> get states => _states.stream;

  /// Subscribes to connectivity changes and reconciles immediately when
  /// already online. Idempotent.
  Future<void> start() async {
    if (_disposed) {
      throw StateError('ReconnectReconciler has been disposed.');
    }
    _subscription ??= connectivity.changes.listen((ConnectionStatus status) {
      if (_disposed) {
        return;
      }
      unawaited(_onConnectivityChanged(status));
    });
    if (connectivity.current == ConnectionStatus.online) {
      await reconcileNow();
    }
  }

  Future<void> _onConnectivityChanged(ConnectionStatus status) async {
    if (status == ConnectionStatus.offline) {
      _setState(OfflineReconciliationState.offline);
      return;
    }
    await reconcileNow();
  }

  /// Refreshes read views before server-owned writes are enabled. Concurrent
  /// calls share one refresh.
  Future<void> reconcileNow() async {
    if (_disposed) {
      return;
    }
    final Future<void>? existing = _reconcileInFlight;
    if (existing != null) {
      await existing;
      return;
    }
    if (connectivity.current == ConnectionStatus.offline) {
      _setState(OfflineReconciliationState.offline);
      return;
    }
    late final Future<void> future;
    future = _performReconcile().whenComplete(() {
      if (identical(_reconcileInFlight, future)) {
        _reconcileInFlight = null;
      }
    });
    _reconcileInFlight = future;
    await future;
  }

  Future<void> _performReconcile() async {
    _setState(OfflineReconciliationState.reconciling);
    try {
      await refreshReadViews();
    } catch (_) {
      if (!_disposed) {
        _setState(OfflineReconciliationState.failed);
      }
      return;
    }
    if (_disposed) {
      return;
    }
    _setState(
      connectivity.current == ConnectionStatus.online
          ? OfflineReconciliationState.ready
          : OfflineReconciliationState.offline,
    );
  }

  /// Evaluates a write against current connectivity and reconciliation state.
  OfflineWriteDecision checkAction(OfflineActionKind kind) {
    return policy.check(
      kind: kind,
      connection: connectivity.current,
      reconciliation: _state,
    );
  }

  void _setState(OfflineReconciliationState next) {
    if (_state == next) {
      return;
    }
    _state = next;
    if (!_states.isClosed) {
      _states.add(next);
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _subscription?.cancel();
    _subscription = null;
    await _states.close();
  }
}
