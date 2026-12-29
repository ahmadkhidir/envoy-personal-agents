import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/push/push.dart';
import 'package:flutter_test/flutter_test.dart';

import '../network/fake_core_transport.dart';
import 'fake_push_gateway.dart';

({
  CoreServiceClient client,
  FakeCoreTransport transport,
  CoreSessionManager sessions,
})
_harness(FakeCoreTransport transport) {
  final CoreSessionManager sessions = CoreSessionManager(
    initialSession: CoreSession(
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
      expiresAt: DateTime.utc(2027),
    ),
  );
  return (
    client: CoreServiceClient(
      baseUri: Uri.parse('https://api.test/v1'),
      transport: transport,
      sessionManager: sessions,
      correlationIdGenerator: () => 'corr-push',
    ),
    transport: transport,
    sessions: sessions,
  );
}

void main() {
  group('PushGateway and device registration (FEAT-013, C-052, C-053)', () {
    test(
      'denied permission sends no C-052 registration and reports unregistered',
      () async {
        final FakePushGateway push = FakePushGateway(
          requestedPermission: PushPermissionStatus.denied,
        );
        addTearDown(push.dispose);
        final FakeCoreTransport transport = FakeCoreTransport();
        final harness = _harness(transport);
        addTearDown(harness.sessions.dispose);
        final PushRegistrationCoordinator coordinator =
            PushRegistrationCoordinator(
              pushGateway: push,
              client: harness.client,
            );

        final PushRegistrationResult result = await coordinator
            .enableNotifications(platform: Platform.ios);
        expect(result.permission, PushPermissionStatus.denied);
        expect(result.permission.isAuthorized, isFalse);
        expect(result.isRegistered, isFalse);
        expect(push.requestPermissionCount, 1);
        expect(push.getTokenCount, 0);
        expect(transport.requests, isEmpty);
      },
    );

    test('missing provider token leaves no active registration', () async {
      final FakePushGateway push = FakePushGateway(
        requestedPermission: PushPermissionStatus.authorized,
        token: null,
      );
      addTearDown(push.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final harness = _harness(transport);
      addTearDown(harness.sessions.dispose);
      final PushRegistrationCoordinator coordinator =
          PushRegistrationCoordinator(
            pushGateway: push,
            client: harness.client,
          );

      final PushRegistrationResult result = await coordinator
          .enableNotifications(platform: Platform.android);
      expect(result.permission.isAuthorized, isTrue);
      expect(result.isRegistered, isFalse);
      expect(transport.requests, isEmpty);
    });

    test('granted permission registers the token through C-052 without keeping pushToken in the app view', () async {
      final FakePushGateway push = FakePushGateway(
        requestedPermission: PushPermissionStatus.provisional,
      );
      addTearDown(push.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final harness = _harness(transport);
      addTearDown(harness.sessions.dispose);
      final PushRegistrationCoordinator coordinator =
          PushRegistrationCoordinator(
            pushGateway: push,
            client: harness.client,
          );

      transport.enqueueJson(
        201,
        body: <String, Object?>{
          'id': 'dev_1',
          'accountId': 'acc_1',
          'platform': 'ios',
          'status': 'active',
          'createdAt': '2026-12-29T09:00:00.000Z',
          'updatedAt': '2026-12-29T09:00:00.000Z',
        },
      );
      final PushRegistrationResult result = await coordinator
          .enableNotifications(platform: Platform.ios);
      expect(result.permission, PushPermissionStatus.provisional);
      expect(result.isRegistered, isTrue);
      expect(result.registration?.id, 'dev_1');
      expect(result.registration?.status, DeviceRegistrationStatus.active);

      final CoreHttpRequest register = transport.requests.single;
      expect(register.method, CoreHttpMethod.post);
      expect(register.uri.path, '/v1/devices');
      expect(register.headers['Authorization'], 'Bearer access-1');
      expect(register.headers['X-Correlation-Id'], 'corr-push');
      expect(jsonBodyOf(register), <String, Object?>{
        'platform': 'ios',
        'pushToken': 'fcm-token-1',
      });
      expect(result.registration!.toJson().containsKey('pushToken'), isFalse);
    });

    test(
      'disableNotifications revokes C-053 before deleting the provider token',
      () async {
        final FakePushGateway push = FakePushGateway();
        addTearDown(push.dispose);
        final FakeCoreTransport transport = FakeCoreTransport();
        final harness = _harness(transport);
        addTearDown(harness.sessions.dispose);
        final PushRegistrationCoordinator coordinator =
            PushRegistrationCoordinator(
              pushGateway: push,
              client: harness.client,
            );

        transport.enqueue(CoreHttpResponse(statusCode: 204));
        await coordinator.disableNotifications('dev_1');
        expect(transport.requests.single.method, CoreHttpMethod.delete);
        expect(transport.requests.single.uri.path, '/v1/devices/dev_1');
        expect(push.deleteTokenCount, 1);
        expect(await push.getRegistrationToken(), isNull);

        final FakePushGateway failingPush = FakePushGateway();
        addTearDown(failingPush.dispose);
        transport.enqueueJson(
          404,
          body: errorJson(code: 'not_found', message: 'Device not found.'),
        );
        final PushRegistrationCoordinator failing = PushRegistrationCoordinator(
          pushGateway: failingPush,
          client: harness.client,
        );
        await expectLater(
          failing.disableNotifications('dev_missing'),
          throwsA(isA<CoreApiException>()),
        );
        expect(failingPush.deleteTokenCount, 0);
        expect(await failingPush.getRegistrationToken(), 'fcm-token-1');
      },
    );

    test('provider errors surface as PushGatewayException', () async {
      final FakePushGateway push = FakePushGateway()
        ..error = PushGatewayException(PushGatewayErrorCode.permissionDenied);
      addTearDown(push.dispose);
      final FakeCoreTransport transport = FakeCoreTransport();
      final harness = _harness(transport);
      addTearDown(harness.sessions.dispose);
      final PushRegistrationCoordinator coordinator =
          PushRegistrationCoordinator(
            pushGateway: push,
            client: harness.client,
          );

      await expectLater(
        coordinator.enableNotifications(platform: Platform.ios),
        throwsA(
          isA<PushGatewayException>().having(
            (PushGatewayException e) => e.code,
            'code',
            PushGatewayErrorCode.permissionDenied,
          ),
        ),
      );
      expect(transport.requests, isEmpty);
    });
  });
}
