import 'package:envoy/core/platform/platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_mail_composer_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel(
    MethodChannelMailComposerGateway.channelName,
  );

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('MethodChannelMailComposerGateway (FEAT-011, Screen 16)', () {
    test(
      'opens the native composer for support@envoy.app and maps true to opened',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
              calls.add(call);
              return true;
            });
        final MethodChannelMailComposerGateway gateway =
            MethodChannelMailComposerGateway();

        final MailComposerResult result = await gateway.openMailComposer();

        expect(result, MailComposerResult.opened);
        expect(calls, hasLength(1));
        expect(
          calls.single.method,
          MethodChannelMailComposerGateway.methodName,
        );
        expect(calls.single.arguments, <String, Object?>{
          'address': supportEmailAddress,
        });
        expect(supportEmailAddress, 'support@envoy.app');
      },
    );

    test('maps a false native reply to unavailable', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async => false);
      final MethodChannelMailComposerGateway gateway =
          MethodChannelMailComposerGateway();

      expect(await gateway.openMailComposer(), MailComposerResult.unavailable);
    });

    test(
      'maps missing plugin, platform exceptions, and other errors',
      () async {
        final MethodChannelMailComposerGateway gateway =
            MethodChannelMailComposerGateway();
        final List<Object> failures = <Object>[
          MissingPluginException(
            'No implementation found for openMailComposer',
          ),
          PlatformException(code: 'activity_not_found'),
          StateError('unexpected channel failure'),
        ];

        for (final Object failure in failures) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (MethodCall call) async {
                throw failure;
              });
          expect(
            await gateway.openMailComposer(),
            MailComposerResult.unavailable,
            reason: failure.toString(),
          );
        }
      },
    );

    test(
      'empty address never calls the platform and maps to unavailable',
      () async {
        int calls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (MethodCall call) async {
              calls++;
              return true;
            });
        final MethodChannelMailComposerGateway gateway =
            MethodChannelMailComposerGateway();

        expect(
          await gateway.openMailComposer(address: '   '),
          MailComposerResult.unavailable,
        );
        expect(calls, 0);
      },
    );
  });

  group('FakeMailComposerGateway', () {
    test('records the requested address and configured outcome', () async {
      final FakeMailComposerGateway fake = FakeMailComposerGateway(
        result: MailComposerResult.unavailable,
      );

      expect(await fake.openMailComposer(), MailComposerResult.unavailable);
      expect(fake.callCount, 1);
      expect(fake.addresses, <String>['support@envoy.app']);
    });
  });
}
