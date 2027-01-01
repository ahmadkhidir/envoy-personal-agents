// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'owner_session_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class OwnerSessionLocalizationsEn extends OwnerSessionLocalizations {
  OwnerSessionLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get ownerSessionScreenTitle => 'Owner Session';

  @override
  String get ownerSessionLoading => 'Loading this session…';

  @override
  String get ownerSessionLoadErrorTitle => 'We couldn\'t load this session';

  @override
  String get ownerSessionRefreshErrorTitle =>
      'We couldn\'t refresh this session';

  @override
  String get ownerSessionRenameAction => 'Rename session';

  @override
  String get ownerSessionRenameHeading => 'Rename this session';

  @override
  String get ownerSessionTitleLabel => 'Session title';

  @override
  String get ownerSessionTitleHelper =>
      'Give this session a short name you will recognize later.';

  @override
  String get ownerSessionTitleSaveAction => 'Save title';

  @override
  String get ownerSessionTitleErrorTitle => 'We couldn\'t rename this session';

  @override
  String get ownerSessionTitleRequired => 'Enter a title for this session.';

  @override
  String get ownerSessionTitleTooLong =>
      'Keep the title to 100 characters or fewer.';

  @override
  String get ownerSessionTitleOfflineBlocked =>
      'Renaming this session needs a connection.';

  @override
  String get ownerSessionOfflineTitle => 'You\'re offline';

  @override
  String get ownerSessionOfflineMessage =>
      'Showing saved messages from this session. Your draft stays here until you reconnect.';

  @override
  String get ownerSessionOfflineNoCacheMessage =>
      'This session isn\'t saved on this device yet. Reconnect to load it.';

  @override
  String get ownerSessionOfflineBlockedReason =>
      'Searching, sending, and saving remembered details need a connection. Your message draft stays on this device.';

  @override
  String get ownerSessionOfflineUnavailableTitle =>
      'This session isn\'t available offline';

  @override
  String get ownerSessionBlockedAwaitingRefresh =>
      'Waiting for this session to refresh before anything can be changed.';

  @override
  String get ownerSessionBlockedReconcileFailed =>
      'This session couldn\'t be refreshed. Try again before making changes.';

  @override
  String get ownerSessionIssueOffline => 'Reconnect to continue.';

  @override
  String get ownerSessionIssueAwaitingRefresh =>
      'Waiting for the latest session data before this can be done.';

  @override
  String get ownerSessionIssueReconciliationFailed =>
      'The latest session data couldn\'t be refreshed. Try again before continuing.';

  @override
  String get ownerSessionIssueNetwork =>
      'We couldn\'t reach Envoy. Check your connection and try again.';

  @override
  String get ownerSessionIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get ownerSessionIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get ownerSessionIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get ownerSessionIssuePermission =>
      'Your account can\'t do that right now.';

  @override
  String get ownerSessionIssueNotFound =>
      'This session is no longer available.';

  @override
  String get ownerSessionIssueConflict =>
      'That changed while you were working. Refresh and try again.';

  @override
  String get ownerSessionIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String ownerSessionIssueThrottledWait(int seconds) {
    return 'Too many requests. Try again in $seconds seconds.';
  }

  @override
  String get ownerSessionIssueBusy =>
      'Something is already in progress. Wait for it to finish.';

  @override
  String get ownerSessionIssueMessageRequired =>
      'Type a message before sending.';

  @override
  String get ownerSessionIssueMessageTooLong =>
      'Keep your message to 10,000 characters or fewer.';

  @override
  String get ownerSessionIssueMemoryLabelRequired =>
      'Enter a label for this detail.';

  @override
  String get ownerSessionIssueMemoryLabelTooLong =>
      'Keep the label to 100 characters or fewer.';

  @override
  String get ownerSessionIssueMemoryDetailRequired =>
      'Enter the detail to remember.';

  @override
  String get ownerSessionIssueMemoryDetailTooLong =>
      'Keep the detail to 5,000 characters or fewer.';

  @override
  String get ownerSessionIssueTurnFailedTitle => 'No answer this time';

  @override
  String get ownerSessionIssueTurnFailed =>
      'Your personal agent couldn\'t answer that. Try rephrasing your message.';

  @override
  String get ownerSessionIssueGeneric =>
      'We couldn\'t complete that. Try again.';

  @override
  String get ownerSessionEmptyTitle => 'State a goal for your personal agent';

  @override
  String get ownerSessionEmptyMessage =>
      'Tell your personal agent what you want to do. It answers here, searches this session only when you ask, and proposes details only if you confirm them.';

  @override
  String get ownerSessionWorkingState => 'working';

  @override
  String get ownerSessionSearchLabel => 'Search this session';

  @override
  String get ownerSessionSearchHint =>
      'Find something said earlier in this session';

  @override
  String get ownerSessionSearchAction => 'Search';

  @override
  String get ownerSessionSearchCloseAction => 'Close search';

  @override
  String get ownerSessionSearchClearAction => 'Clear search';

  @override
  String get ownerSessionSearchOfflineReason =>
      'Searching this session needs a connection.';

  @override
  String get ownerSessionSearchScopeNote =>
      'Search covers this session only. Messages from other sessions never appear here.';

  @override
  String get ownerSessionSearchResultsHeading => 'Matches in this session';

  @override
  String ownerSessionSearchResultsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches in this session',
      one: '1 match in this session',
    );
    return '$_temp0';
  }

  @override
  String get ownerSessionSearchEmptyTitle => 'No matches in this session';

  @override
  String get ownerSessionSearchEmptyMessage =>
      'Nothing said in this session matches. Search covers this session only.';

  @override
  String get ownerSessionSearchErrorTitle => 'We couldn\'t search this session';

  @override
  String get ownerSessionComposerLabel => 'Message your personal agent';

  @override
  String get ownerSessionComposerHint =>
      'State a goal or ask what was said in this session';

  @override
  String get ownerSessionSendAction => 'Send message';

  @override
  String get ownerSessionTurnOfflineBlocked =>
      'Sending needs a connection. Your draft stays here until you reconnect.';

  @override
  String get ownerSessionTurnErrorTitle => 'We couldn\'t send your message';

  @override
  String get ownerSessionMemoryPromptHeading => 'Remember this detail?';

  @override
  String get ownerSessionMemoryPromptIntro =>
      'Your personal agent proposes to remember this. Edit it if needed, then confirm to save it. Nothing is saved unless you confirm.';

  @override
  String get ownerSessionMemoryLabelLabel => 'Label';

  @override
  String get ownerSessionMemoryDetailLabel => 'Detail';

  @override
  String get ownerSessionMemoryConfirmAction => 'Confirm and save';

  @override
  String get ownerSessionMemoryDismissAction => 'Dismiss without saving';

  @override
  String get ownerSessionMemoryOfflineBlockedReason =>
      'Editing and confirming a remembered detail need a connection. You can dismiss it until you reconnect.';

  @override
  String get ownerSessionMemorySaveErrorTitle =>
      'We couldn\'t save this detail';

  @override
  String get ownerSessionMemorySavedTitle => 'Remembered detail saved';

  @override
  String get ownerSessionMemorySavedMessage =>
      'Your personal agent can use this confirmed detail in later sessions.';
}
