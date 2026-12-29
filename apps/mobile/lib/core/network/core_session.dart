/// Rotating Core Service owner session state (`NFR-017`).
library;

import 'dart:async';

import '../contracts/auth_contract_models.dart';
import 'session_store.dart';

/// Bearer and rotating refresh credentials held in memory by the app.
///
/// Tokens are transport-only and never logged; [toString] redacts them.
class CoreSession {
  const CoreSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.accountSession,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final AccountSession? accountSession;

  @override
  String toString() =>
      'CoreSession(expiresAt: ${expiresAt.toUtc().toIso8601String()}, '
      'sessionId: ${accountSession?.id ?? 'unknown'})';
}

/// Why a Core session ended locally.
enum CoreSessionEndReason {
  signedOut,
  expired,
  rotationRejected,
  accountDeleted,
  accountDeactivated,
  recoveryCompleted,
}

enum CoreSessionChangeKind { established, rotated, revoked }

/// One session lifecycle change for the app shell auth gate.
class CoreSessionChange {
  const CoreSessionChange({required this.kind, this.session, this.reason});

  final CoreSessionChangeKind kind;
  final CoreSession? session;
  final CoreSessionEndReason? reason;
}

/// Single app-level source for Core Service session state.
///
/// Session changes are broadcast synchronously so listeners (auth gate, push
/// registration, offline cache purge) observe rotation and revocation without
/// polling. It holds no account or feature state beyond the session tuple.
class CoreSessionManager {
  CoreSessionManager({CoreSession? initialSession, this.store})
    : _session = initialSession;

  CoreSession? _session;
  final CoreSessionStore? store;
  final StreamController<CoreSessionChange> _changes =
      StreamController<CoreSessionChange>.broadcast(sync: true);

  CoreSession? get session => _session;
  bool get isAuthenticated => _session != null;
  String? get accessToken => _session?.accessToken;
  String? get refreshToken => _session?.refreshToken;
  String? get accountSessionId => _session?.accountSession?.id;

  /// Broadcast stream of establish, rotate, and revoke events.
  Stream<CoreSessionChange> get changes => _changes.stream;

  /// Restores credentials saved by a previous launch, if any.
  ///
  /// Returns the restored session or null when none is stored or the platform
  /// secret store is unavailable.
  Future<CoreSession?> restore() async {
    final CoreSessionStore? store = this.store;
    if (store == null) {
      return _session;
    }
    CoreSession? restored;
    try {
      restored = await store.read();
    } catch (_) {
      return _session;
    }
    if (restored == null) {
      return _session;
    }
    if (_session != null) {
      return _session;
    }
    _session = restored;
    if (!_changes.isClosed) {
      _changes.add(
        CoreSessionChange(
          kind: CoreSessionChangeKind.established,
          session: restored,
        ),
      );
    }
    return restored;
  }

  /// Installs credentials returned by sign-up, sign-in, or continuation.
  void establish(CoreSession session) {
    _session = session;
    _persist(session);
    _changes.add(
      CoreSessionChange(
        kind: CoreSessionChangeKind.established,
        session: session,
      ),
    );
  }

  /// Replaces credentials after C-006 rotation, establishing a session when
  /// one was not held locally yet.
  void applyRotation(CoreSession session) {
    final bool hadSession = _session != null;
    _session = session;
    _persist(session);
    _changes.add(
      CoreSessionChange(
        kind: hadSession
            ? CoreSessionChangeKind.rotated
            : CoreSessionChangeKind.established,
        session: session,
      ),
    );
  }

  /// Clears credentials and notifies listeners when a session was present.
  void revoke({required CoreSessionEndReason reason}) {
    if (_session == null) {
      return;
    }
    _session = null;
    _clearPersisted();
    _changes.add(
      CoreSessionChange(kind: CoreSessionChangeKind.revoked, reason: reason),
    );
  }

  void _persist(CoreSession session) {
    final CoreSessionStore? store = this.store;
    if (store == null) {
      return;
    }
    unawaited(
      store.write(session).catchError((Object _) {
        // The in-memory session stays authoritative if secret storage fails.
      }),
    );
  }

  void _clearPersisted() {
    final CoreSessionStore? store = this.store;
    if (store == null) {
      return;
    }
    unawaited(
      store.clear().catchError((Object _) {
        // The in-memory session is already cleared; log-free best effort.
      }),
    );
  }

  Future<void> dispose() async {
    await _changes.close();
  }
}
