import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'owner_sessions_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of OwnerSessionsLocalizations
/// returned by `OwnerSessionsLocalizations.of(context)`.
///
/// Applications need to include `OwnerSessionsLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/owner_sessions_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: OwnerSessionsLocalizations.localizationsDelegates,
///   supportedLocales: OwnerSessionsLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the OwnerSessionsLocalizations.supportedLocales
/// property.
abstract class OwnerSessionsLocalizations {
  OwnerSessionsLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static OwnerSessionsLocalizations of(BuildContext context) {
    return Localizations.of<OwnerSessionsLocalizations>(
      context,
      OwnerSessionsLocalizations,
    )!;
  }

  static const LocalizationsDelegate<OwnerSessionsLocalizations> delegate =
      _OwnerSessionsLocalizationsDelegate();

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

  /// No description provided for @ownerSessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Owner Sessions'**
  String get ownerSessionsTitle;

  /// No description provided for @ownerSessionsNewAction.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get ownerSessionsNewAction;

  /// No description provided for @ownerSessionsStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting a new session…'**
  String get ownerSessionsStarting;

  /// No description provided for @ownerSessionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your owner sessions…'**
  String get ownerSessionsLoading;

  /// No description provided for @ownerSessionsLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your owner sessions'**
  String get ownerSessionsLoadErrorTitle;

  /// No description provided for @ownerSessionsRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh your owner sessions'**
  String get ownerSessionsRefreshErrorTitle;

  /// No description provided for @ownerSessionsCreateErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t start a new session'**
  String get ownerSessionsCreateErrorTitle;

  /// No description provided for @ownerSessionsRenameErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t rename this session'**
  String get ownerSessionsRenameErrorTitle;

  /// No description provided for @ownerSessionsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No owner sessions yet'**
  String get ownerSessionsEmptyTitle;

  /// No description provided for @ownerSessionsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Start a session with your personal agent to state a goal, ask a question, or search what you said.'**
  String get ownerSessionsEmptyMessage;

  /// No description provided for @ownerSessionsEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Start a new session'**
  String get ownerSessionsEmptyAction;

  /// No description provided for @ownerSessionsOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get ownerSessionsOfflineTitle;

  /// No description provided for @ownerSessionsOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing saved owner sessions. Reconnect to open, rename, delete, or start a session.'**
  String get ownerSessionsOfflineMessage;

  /// No description provided for @ownerSessionsOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your owner sessions.'**
  String get ownerSessionsOfflineNoCacheMessage;

  /// No description provided for @ownerSessionsOfflineEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No saved sessions to show'**
  String get ownerSessionsOfflineEmptyTitle;

  /// No description provided for @ownerSessionsOfflineEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to load your owner sessions and start a new session.'**
  String get ownerSessionsOfflineEmptyMessage;

  /// No description provided for @ownerSessionsOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Opening, renaming, deleting, and starting sessions are unavailable until you reconnect.'**
  String get ownerSessionsOfflineBlockedReason;

  /// No description provided for @ownerSessionsRefreshBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest sessions before you can make changes.'**
  String get ownerSessionsRefreshBlockedReason;

  /// No description provided for @ownerSessionsReconcileFailedBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Your latest sessions couldn\'t be refreshed. Try again before making changes.'**
  String get ownerSessionsReconcileFailedBlockedReason;

  /// No description provided for @ownerSessionsIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get ownerSessionsIssueOffline;

  /// No description provided for @ownerSessionsIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your latest sessions before this can be saved.'**
  String get ownerSessionsIssueAwaitingRefresh;

  /// No description provided for @ownerSessionsIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'Your latest sessions couldn\'t be refreshed. Try again.'**
  String get ownerSessionsIssueReconciliationFailed;

  /// No description provided for @ownerSessionsIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect to Envoy. Check your connection and try again.'**
  String get ownerSessionsIssueNetwork;

  /// No description provided for @ownerSessionsIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get ownerSessionsIssueService;

  /// No description provided for @ownerSessionsIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get ownerSessionsIssueUnexpected;

  /// No description provided for @ownerSessionsIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get ownerSessionsIssueUnauthorized;

  /// No description provided for @ownerSessionsIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t make that change right now.'**
  String get ownerSessionsIssuePermission;

  /// No description provided for @ownerSessionsIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'That session is no longer available.'**
  String get ownerSessionsIssueNotFound;

  /// No description provided for @ownerSessionsIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That change isn\'t allowed right now.'**
  String get ownerSessionsIssueConflict;

  /// No description provided for @ownerSessionsIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get ownerSessionsIssueThrottled;

