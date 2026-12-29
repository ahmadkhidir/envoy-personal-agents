/// Connectivity state seam for offline display and reconnect reconciliation
/// (`apps/mobile/AGENTS.md` offline and reconciliation invariant).
library;

import 'dart:async';

enum ConnectionStatus { online, offline }

/// App-level connectivity source; platform wiring lives outside the core.
abstract interface class ConnectivityMonitor {
  ConnectionStatus get current;

  /// Broadcast stream of connectivity transitions.
  Stream<ConnectionStatus> get changes;

  /// Re-checks connectivity and updates [current].
  Future<ConnectionStatus> check();
}

/// Deterministic connectivity monitor for tests and manual app wiring.
class ManualConnectivityMonitor implements ConnectivityMonitor {
  ManualConnectivityMonitor({
    ConnectionStatus initial = ConnectionStatus.online,
  }) : _current = initial;

  ConnectionStatus _current;
  final StreamController<ConnectionStatus> _changes =
      StreamController<ConnectionStatus>.broadcast(sync: true);

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _changes.stream;

  /// Sets connectivity and notifies listeners when the state changes.
  void setStatus(ConnectionStatus status) {
    if (_current == status) {
      return;
    }
    _current = status;
    _changes.add(status);
  }

  @override
  Future<ConnectionStatus> check() async => _current;

  Future<void> dispose() async {
    await _changes.close();
  }
}
