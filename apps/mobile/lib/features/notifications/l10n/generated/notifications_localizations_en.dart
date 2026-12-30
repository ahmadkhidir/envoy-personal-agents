// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'notifications_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class NotificationsLocalizationsEn extends NotificationsLocalizations {
  NotificationsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsLoading => 'Loading your notifications…';

  @override
  String get notificationsLoadErrorTitle =>
      'We couldn\'t load your notifications';

  @override
  String get notificationsRefreshErrorTitle =>
      'We couldn\'t refresh your notifications';

  @override
  String get notificationsActionErrorTitle => 'We couldn\'t finish that change';

  @override
  String get notificationsOfflineTitle => 'You\'re offline';

  @override
  String get notificationsOfflineMessage =>
      'Showing notifications saved on this device. Reconnect to open them or change what\'s read.';

  @override
  String get notificationsOfflineNoCacheMessage =>
      'Reconnect to load your notifications.';

  @override
  String get notificationsOfflineBlockedReason =>
      'Opening notifications and changing what\'s read are unavailable until you reconnect.';

  @override
  String get notificationsRefreshBlockedReason =>
      'Waiting for your latest notifications before this change can be saved.';

  @override
  String get notificationsReconcileFailedBlockedReason =>
      'Your latest notifications couldn\'t be refreshed. Try again before changing what\'s read.';

  @override
  String get notificationsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get notificationsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get notificationsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get notificationsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get notificationsIssuePermission =>
      'Your account can\'t view or change notifications right now.';

  @override
  String get notificationsIssueNotFound =>
      'That notification is no longer available.';

  @override
  String get notificationsIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get notificationsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get notificationsIssueOffline => 'Reconnect to continue.';

  @override
  String get notificationsIssueAwaitingRefresh =>
      'Waiting for your latest notifications before this change can be saved.';

  @override
  String get notificationsIssueReconciliationFailed =>
      'Your latest notifications couldn\'t be refreshed. Try again before changing what\'s read.';

  @override
  String get notificationsIssueGeneric =>
      'We couldn\'t complete that. Try again.';

  @override
  String get notificationsEmptyTitle => 'No notifications yet';

  @override
  String get notificationsEmptyMessage =>
      'Invitations, joining requests, approvals, and action outcomes will appear here.';

  @override
  String get notificationsOpenSessionsAction => 'Open Owner Sessions';

  @override
  String get notificationsFilterAll => 'All';

  @override
  String get notificationsFilterUnread => 'Unread';

  @override
  String get notificationsMarkAllRead => 'Mark all read';

  @override
  String get notificationsMarkingAllRead => 'Marking all read…';

  @override
  String get notificationsMarkAllErrorTitle =>
      'We couldn\'t mark notifications read';

  @override
  String get notificationsFilteredEmptyTitle => 'No unread notifications';

  @override
  String get notificationsFilteredEmptyMessage =>
      'You\'re all caught up. Switch to all notifications to see what you\'ve already read.';

  @override
  String get notificationsViewAllAction => 'View all notifications';

  @override
  String get notificationsLoadOlderAction => 'Load older notifications';

  @override
  String get notificationsLoadingOlder => 'Loading older notifications…';

  @override
  String get notificationsLoadOlderErrorTitle =>
      'We couldn\'t load older notifications';

  @override
  String get notificationsOpenErrorTitle =>
      'We couldn\'t open that notification';

  @override
  String get notificationsSourceUnavailableTitle =>
      'Source no longer available';

  @override
  String get notificationsSourceUnavailableMessage =>
      'The item this notification pointed to was removed. The notification stays in your list and is marked read.';

  @override
  String get notificationsUnreadLabel => 'Unread';

  @override
  String get notificationsKindFriendInvitation => 'Friend invitation';

  @override
  String get notificationsKindJoinRequest => 'Joining request';

  @override
  String get notificationsKindNegotiationOutcome => 'Negotiation outcome';

  @override
  String get notificationsKindApprovalRequest => 'Approval request';

  @override
  String get notificationsKindActionResult => 'Action result';

  @override
  String get notificationsKindSafety => 'Safety update';

  @override
  String get notificationsKindSystem => 'System';

  @override
  String get notificationsActingAgent => 'Your personal agent (AI)';

  @override
  String notificationsActingAgentSemantics(String agentId) {
    return 'Acting personal agent (AI), reference $agentId';
  }

  @override
  String get notificationsPushTitle => 'Push notifications';

  @override
  String get notificationsPushDescription =>
      'Get a device alert when something needs your attention. The in-app list always keeps every notification.';

  @override
  String get notificationsPushEnableAction => 'Enable push notifications';

  @override
  String get notificationsPushEnabling => 'Enabling push notifications…';

  @override
  String get notificationsPushDisableAction => 'Turn off push notifications';

  @override
  String get notificationsPushDisabling => 'Turning off push notifications…';

  @override
  String get notificationsPushStatusOn => 'On for this device';

  @override
  String get notificationsPushStatusOff => 'Off for this device';

  @override
  String get notificationsPushStatusDenied => 'Off in device settings';

  @override
  String get notificationsPushStatusChecking => 'Checking device setting…';

  @override
  String get notificationsPushStatusNotSet => 'Not set up';

  @override
  String get notificationsPushDeniedTitle =>
      'Push notifications are off for Envoy';

  @override
  String get notificationsPushDeniedMessage =>
      'You\'ll still see every notification in this list. To get device alerts, allow notifications for Envoy in your device settings.';

  @override
  String get notificationsPushOpenSettingsAction => 'Open device settings';

  @override
  String get notificationsPushSettingsErrorTitle =>
      'We couldn\'t open device settings';

  @override
  String get notificationsPushSettingsErrorMessage =>
      'Open your device Settings app and allow notifications for Envoy.';

  @override
  String get notificationsPushErrorTitle =>
      'We couldn\'t turn on push notifications';

  @override
  String get notificationsPushRevokeErrorTitle =>
      'We couldn\'t turn off push notifications';

  @override
  String get notificationsPushTokenUnavailable =>
      'This device couldn\'t get a push registration token, so push stays off. The in-app list is still complete. Try again.';

  @override
  String get notificationsPushUnavailable =>
      'Push notifications aren\'t available on this device right now. The in-app list is still complete. Try again.';

  @override
  String get notificationsPushPermissionUnavailable =>
      'We couldn\'t check this device\'s notification setting. Try again.';

  @override
  String get notificationsPushRegistrationFailed =>
      'This device couldn\'t be saved for push notifications. The in-app list is still complete. Try again.';

  @override
  String get notificationsPushRevocationFailed =>
      'This device couldn\'t be removed from push delivery. Try again.';

  @override
  String get notificationsPushOfflineBlocked =>
      'Reconnect to change push notifications for this device.';
}