  /// No description provided for @ownerSessionsIssueTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a session title.'**
  String get ownerSessionsIssueTitleRequired;

  /// No description provided for @ownerSessionsIssueTitleTooLong.
  ///
  /// In en, this message translates to:
  /// **'Session titles must be 100 characters or fewer.'**
  String get ownerSessionsIssueTitleTooLong;

  /// No description provided for @ownerSessionsIssueInvalidRequest.
  ///
  /// In en, this message translates to:
  /// **'Check the session title and try again.'**
  String get ownerSessionsIssueInvalidRequest;

  /// No description provided for @ownerSessionsIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'An action is already in progress. Wait for it to finish.'**
  String get ownerSessionsIssueBusy;

  /// No description provided for @ownerSessionsIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get ownerSessionsIssueGeneric;

  /// No description provided for @ownerSessionsNoPreview.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get ownerSessionsNoPreview;

  /// No description provided for @ownerSessionsStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get ownerSessionsStatusActive;

  /// No description provided for @ownerSessionsStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get ownerSessionsStatusClosed;

  /// No description provided for @ownerSessionsStatusDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get ownerSessionsStatusDeleted;

  /// Accessible label for the session actions menu button on one session card.
  ///
  /// In en, this message translates to:
  /// **'Actions for {title}'**
  String ownerSessionsMenuFor(String title);

  /// No description provided for @ownerSessionsMenuEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get ownerSessionsMenuEditAction;

  /// No description provided for @ownerSessionsMenuDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get ownerSessionsMenuDeleteAction;

  /// No description provided for @ownerSessionsEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit session'**
  String get ownerSessionsEditTitle;

  /// Accessible label for the rename button on one owner session.
  ///
  /// In en, this message translates to:
  /// **'Rename {title}'**
  String ownerSessionsRenameFor(String title);

  /// Accessible label for the delete button on one owner session.
  ///
  /// In en, this message translates to:
  /// **'Delete {title}'**
  String ownerSessionsDeleteFor(String title);

  /// No description provided for @ownerSessionsRenameFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Session title'**
  String get ownerSessionsRenameFieldLabel;

  /// No description provided for @ownerSessionsRenameHelper.
  ///
  /// In en, this message translates to:
  /// **'Titles can be up to 100 characters.'**
  String get ownerSessionsRenameHelper;

  /// No description provided for @ownerSessionsRenameSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save title'**
  String get ownerSessionsRenameSaveAction;

  /// No description provided for @ownerSessionsRenameSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving title…'**
  String get ownerSessionsRenameSaving;

  /// No description provided for @ownerSessionsDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this session?'**
  String get ownerSessionsDeleteConfirmTitle;

  /// Delete session confirmation message naming the selected session.
  ///
  /// In en, this message translates to:
  /// **'This deletes the session \"{title}\" and all its messages.'**
  String ownerSessionsDeleteConfirmMessage(String title);

  /// No description provided for @ownerSessionsDeleteConfirmConsequence.
  ///
  /// In en, this message translates to:
  /// **'Its content stops appearing in Owner Sessions and in later session searches. This can\'t be undone.'**
  String get ownerSessionsDeleteConfirmConsequence;

  /// No description provided for @ownerSessionsDeleteConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete session'**
  String get ownerSessionsDeleteConfirmAction;

  /// Inline error inside the delete session confirmation when deletion fails; Retry keeps the session.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t delete \"{title}\". Try again.'**
  String ownerSessionsDeleteError(String title);

  /// No description provided for @ownerSessionsDeleteOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Reconnect to delete this session.'**
  String get ownerSessionsDeleteOfflineReason;

  /// Success feedback after renaming a session.
  ///
  /// In en, this message translates to:
  /// **'Renamed the session to \"{title}\".'**
  String ownerSessionsFeedbackRenamed(String title);

  /// Success feedback after deleting a session.
  ///
  /// In en, this message translates to:
  /// **'Deleted the session \"{title}\".'**
  String ownerSessionsFeedbackDeleted(String title);
}

class _OwnerSessionsLocalizationsDelegate
    extends LocalizationsDelegate<OwnerSessionsLocalizations> {
  const _OwnerSessionsLocalizationsDelegate();

  @override
  Future<OwnerSessionsLocalizations> load(Locale locale) {
    return SynchronousFuture<OwnerSessionsLocalizations>(
      lookupOwnerSessionsLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_OwnerSessionsLocalizationsDelegate old) => false;
}

OwnerSessionsLocalizations lookupOwnerSessionsLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return OwnerSessionsLocalizationsEn();
  }

  throw FlutterError(
    'OwnerSessionsLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
