/// Platform seam for Screen 16 Contact support
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`).
///
/// The production opener asks the host platform to open the device mail
/// composer addressed to `support@envoy.app`. When no mail handler is
/// installed, the host reports failure and the controller copies the address
/// and shows feedback as the screen's `handlerUnavailable` state requires.
library;

import 'package:flutter/services.dart';

/// Asks the host platform to open a mail composer for [supportAddress].
///
/// Host handlers live in the platform projects and answer `true` when the
/// composer opened or `false` when no mail app can handle the request. A
/// declined, missing, or failing handler throws so the controller can fall
/// back to copying the address.
Future<void> openPlatformMailComposer(String supportAddress) async {
  const MethodChannel channel = MethodChannel('envoy/safety');
  final Uri mailto = Uri(scheme: 'mailto', path: supportAddress);
  final bool? handled;
  try {
    handled = await channel.invokeMethod<bool>(
      'openMailComposer',
      <String, Object?>{'address': supportAddress, 'url': mailto.toString()},
    );
  } on MissingPluginException {
    throw const SafetySupportUnavailableException(
      'No app on this device can open a mail composer.',
    );
  } on PlatformException catch (error) {
    throw SafetySupportUnavailableException(
      error.message ?? 'No app on this device can open a mail composer.',
    );
  }
  if (handled != true) {
    throw const SafetySupportUnavailableException(
      'No app on this device can open a mail composer.',
    );
  }
}

/// Failure from the platform mail composer seam with owner-readable copy.
class SafetySupportUnavailableException implements Exception {
  const SafetySupportUnavailableException(this.message);

  final String message;

  @override
  String toString() => 'SafetySupportUnavailableException: $message';
}
