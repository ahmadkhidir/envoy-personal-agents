/// Provider-neutral device mail-composer boundary
/// (`docs/Envoy/screens/16-safety-help.md`; `FEAT-011`).
///
/// Feature and screen code imports this interface only. The platform-channel
/// binding lives in `method_channel_mail_composer_gateway.dart`.
library;

/// Support address the Contact support action composes to
/// (`docs/Envoy/screens/16-safety-help.md`).
const String supportEmailAddress = 'support@envoy.app';

/// Result of asking the device to open a mail composer.
enum MailComposerResult {
  /// A device mail handler accepted the compose request.
  opened,

  /// No device mail handler opened; the caller copies the support address.
  unavailable,
}

/// Provider-neutral boundary for opening the device mail composer.
abstract interface class MailComposerGateway {
  /// Opens the device mail composer addressed to [address].
  ///
  /// Missing handlers, `false` replies, and platform exceptions resolve to
  /// [MailComposerResult.unavailable] so the caller can copy the address.
  Future<MailComposerResult> openMailComposer({
    String address = supportEmailAddress,
  });
}
