import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'notifications_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of NotificationsLocalizations
/// returned by `NotificationsLocalizations.of(context)`.
///
/// Applications need to include `NotificationsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/notifications_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: NotificationsLocalizations.localizationsDelegates,
///   supportedLocales: NotificationsLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the NotificationsLocalizations.supportedLocales
/// property.
abstract class NotificationsLocalizations {
  NotificationsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static NotificationsLocalizations of(BuildContext context) {
    return Localizations.of<NotificationsLocalizations>(
      context,
      NotificationsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<NotificationsLocalizations> delegate =
      _NotificationsLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @notificationsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your notifications…'**
  String get notificationsLoading;

  /// No description provided for @notificationsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your notifications'**
  String get notificationsLoadErrorTitle;

  /// No description provided for @notificationsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your notifications'**
  String get notificationsRefreshErrorTitle;

  /// No description provided for @notificationsActionErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t finish that change'**
  String get notificationsActionErrorTitle;

  /// No description provided for @notificationsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get notificationsOfflineTitle;

  /// No description provided for @notificationsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing notifications saved on this device. Reconnect to open them or change what\'s read.'**
  String get notificationsOfflineMessage;

  /// No description provided for @notificationsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your notifications.'**
  String get notificationsOfflineNoCacheMessage;

  /// No description provided for @notificationsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Opening notifications and changing what\'s read are unavailable until you reconnect.'**
  String get notificationsOfflineBlockedReason;

  /// No description provided for @notificationsRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest notifications before this change can be saved.'**
  String get notificationsRefreshBlockedReason;

  /// No description provided for @notificationsReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest notifications couldn\'t be refreshed. Try again before changing what\'s read.'**
  String get notificationsReconcileFailedBlockedReason;

  /// No description provided for @notificationsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get notificationsIssueNetwork;

  /// No description provided for @notificationsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get notificationsIssueService;

  /// No description provided for @notificationsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get notificationsIssueUnexpected;

  /// No description provided for @notificationsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get notificationsIssueUnauthorized;

  /// No description provided for @notificationsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t view or change notifications right now.'**
  String get notificationsIssuePermission;

  /// No description provided for @notificationsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That notification is no longer available.'**
  String get notificationsIssueNotFound;

  /// No description provided for @notificationsIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get notificationsIssueThrottled;

  /// No description provided for @notificationsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get notificationsIssueBusy;

  /// No description provided for @notificationsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get notificationsIssueOffline;

  /// No description provided for @notificationsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest notifications before this change can be saved.'**
  String get notificationsIssueAwaitingRefresh;

  /// No description provided for @notificationsIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest notifications couldn\'t be refreshed. Try again before changing what\'s read.'**
  String get notificationsIssueReconciliationFailed;

  /// No description provided for @notificationsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get notificationsIssueGeneric;

  /// No description provided for @notificationsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get notificationsEmptyTitle;

  /// No description provided for @notificationsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Invitations, joining requests, approvals, and action outcomes will appear here.'**
  String get notificationsEmptyMessage;

  /// No description provided for @notificationsOpenSessionsAction.
  ///
  /// In en, this message translates to:
  /// **'Open Owner Sessions'**
  String get notificationsOpenSessionsAction;

  /// No description provided for @notificationsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get notificationsFilterAll;

  /// No description provided for @notificationsFilterUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get notificationsFilterUnread;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsMarkingAllRead.
  ///
  /// In en, this message translates to:
  /// **'Marking all read…'**
  String get notificationsMarkingAllRead;

  /// No description provided for @notificationsMarkAllErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t mark notifications read'**
  String get notificationsMarkAllErrorTitle;

  /// No description provided for @notificationsFilteredEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No unread notifications'**
  String get notificationsFilteredEmptyTitle;

  /// No description provided for @notificationsFilteredEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'re all caught up. Switch to all notifications to see what you\'ve already read.'**
  String get notificationsFilteredEmptyMessage;

  /// No description provided for @notificationsViewAllAction.
  ///
  /// In en, this message translates to:
  /// **'View all notifications'**
  String get notificationsViewAllAction;

  /// No description provided for @notificationsLoadOlderAction.
  ///
  /// In en, this message translates to:
  /// **'Load older notifications'**
  String get notificationsLoadOlderAction;

  /// No description provided for @notificationsLoadingOlder.
  ///
  /// In en, this message translates to:
  /// **'Loading older notifications…'**
  String get notificationsLoadingOlder;

  /// No description provided for @notificationsLoadOlderErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load older notifications'**
  String get notificationsLoadOlderErrorTitle;

  /// No description provided for @notificationsOpenErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t open that notification'**
  String get notificationsOpenErrorTitle;

  /// No description provided for @notificationsSourceUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Source no longer available'**
  String get notificationsSourceUnavailableTitle;

  /// No description provided for @notificationsSourceUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'The item this notification pointed to was removed. The notification stays in your list and is marked read.'**
  String get notificationsSourceUnavailableMessage;

  /// No description provided for @notificationsUnreadLabel.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get notificationsUnreadLabel;

  /// No description provided for @notificationsKindFriendInvitation.
  ///
  /// In en, this message translates to:
  /// **'Friend invitation'**
  String get notificationsKindFriendInvitation;

  /// No description provided for @notificationsKindJoinRequest.
  ///
  /// In en, this message translates to:
  /// **'Joining request'**
  String get notificationsKindJoinRequest;

  /// No description provided for @notificationsKindNegotiationOutcome.
  ///
  /// In en, this message translates to:
  /// **'Negotiation outcome'**
  String get notificationsKindNegotiationOutcome;

  /// No description provided for @notificationsKindApprovalRequest.
  ///
  /// In en, this message translates to:
  /// **'Approval request'**
  String get notificationsKindApprovalRequest;

  /// No description provided for @notificationsKindActionResult.
  ///
  /// In en, this message translates to:
  /// **'Action result'**
  String get notificationsKindActionResult;

  /// No description provided for @notificationsKindSafety.
  ///
  /// In en, this message translates to:
  /// **'Safety update'**
  String get notificationsKindSafety;

  /// No description provided for @notificationsKindSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get notificationsKindSystem;

  /// No description provided for @notificationsActingAgent.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent (AI)'**
  String get notificationsActingAgent;

  /// Screen-reader identity for an acting personal agent on a notification row.
  ///
  /// In en, this message translates to:
  /// **'Acting personal agent (AI), reference {agentId}'**
  String notificationsActingAgentSemantics(String agentId);

  /// No description provided for @notificationsPushTitle.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get notificationsPushTitle;

  /// No description provided for @notificationsPushDescription.
  ///
  /// In en, this message translates to:
  /// **'Get a device alert when something needs your attention. The in-app list always keeps every notification.'**
  String get notificationsPushDescription;

  /// No description provided for @notificationsPushEnableAction.
  ///
  /// In en, this message translates to:
  /// **'Enable push notifications'**
  String get notificationsPushEnableAction;

  /// No description provided for @notificationsPushEnabling.
  ///
  /// In en, this message translates to:
  /// **'Enabling push notifications…'**
  String get notificationsPushEnabling;

  /// No description provided for @notificationsPushDisableAction.
  ///
  /// In en, this message translates to:
  /// **'Turn off push notifications'**
  String get notificationsPushDisableAction;

  /// No description provided for @notificationsPushDisabling.
  ///
  /// In en, this message translates to:
  /// **'Turning off push notifications…'**
  String get notificationsPushDisabling;

  /// No description provided for @notificationsPushStatusOn.
  ///
  /// In en, this message translates to:
  /// **'On for this device'**
  String get notificationsPushStatusOn;

  /// No description provided for @notificationsPushStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off for this device'**
  String get notificationsPushStatusOff;

  /// No description provided for @notificationsPushStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Off in device settings'**
  String get notificationsPushStatusDenied;

  /// No description provided for @notificationsPushStatusChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking device setting…'**
  String get notificationsPushStatusChecking;

  /// No description provided for @notificationsPushStatusNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get notificationsPushStatusNotSet;

  /// No description provided for @notificationsPushDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are off for Envoy'**
  String get notificationsPushDeniedTitle;

  /// No description provided for @notificationsPushDeniedMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'ll still see every notification in this list. To get device alerts, allow notifications for Envoy in your device settings.'**
  String get notificationsPushDeniedMessage;

  /// No description provided for @notificationsPushOpenSettingsAction.
  ///
  /// In en, this message translates to:
  /// **'Open device settings'**
  String get notificationsPushOpenSettingsAction;

  /// No description provided for @notificationsPushSettingsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t open device settings'**
  String get notificationsPushSettingsErrorTitle;

  /// No description provided for @notificationsPushSettingsErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Open your device Settings app and allow notifications for Envoy.'**
  String get notificationsPushSettingsErrorMessage;

  /// No description provided for @notificationsPushErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t turn on push notifications'**
  String get notificationsPushErrorTitle;

  /// No description provided for @notificationsPushRevokeErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t turn off push notifications'**
  String get notificationsPushRevokeErrorTitle;

  /// No description provided for @notificationsPushTokenUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t get a push registration token, so push stays off. The in-app list is still complete. Try again.'**
  String get notificationsPushTokenUnavailable;

  /// No description provided for @notificationsPushUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Push notifications aren\'t available on this device right now. The in-app list is still complete. Try again.'**
  String get notificationsPushUnavailable;

  /// No description provided for @notificationsPushPermissionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t check this device\'s notification setting. Try again.'**
  String get notificationsPushPermissionUnavailable;

  /// No description provided for @notificationsPushRegistrationFailed.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t be saved for push notifications. The in-app list is still complete. Try again.'**
  String get notificationsPushRegistrationFailed;

  /// No description provided for @notificationsPushRevocationFailed.
  ///
  /// In en, this message translates to:
  /// **'This device couldn\'t be removed from push delivery. Try again.'**
  String get notificationsPushRevocationFailed;

  /// No description provided for @notificationsPushOfflineBlocked.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to change push notifications for this device.'**
  String get notificationsPushOfflineBlocked;
}

class _NotificationsLocalizationsDelegate
    extends LocalizationsDelegate<NotificationsLocalizations> {
  const _NotificationsLocalizationsDelegate();

  @override
  Future<NotificationsLocalizations> load(Locale locale) {
    return SynchronousFuture<NotificationsLocalizations>(
      lookupNotificationsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_NotificationsLocalizationsDelegate old) => false;
}

NotificationsLocalizations lookupNotificationsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return NotificationsLocalizationsEn();
  }

  throw FlutterError(
    'NotificationsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
