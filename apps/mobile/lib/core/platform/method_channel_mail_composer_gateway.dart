/// `envoy/safety` platform-channel binding for [MailComposerGateway]
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`).
library;

import 'package:flutter/services.dart';

import 'mail_composer_gateway.dart';

class MethodChannelMailComposerGateway implements MailComposerGateway {
  MethodChannelMailComposerGateway({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// Existing native handler channel shared with Screen 16 (`FEAT-011`).
  static const String channelName = 'envoy/safety';

  /// Existing native method that opens the device mail composer.
  static const String methodName = 'openMailComposer';

  final MethodChannel _channel;

  @override
  Future<MailComposerResult> openMailComposer({
    String address = supportEmailAddress,
  }) async {
    final String recipient = address.trim();
    if (recipient.isEmpty) {
      return MailComposerResult.unavailable;
    }
    try {
      final bool? opened = await _channel.invokeMethod<bool>(
        methodName,
        <String, Object?>{'address': recipient},
      );
      return opened == true
          ? MailComposerResult.opened
          : MailComposerResult.unavailable;
    } on MissingPluginException {
      return MailComposerResult.unavailable;
    } on PlatformException {
      return MailComposerResult.unavailable;
    } on Object {
      // Any handler failure falls back to copying the support address.
      return MailComposerResult.unavailable;
    }
  }
}
