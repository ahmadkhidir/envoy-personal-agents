import 'package:envoy/core/platform/platform.dart';

/// Deterministic [NotificationSettingsGateway] fake with no plugin calls.
class FakeNotificationSettingsGateway implements NotificationSettingsGateway {
  FakeNotificationSettingsGateway({
    this.result = NotificationSettingsResult.opened,
    this.error,
  });

  NotificationSettingsResult result;
  Object? error;
  int callCount = 0;

  @override
  Future<NotificationSettingsResult> openNotificationSettings() async {
    callCount++;
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}
