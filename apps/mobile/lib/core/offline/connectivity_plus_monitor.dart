/// `connectivity_plus`-backed [ConnectivityMonitor]
/// (`apps/mobile/AGENTS.md` offline and reconciliation invariant).
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'connectivity.dart';

class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor({
    Connectivity? connectivity,
    ConnectionStatus initial = ConnectionStatus.online,
  }) : _connectivity = connectivity ?? Connectivity(),
       _current = initial;

  final Connectivity _connectivity;
  ConnectionStatus _current;
  final StreamController<ConnectionStatus> _changes =
      StreamController<ConnectionStatus>.broadcast(sync: true);
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _started = false;
  bool _disposed = false;

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _changes.stream;

  /// Reads the current platform status and subscribes to radio transitions.
  Future<void> start() async {
    if (_disposed || _started) {
      return;
    }
    _started = true;
    try {
      _subscription = _connectivity.onConnectivityChanged.listen(
        (List<ConnectivityResult> results) {
          _update(_map(results));
        },
        onError: (Object _, StackTrace _) {
          // Keep the last known status when the platform stream errors.
        },
      );
    } on Object {
      // Keep the last known status when the platform stream is unavailable.
    }
    try {
      _update(_map(await _connectivity.checkConnectivity()));
    } on Object {
      // Keep the last known status when the platform channel is unavailable.
    }
  }

  @override
  Future<ConnectionStatus> check() async {
    try {
      _update(_map(await _connectivity.checkConnectivity()));
    } on Object {
      // Keep the last known status when the platform channel is unavailable.
    }
    return _current;
  }

  static ConnectionStatus _map(List<ConnectivityResult> results) {
    if (results.isEmpty) {
      return ConnectionStatus.offline;
    }
    final bool connected = results.any(
      (ConnectivityResult result) => result != ConnectivityResult.none,
    );
    return connected ? ConnectionStatus.online : ConnectionStatus.offline;
  }

  void _update(ConnectionStatus next) {
    if (_disposed || _current == next) {
      return;
    }
    _current = next;
    if (!_changes.isClosed) {
      _changes.add(next);
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _subscription?.cancel();
    _subscription = null;
    await _changes.close();
  }
}
