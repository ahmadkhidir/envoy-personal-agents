/// Display-only offline cache for read views.
///
/// The cache holds read DTO payloads for display while offline. It has no
/// mutation queue and never stores credentials, tokens, verification artifacts,
/// or provider references (`apps/mobile/AGENTS.md` credential boundary and
/// offline invariant).
library;

import 'dart:async';
import 'dart:convert';

/// One cached display read view.
class OfflineCacheEntry {
  OfflineCacheEntry({
    required this.key,
    required Map<String, Object?> payload,
    required this.cachedAt,
  }) : payload = Map<String, Object?>.unmodifiable(payload);

  final String key;
  final Map<String, Object?> payload;
  final DateTime cachedAt;
}

/// Persistent key-value backing for [OfflineCache]. Platform storage wires
/// this interface; tests use [InMemoryOfflineCacheStore].
abstract interface class OfflineCacheStore {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);
  Future<void> clear();
}

class InMemoryOfflineCacheStore implements OfflineCacheStore {
  final Map<String, String> _entries = <String, String>{};

  @override
  Future<void> write(String key, String value) async {
    _entries[key] = value;
  }

  @override
  Future<String?> read(String key) async => _entries[key];

  @override
  Future<void> delete(String key) async {
    _entries.remove(key);
  }

  @override
  Future<void> clear() async {
    _entries.clear();
  }
}

class OfflineCache {
  OfflineCache({required this.store, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final OfflineCacheStore store;
  final DateTime Function() _clock;

  static const Set<String> _forbiddenKeys = <String>{
    'pushtoken',
    'accesstoken',
    'refreshtoken',
    'identityassertion',
    'newcredential',
    'verificationcode',
    'mfachallengeid',
    'reacceptancetoken',
    'reactivationtoken',
    'secretreference',
    'providerreference',
    'password',
    'recoverycode',
  };

  /// Saves a read-view DTO for display while offline.
  Future<void> saveReadView({
    required String key,
    required Map<String, Object?> payload,
  }) async {
    if (key.isEmpty) {
      throw ArgumentError.value(key, 'key', 'Cache key must not be empty.');
    }
    _assertDisplaySafe(payload, path: 'payload');
    final String encoded = jsonEncode(<String, Object?>{
      'cachedAt': _clock().toUtc().toIso8601String(),
      'payload': payload,
    });
    await store.write(key, encoded);
  }

  /// Reads a cached read view, or null when absent or unreadable.
  Future<OfflineCacheEntry?> readReadView(String key) async {
    final String? raw = await store.read(key);
    if (raw == null) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await store.delete(key);
        return null;
      }
      final Object? cachedAtRaw = decoded['cachedAt'];
      final Object? payloadRaw = decoded['payload'];
      if (cachedAtRaw is! String || payloadRaw is! Map) {
        await store.delete(key);
        return null;
      }
      final DateTime? cachedAt = DateTime.tryParse(cachedAtRaw);
      if (cachedAt == null) {
        await store.delete(key);
        return null;
      }
      final Map<String, Object?> payload = <String, Object?>{};
      for (final MapEntry<Object?, Object?> entry in payloadRaw.entries) {
        if (entry.key is! String) {
          await store.delete(key);
          return null;
        }
        payload[entry.key! as String] = entry.value;
      }
      return OfflineCacheEntry(
        key: key,
        payload: payload,
        cachedAt: cachedAt.toUtc(),
      );
    } on FormatException {
      await store.delete(key);
      return null;
    }
  }

  Future<void> remove(String key) => store.delete(key);

  /// Clears cached views, for example on sign-out or account deletion.
  Future<void> clear() => store.clear();

  static void _assertDisplaySafe(Object? value, {required String path}) {
    if (value is Map) {
      for (final MapEntry<Object?, Object?> entry in value.entries) {
        final String key = entry.key is String
            ? (entry.key! as String).toLowerCase()
            : '';
        if (_forbiddenKeys.contains(key)) {
          throw ArgumentError.value(
            entry.key,
            '$path.${entry.key}',
            'Server credentials and auth artifacts must not enter the offline '
                'cache.',
          );
        }
        _assertDisplaySafe(entry.value, path: '$path.${entry.key}');
      }
    } else if (value is List) {
      for (var index = 0; index < value.length; index++) {
        _assertDisplaySafe(value[index], path: '$path[$index]');
      }
    } else if (value is! String &&
        value is! num &&
        value is! bool &&
        value != null) {
      throw ArgumentError.value(
        value.runtimeType,
        path,
        'Cached read views must be JSON-serializable.',
      );
    }
  }
}
