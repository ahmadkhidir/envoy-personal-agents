import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'owner_session_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of OwnerSessionLocalizations
/// returned by `OwnerSessionLocalizations.of(context)`.
///
/// Applications need to include `OwnerSessionLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/owner_session_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: OwnerSessionLocalizations.localizationsDelegates,
///   supportedLocales: OwnerSessionLocalizations.supportedLocales,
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
/// be consistent with the languages listed in the OwnerSessionLocalizations.supportedLocales
/// property.
abstract class OwnerSessionLocalizations {
  OwnerSessionLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static OwnerSessionLocalizations of(BuildContext context) {
    return Localizations.of<OwnerSessionLocalizations>(
      context,
      OwnerSessionLocalizations,
    )!;
  }

  static const LocalizationsDelegate<OwnerSessionLocalizations> delegate =
      _OwnerSessionLocalizationsDelegate();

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

  /// No description provided for @ownerSessionScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Owner Session'**
  String get ownerSessionScreenTitle;

  /// No description provided for @ownerSessionLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading this session…'**
  String get ownerSessionLoading;

  /// No description provided for @ownerSessionLoadErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load this session'**
  String get ownerSessionLoadErrorTitle;

  /// No description provided for @ownerSessionRefreshErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t refresh this session'**
  String get ownerSessionRefreshErrorTitle;

  /// No description provided for @ownerSessionRenameAction.
  ///
  /// In en, this message translates to:
  /// **'Rename session'**
  String get ownerSessionRenameAction;

  /// No description provided for @ownerSessionRenameHeading.
  ///
  /// In en, this message translates to:
  /// **'Rename this session'**
  String get ownerSessionRenameHeading;

  /// No description provided for @ownerSessionTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Session title'**
  String get ownerSessionTitleLabel;

  /// No description provided for @ownerSessionTitleHelper.
  ///
  /// In en, this message translates to:
  /// **'Give this session a short name you will recognize later.'**
  String get ownerSessionTitleHelper;

  /// No description provided for @ownerSessionTitleSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save title'**
  String get ownerSessionTitleSaveAction;

  /// No description provided for @ownerSessionTitleErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t rename this session'**
  String get ownerSessionTitleErrorTitle;

  /// No description provided for @ownerSessionTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a title for this session.'**
  String get ownerSessionTitleRequired;

  /// No description provided for @ownerSessionTitleTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep the title to 100 characters or fewer.'**
  String get ownerSessionTitleTooLong;

  /// No description provided for @ownerSessionTitleOfflineBlocked.
  ///
  /// In en, this message translates to:
  /// **'Renaming this session needs a connection.'**
  String get ownerSessionTitleOfflineBlocked;

  /// No description provided for @ownerSessionOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get ownerSessionOfflineTitle;

  /// No description provided for @ownerSessionOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Showing saved messages from this session. Your draft stays here until you reconnect.'**
  String get ownerSessionOfflineMessage;

  /// No description provided for @ownerSessionOfflineNoCacheMessage.
  ///
  /// In en, this message translates to:
  /// **'This session isn\'t saved on this device yet. Reconnect to load it.'**
  String get ownerSessionOfflineNoCacheMessage;

  /// No description provided for @ownerSessionOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Searching, sending, and saving remembered details need a connection. Your message draft stays on this device.'**
  String get ownerSessionOfflineBlockedReason;

  /// No description provided for @ownerSessionOfflineUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'This session isn\'t available offline'**
  String get ownerSessionOfflineUnavailableTitle;

  /// No description provided for @ownerSessionBlockedAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for this session to refresh before anything can be changed.'**
  String get ownerSessionBlockedAwaitingRefresh;

  /// No description provided for @ownerSessionBlockedReconcileFailed.
  ///
  /// In en, this message translates to:
  /// **'This session couldn\'t be refreshed. Try again before making changes.'**
  String get ownerSessionBlockedReconcileFailed;

  /// No description provided for @ownerSessionIssueOffline.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to continue.'**
  String get ownerSessionIssueOffline;

  /// No description provided for @ownerSessionIssueAwaitingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the latest session data before this can be done.'**
  String get ownerSessionIssueAwaitingRefresh;

