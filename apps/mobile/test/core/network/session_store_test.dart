import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

CoreSession _session({String accessToken = 'access-1', String refreshToken = 'refresh-1'}) {
  return CoreSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: DateTime.utc(2027, 1, 1),
    accountSession: AccountSession(
      id: 'ses_1',
      accountId: 'acc_1',
      deviceLabel: 'Maya iPhone',
      platform: Platform.ios,
      lastActiveAt: DateTime.utc(2026, 12, 29, 9),
      status: AccountSessionStatus.active,
      createdAt: DateTime.utc(2026, 12, 29, 9),
      updatedAt: DateTime.utc(2026, 12, 29, 9),
    ),
  );
}

void main() {
  test('CoreSessionManager persists establish, rotation, and revocation '
      'through the injected store (C-006, NFR-017)', () async {
    final InMemoryCoreSessionStore store = InMemoryCoreSessionStore();
    final CoreSessionManager manager = CoreSessionManager(store: store);
    addTearDown(manager.dispose);

    final CoreSession initial = _session();
    manager.establish(initial);
    await Future<void>.delayed(Duration.zero);
    expect(store.writeCount, 1);
    final CoreSession? saved = await store.read();
    expect(saved?.accessToken, 'access-1');
    expect(saved?.refreshToken, 'refresh-1');
    expect(saved?.accountSession?.id, 'ses_1');

    final CoreSession rotated = _session(
      accessToken: 'access-2',
      refreshToken: 'refresh-2',
    );
    final List<CoreSessionChangeKind> changes = <CoreSessionChangeKind>[];
    final subscription = manager.changes.listen(
      (CoreSessionChange change) => changes.add(change.kind),
    );
    addTearDown(subscription.cancel);

    manager.applyRotation(rotated);
    await Future<void>.delayed(Duration.zero);
    expect(changes, <CoreSessionChangeKind>[CoreSessionChangeKind.rotated]);
    expect((await store.read())?.refreshToken, 'refresh-2');

    manager.revoke(reason: CoreSessionEndReason.signedOut);
    await Future<void>.delayed(Duration.zero);
    expect(store.clearCount, 1);
    expect(await store.read(), isNull);
    expect(manager.isAuthenticated, isFalse);
  });

  test('restore reinstates stored rotating credentials for a cold launch '
      '(NFR-017)', () async {
    final InMemoryCoreSessionStore store = InMemoryCoreSessionStore();
    await store.write(_session(accessToken: 'stored-a', refreshToken: 'stored-r'));

    final CoreSessionManager manager = CoreSessionManager(store: store);
    addTearDown(manager.dispose);
    final List<CoreSessionChangeKind> changes = <CoreSessionChangeKind>[];
    final subscription = manager.changes.listen(
      (CoreSessionChange change) => changes.add(change.kind),
    );
    addTearDown(subscription.cancel);

    final CoreSession? restored = await manager.restore();
    expect(restored?.accessToken, 'stored-a');
    expect(manager.isAuthenticated, isTrue);
    expect(changes, <CoreSessionChangeKind>[CoreSessionChangeKind.established]);
  });
}
