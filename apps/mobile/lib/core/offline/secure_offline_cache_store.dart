/// Persistent key-value backing for the display-only offline cache.
///
/// The cache holds display read-view payloads only; credentials and auth
/// artifacts are rejected before reaching this store (`apps/mobile/AGENTS.md`
/// offline and reconciliation invariant).
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'offline_cache.dart';

class SecureOfflineCacheStore implements OfflineCacheStore {
  SecureOfflineCacheStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _prefix = 'envoy.offline_cache.';

  String _key(String key) => '$_prefix$key';

  @override
  Future<void> write(String key, String value) {
    return _storage.write(key: _key(key), value: value);
  }

  @override
  Future<String?> read(String key) {
    return _storage.read(key: _key(key));
  }

  @override
  Future<void> delete(String key) {
    return _storage.delete(key: _key(key));
  }

  @override
  Future<void> clear() async {
    final Map<String, String> entries = await _storage.readAll();
    final List<String> keys = entries.keys
        .where((String key) => key.startsWith(_prefix))
        .toList(growable: false);
    for (final String key in keys) {
      await _storage.delete(key: key);
    }
  }
}
