/// Persistent store for rotating Core Service session credentials
/// (`NFR-017`, `apps/mobile/AGENTS.md` credential boundary).
///
/// Production uses [SecureCoreSessionStore] backed by `flutter_secure_storage`.
/// Tests use [InMemoryCoreSessionStore] so no platform channel is touched.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../contracts/auth_contract_models.dart';
import 'core_session.dart';

/// Secret storage boundary for the active [CoreSession].
abstract interface class CoreSessionStore {
  Future<CoreSession?> read();

  Future<void> write(CoreSession session);

  Future<void> clear();
}

/// In-memory credential store for deterministic tests.
class InMemoryCoreSessionStore implements CoreSessionStore {
  CoreSession? _session;

  int writeCount = 0;
  int clearCount = 0;

  @override
  Future<CoreSession?> read() async => _session;

  @override
  Future<void> write(CoreSession session) async {
    _session = session;
    writeCount++;
  }

  @override
  Future<void> clear() async {
    _session = null;
    clearCount++;
  }
}

/// `flutter_secure_storage`-backed store for the rotating session tuple.
///
/// Access tokens, refresh tokens, and the account session are stored only in
/// the platform secret store and are never written to logs or the display-only
/// offline cache (`apps/mobile/AGENTS.md` credential boundary).
class SecureCoreSessionStore implements CoreSessionStore {
  SecureCoreSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _accessTokenKey = 'envoy.session.access_token';
  static const String _refreshTokenKey = 'envoy.session.refresh_token';
  static const String _expiresAtKey = 'envoy.session.expires_at';
  static const String _accountSessionKey = 'envoy.session.account_session';

  @override
  Future<CoreSession?> read() async {
    final String? accessToken = await _storage.read(key: _accessTokenKey);
    final String? refreshToken = await _storage.read(key: _refreshTokenKey);
    final String? expiresAtRaw = await _storage.read(key: _expiresAtKey);
    if (accessToken == null ||
        accessToken.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty ||
        expiresAtRaw == null) {
      return null;
    }
    final DateTime? expiresAt = DateTime.tryParse(expiresAtRaw);
    if (expiresAt == null) {
      await clear();
      return null;
    }
    AccountSession? accountSession;
    final String? accountSessionRaw = await _storage.read(
      key: _accountSessionKey,
    );
    if (accountSessionRaw != null && accountSessionRaw.isNotEmpty) {
      try {
        accountSession = AccountSession.fromJson(
          jsonDecode(accountSessionRaw),
          path: 'accountSession',
          contractId: 'C-006',
        );
      } on FormatException {
        await clear();
        return null;
      } catch (_) {
        await clear();
        return null;
      }
    }
    return CoreSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt.toUtc(),
      accountSession: accountSession,
    );
  }

  @override
  Future<void> write(CoreSession session) async {
    final AccountSession? accountSession = session.accountSession;
    if (accountSession == null) {
      await _storage.delete(key: _accountSessionKey);
    } else {
      await _storage.write(
        key: _accountSessionKey,
        value: jsonEncode(accountSession.toJson()),
      );
    }
    await _storage.write(key: _accessTokenKey, value: session.accessToken);
    await _storage.write(key: _refreshTokenKey, value: session.refreshToken);
    await _storage.write(
      key: _expiresAtKey,
      value: session.expiresAt.toUtc().toIso8601String(),
    );
  }

  @override
  Future<void> clear() async {
    await Future.wait<void>(<Future<void>>[
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _expiresAtKey),
      _storage.delete(key: _accountSessionKey),
    ]);
  }
}