  /// No description provided for @ownerSessionIssueReconciliationFailed.
  ///
  /// In en, this message translates to:
  /// **'The latest session data couldn\'t be refreshed. Try again before continuing.'**
  String get ownerSessionIssueReconciliationFailed;

  /// No description provided for @ownerSessionIssueNetwork.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t reach Envoy. Check your connection and try again.'**
  String get ownerSessionIssueNetwork;

  /// No description provided for @ownerSessionIssueService.
  ///
  /// In en, this message translates to:
  /// **'Envoy is having trouble right now. Try again in a moment.'**
  String get ownerSessionIssueService;

  /// No description provided for @ownerSessionIssueUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Envoy returned an unexpected response. Try again.'**
  String get ownerSessionIssueUnexpected;

  /// No description provided for @ownerSessionIssueUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again to continue.'**
  String get ownerSessionIssueUnauthorized;

  /// No description provided for @ownerSessionIssuePermission.
  ///
  /// In en, this message translates to:
  /// **'Your account can\'t do that right now.'**
  String get ownerSessionIssuePermission;

  /// No description provided for @ownerSessionIssueNotFound.
  ///
  /// In en, this message translates to:
  /// **'This session is no longer available.'**
  String get ownerSessionIssueNotFound;

  /// No description provided for @ownerSessionIssueConflict.
  ///
  /// In en, this message translates to:
  /// **'That changed while you were working. Refresh and try again.'**
  String get ownerSessionIssueConflict;

  /// No description provided for @ownerSessionIssueThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get ownerSessionIssueThrottled;

  /// Rate-limit message with the server-provided wait time.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} seconds.'**
  String ownerSessionIssueThrottledWait(int seconds);

  /// No description provided for @ownerSessionIssueBusy.
  ///
  /// In en, this message translates to:
  /// **'Something is already in progress. Wait for it to finish.'**
  String get ownerSessionIssueBusy;

  /// No description provided for @ownerSessionIssueMessageRequired.
  ///
  /// In en, this message translates to:
  /// **'Type a message before sending.'**
  String get ownerSessionIssueMessageRequired;

  /// No description provided for @ownerSessionIssueMessageTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep your message to 10,000 characters or fewer.'**
  String get ownerSessionIssueMessageTooLong;

  /// No description provided for @ownerSessionIssueMemoryLabelRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a label for this detail.'**
  String get ownerSessionIssueMemoryLabelRequired;

  /// No description provided for @ownerSessionIssueMemoryLabelTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep the label to 100 characters or fewer.'**
  String get ownerSessionIssueMemoryLabelTooLong;

  /// No description provided for @ownerSessionIssueMemoryDetailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the detail to remember.'**
  String get ownerSessionIssueMemoryDetailRequired;

  /// No description provided for @ownerSessionIssueMemoryDetailTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep the detail to 5,000 characters or fewer.'**
  String get ownerSessionIssueMemoryDetailTooLong;

  /// No description provided for @ownerSessionIssueTurnFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'No answer this time'**
  String get ownerSessionIssueTurnFailedTitle;

  /// No description provided for @ownerSessionIssueTurnFailed.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent couldn\'t answer that. Try rephrasing your message.'**
  String get ownerSessionIssueTurnFailed;

  /// No description provided for @ownerSessionIssueGeneric.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t complete that. Try again.'**
  String get ownerSessionIssueGeneric;

  /// No description provided for @ownerSessionEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'State a goal for your personal agent'**
  String get ownerSessionEmptyTitle;

  /// No description provided for @ownerSessionEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Tell your personal agent what you want to do. It answers here, searches this session only when you ask, and proposes details only if you confirm them.'**
  String get ownerSessionEmptyMessage;

  /// No description provided for @ownerSessionWorkingState.
  ///
  /// In en, this message translates to:
  /// **'working'**
  String get ownerSessionWorkingState;

  /// No description provided for @ownerSessionSearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search this session'**
  String get ownerSessionSearchLabel;

  /// No description provided for @ownerSessionSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Find something said earlier in this session'**
  String get ownerSessionSearchHint;

  /// No description provided for @ownerSessionSearchAction.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get ownerSessionSearchAction;

  /// No description provided for @ownerSessionSearchCloseAction.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get ownerSessionSearchCloseAction;

  /// No description provided for @ownerSessionSearchClearAction.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get ownerSessionSearchClearAction;

