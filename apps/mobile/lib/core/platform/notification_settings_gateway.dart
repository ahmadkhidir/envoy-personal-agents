/// Provider-neutral device notification-settings boundary
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`).
///
/// Feature and screen code imports this interface only. The platform binding
/// lives in `app_settings_notification_settings_gateway.dart`.
library;

/// Result of asking the device to open this app's notification settings.
enum NotificationSettingsResult {
  /// The platform accepted the request to open notification settings.
  opened,

  /// The platform could not open notification settings.
  failed,
}

/// Provider-neutral boundary for opening Envoy's system notification settings.
abstract interface class NotificationSettingsGateway {
  /// Opens this app's system notification settings and reports the outcome.
  Future<NotificationSettingsResult> openNotificationSettings();
}
