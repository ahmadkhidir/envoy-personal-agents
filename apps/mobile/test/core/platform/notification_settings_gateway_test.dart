import 'package:envoy/core/platform/platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_notification_settings_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel pluginChannel = MethodChannel(
    'com.spencerccf.app_settings/methods',
  );

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, null);
  });

  group('AppSettingsNotificationSettingsGateway (FEAT-014, Screen 13)', () {
    test(
      'opens the app notification settings panel and reports opened',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
              calls.add(call);
              return null;
            });
        final AppSettingsNotificationSettingsGateway gateway =
            AppSettingsNotificationSettingsGateway();

        expect(
          await gateway.openNotificationSettings(),
          NotificationSettingsResult.opened,
        );
        expect(calls, hasLength(1));
        expect(calls.single.method, 'openSettings');
        expect(calls.single.arguments, <String, Object?>{
          'asAnotherTask': false,
          'type': 'notification',
        });
      },
    );

    test('maps platform and plugin errors to failed', () async {
      final AppSettingsNotificationSettingsGateway gateway =
          AppSettingsNotificationSettingsGateway();
      for (final Object failure in <Object>[
        MissingPluginException('No app_settings plugin'),
        PlatformException(code: 'settings_unavailable'),
        StateError('unexpected failure'),
      ]) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
              throw failure;
            });
        expect(
          await gateway.openNotificationSettings(),
          NotificationSettingsResult.failed,
          reason: failure.toString(),
        );
      }
    });

    test('injected opener allows deterministic success and failure', () async {
      int calls = 0;
      final AppSettingsNotificationSettingsGateway success =
          AppSettingsNotificationSettingsGateway(
            openSettings: () async {
              calls++;
            },
          );
      expect(
        await success.openNotificationSettings(),
        NotificationSettingsResult.opened,
      );
      expect(calls, 1);

      final AppSettingsNotificationSettingsGateway failure =
          AppSettingsNotificationSettingsGateway(
            openSettings: () async => throw Exception('unavailable'),
          );
      expect(
        await failure.openNotificationSettings(),
        NotificationSettingsResult.failed,
      );
    });
  });

  group('FakeNotificationSettingsGateway', () {
    test('returns its configured result and counts calls', () async {
      final FakeNotificationSettingsGateway fake =
          FakeNotificationSettingsGateway(
            result: NotificationSettingsResult.failed,
          );

      expect(
        await fake.openNotificationSettings(),
        NotificationSettingsResult.failed,
      );
      expect(fake.callCount, 1);
    });
  });
}
