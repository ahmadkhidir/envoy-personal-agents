/// `app_settings` binding for [NotificationSettingsGateway]
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`).
library;

import 'package:app_settings/app_settings.dart';

import 'notification_settings_gateway.dart';

/// Opens Envoy's system notification settings through `app_settings`.
class AppSettingsNotificationSettingsGateway
    implements NotificationSettingsGateway {
  AppSettingsNotificationSettingsGateway({
    Future<void> Function()? openSettings,
  }) : _openSettings =
           openSettings ??
           (() =>
               AppSettings.openAppSettings(type: AppSettingsType.notification));

  final Future<void> Function() _openSettings;

  @override
  Future<NotificationSettingsResult> openNotificationSettings() async {
    try {
      await _openSettings();
      return NotificationSettingsResult.opened;
    } on Object {
      return NotificationSettingsResult.failed;
    }
  }
}
