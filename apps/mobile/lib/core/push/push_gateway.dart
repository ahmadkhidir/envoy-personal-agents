/// Provider-neutral Push Notification Service gateway
/// (`docs/Envoy/architecture.md` § Component: Mobile App; `ADR-003`).
///
/// Feature and screen code imports this interface only. The Firebase Cloud
/// Messaging binding lives in `firebase_push_gateway.dart`.
library;

/// Device push permission state.
enum PushPermissionStatus {
  notDetermined,
  denied,
  authorized,
  provisional,
  deniedPermanently,
}

extension PushPermissionStatusAccess on PushPermissionStatus {
  /// Whether the provider may deliver push notifications to this device.
  bool get isAuthorized =>
      this == PushPermissionStatus.authorized ||
      this == PushPermissionStatus.provisional;
}

enum PushGatewayErrorCode {
  permissionDenied,
  unavailable,
  tokenUnavailable,
  unknown,
}

/// Provider-neutral push failure.
class PushGatewayException implements Exception {
  PushGatewayException(this.code, {String? message, this.cause})
    : message = message ?? _defaultPushMessage(code);

  final PushGatewayErrorCode code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PushGatewayException(${code.name}): $message';
}

String _defaultPushMessage(PushGatewayErrorCode code) {
  switch (code) {
    case PushGatewayErrorCode.permissionDenied:
      return 'Notifications are turned off for Envoy on this device.';
    case PushGatewayErrorCode.unavailable:
      return 'Push notifications are not available right now.';
    case PushGatewayErrorCode.tokenUnavailable:
      return 'A notification token could not be created for this device.';
    case PushGatewayErrorCode.unknown:
      return 'Notifications could not be enabled. Please try again.';
  }
}

/// Provider-neutral boundary for device push permission and registration
/// token retrieval (`FEAT-013`, `C-052`, `C-053`).
abstract interface class PushGateway {
  /// Current permission state without prompting the owner.
  Future<PushPermissionStatus> getPermissionStatus();

  /// Prompts the owner for push permission and returns the resulting state.
  Future<PushPermissionStatus> requestPermission();

  /// Retrieves the provider registration token, or null when none exists yet.
  Future<String?> getRegistrationToken();

  /// Emits when the provider rotates the registration token.
  Stream<String> get tokenRefreshes;

  /// Deletes the provider token so it can no longer be used for delivery.
  Future<void> deleteToken();
}
