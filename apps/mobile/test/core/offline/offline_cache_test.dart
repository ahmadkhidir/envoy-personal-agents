import 'package:envoy/core/offline/offline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'saves and rereads display-only read views with the cache time',
    () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final DateTime now = DateTime.utc(2026, 12, 29, 9, 30);
      final OfflineCache cache = OfflineCache(store: store, clock: () => now);

      await cache.saveReadView(
        key: 'notifications/all',
        payload: <String, Object?>{
          'items': <Object?>[
            <String, Object?>{'id': 'n_1', 'summary': 'Needs approval'},
          ],
          'unreadCount': 1,
        },
      );

      final OfflineCacheEntry? entry = await cache.readReadView(
        'notifications/all',
      );
      expect(entry, isNotNull);
      expect(entry!.key, 'notifications/all');
      expect(entry.cachedAt, now);
      expect(entry.payload['unreadCount'], 1);
      expect(
        (entry.payload['items']! as List<Object?>).single,
        containsPair('id', 'n_1'),
      );

      expect(await cache.readReadView('missing'), isNull);
      await cache.remove('notifications/all');
      expect(await cache.readReadView('notifications/all'), isNull);
    },
  );

  test('refuses credentials, tokens, verification artifacts, and provider references', () async {
    final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
    final OfflineCache cache = OfflineCache(store: store);

    final List<Map<String, Object?>> forbiddenPayloads = <Map<String, Object?>>[
      <String, Object?>{'accessToken': 'secret'},
      <String, Object?>{'refreshToken': 'secret'},
      <String, Object?>{'identityAssertion': 'secret'},
      <String, Object?>{'newCredential': 'secret'},
      <String, Object?>{'verificationCode': '123456'},
      <String, Object?>{'mfaChallengeId': 'mfa_1'},
      <String, Object?>{'reacceptanceToken': 're_1'},
      <String, Object?>{'reactivationToken': 'react_1'},
      <String, Object?>{'providerReference': 'pm_ref'},
      <String, Object?>{'secretReference': 'secret/ref'},
      <String, Object?>{
        'items': <Object?>[
          <String, Object?>{
            'device': <String, Object?>{'pushToken': 'fcm-token'},
          },
        ],
      },
    ];
    for (final Map<String, Object?> payload in forbiddenPayloads) {
      await expectLater(
        cache.saveReadView(key: 'view', payload: payload),
        throwsArgumentError,
        reason: payload.keys.join(','),
      );
    }
    expect(await cache.readReadView('view'), isNull);
  });

  test('rejects empty keys and non-JSON payloads', () async {
    final OfflineCache cache = OfflineCache(store: InMemoryOfflineCacheStore());
    await expectLater(
      cache.saveReadView(key: '', payload: <String, Object?>{}),
      throwsArgumentError,
    );
    await expectLater(
      cache.saveReadView(
        key: 'view',
        payload: <String, Object?>{'when': DateTime.utc(2026)},
      ),
      throwsArgumentError,
    );
  });

  test('drops corrupt cache entries instead of surfacing them', () async {
    final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
    final OfflineCache cache = OfflineCache(store: store);

    await store.write('bad-json', '{not json');
    expect(await cache.readReadView('bad-json'), isNull);
    expect(await store.read('bad-json'), isNull);

    await store.write('bad-shape', '{"cachedAt":"not-a-date","payload":{}}');
    expect(await cache.readReadView('bad-shape'), isNull);
    expect(await store.read('bad-shape'), isNull);

    await store.write(
      'bad-payload',
      '{"cachedAt":"2026-12-29T09:00:00.000Z","payload":[]}',
    );
    expect(await cache.readReadView('bad-payload'), isNull);
  });

  test('clears cached views on sign-out or account deletion', () async {
    final OfflineCache cache = OfflineCache(store: InMemoryOfflineCacheStore());
    await cache.saveReadView(
      key: 'friends/all',
      payload: <String, Object?>{'items': <Object?>[]},
    );
    await cache.clear();
    expect(await cache.readReadView('friends/all'), isNull);
  });
}