  /// No description provided for @ownerSessionSearchOfflineReason.
  ///
  /// In en, this message translates to:
  /// **'Searching this session needs a connection.'**
  String get ownerSessionSearchOfflineReason;

  /// No description provided for @ownerSessionSearchScopeNote.
  ///
  /// In en, this message translates to:
  /// **'Search covers this session only. Messages from other sessions never appear here.'**
  String get ownerSessionSearchScopeNote;

  /// No description provided for @ownerSessionSearchResultsHeading.
  ///
  /// In en, this message translates to:
  /// **'Matches in this session'**
  String get ownerSessionSearchResultsHeading;

  /// Count of current-session search matches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 match in this session} other{{count} matches in this session}}'**
  String ownerSessionSearchResultsCount(int count);

  /// No description provided for @ownerSessionSearchEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No matches in this session'**
  String get ownerSessionSearchEmptyTitle;

  /// No description provided for @ownerSessionSearchEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Nothing said in this session matches. Search covers this session only.'**
  String get ownerSessionSearchEmptyMessage;

  /// No description provided for @ownerSessionSearchErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t search this session'**
  String get ownerSessionSearchErrorTitle;

  /// No description provided for @ownerSessionComposerLabel.
  ///
  /// In en, this message translates to:
  /// **'Message your personal agent'**
  String get ownerSessionComposerLabel;

  /// No description provided for @ownerSessionComposerHint.
  ///
  /// In en, this message translates to:
  /// **'State a goal or ask what was said in this session'**
  String get ownerSessionComposerHint;

  /// No description provided for @ownerSessionSendAction.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get ownerSessionSendAction;

  /// No description provided for @ownerSessionTurnOfflineBlocked.
  ///
  /// In en, this message translates to:
  /// **'Sending needs a connection. Your draft stays here until you reconnect.'**
  String get ownerSessionTurnOfflineBlocked;

  /// No description provided for @ownerSessionTurnErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send your message'**
  String get ownerSessionTurnErrorTitle;

  /// No description provided for @ownerSessionMemoryPromptHeading.
  ///
  /// In en, this message translates to:
  /// **'Remember this detail?'**
  String get ownerSessionMemoryPromptHeading;

  /// No description provided for @ownerSessionMemoryPromptIntro.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent proposes to remember this. Edit it if needed, then confirm to save it. Nothing is saved unless you confirm.'**
  String get ownerSessionMemoryPromptIntro;

  /// No description provided for @ownerSessionMemoryLabelLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get ownerSessionMemoryLabelLabel;

  /// No description provided for @ownerSessionMemoryDetailLabel.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get ownerSessionMemoryDetailLabel;

  /// No description provided for @ownerSessionMemoryConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Confirm and save'**
  String get ownerSessionMemoryConfirmAction;

  /// No description provided for @ownerSessionMemoryDismissAction.
  ///
  /// In en, this message translates to:
  /// **'Dismiss without saving'**
  String get ownerSessionMemoryDismissAction;

  /// No description provided for @ownerSessionMemoryOfflineBlockedReason.
  ///
  /// In en, this message translates to:
  /// **'Editing and confirming a remembered detail need a connection. You can dismiss it until you reconnect.'**
  String get ownerSessionMemoryOfflineBlockedReason;

  /// No description provided for @ownerSessionMemorySaveErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save this detail'**
  String get ownerSessionMemorySaveErrorTitle;

  /// No description provided for @ownerSessionMemorySavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Remembered detail saved'**
  String get ownerSessionMemorySavedTitle;

  /// No description provided for @ownerSessionMemorySavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your personal agent can use this confirmed detail in later sessions.'**
  String get ownerSessionMemorySavedMessage;
}

class _OwnerSessionLocalizationsDelegate
    extends LocalizationsDelegate<OwnerSessionLocalizations> {
  const _OwnerSessionLocalizationsDelegate();

  @override
  Future<OwnerSessionLocalizations> load(Locale locale) {
    return SynchronousFuture<OwnerSessionLocalizations>(
      lookupOwnerSessionLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_OwnerSessionLocalizationsDelegate old) => false;
}

OwnerSessionLocalizations lookupOwnerSessionLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return OwnerSessionLocalizationsEn();
  }

  throw FlutterError(
    'OwnerSessionLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
