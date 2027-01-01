// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'owner_sessions_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class OwnerSessionsLocalizationsEn extends OwnerSessionsLocalizations {
  OwnerSessionsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get ownerSessionsTitle => 'Owner Sessions';

  @override
  String get ownerSessionsNewAction => 'New session';

  @override
  String get ownerSessionsStarting => 'Starting a new session…';

  @override
  String get ownerSessionsLoading => 'Loading your owner sessions…';

  @override
  String get ownerSessionsLoadErrorTitle =>
      'We couldn\'t load your owner sessions';

  @override
  String get ownerSessionsRefreshErrorTitle =>
      'We couldn\'t refresh your owner sessions';

  @override
  String get ownerSessionsCreateErrorTitle =>
      'We couldn\'t start a new session';

  @override
  String get ownerSessionsRenameErrorTitle =>
      'We couldn\'t rename this session';

  @override
  String get ownerSessionsEmptyTitle => 'No owner sessions yet';

  @override
  String get ownerSessionsEmptyMessage =>
      'Start a session with your personal agent to state a goal, ask a question, or search what you said.';

  @override
  String get ownerSessionsEmptyAction => 'Start a new session';

  @override
  String get ownerSessionsOfflineTitle => 'You\'re offline';

  @override
  String get ownerSessionsOfflineMessage =>
      'Showing saved owner sessions. Reconnect to open, rename, delete, or start a session.';

  @override
  String get ownerSessionsOfflineNoCacheMessage =>
      'Reconnect to load your owner sessions.';

  @override
  String get ownerSessionsOfflineEmptyTitle => 'No saved sessions to show';

  @override
  String get ownerSessionsOfflineEmptyMessage =>
      'Reconnect to load your owner sessions and start a new session.';

  @override
  String get ownerSessionsOfflineBlockedReason =>
      'Opening, renaming, deleting, and starting sessions are unavailable until you reconnect.';

  @override
  String get ownerSessionsRefreshBlockedReason =>
      'Waiting for your latest sessions before you can make changes.';

  @override
  String get ownerSessionsReconcileFailedBlockedReason =>
      'Your latest sessions couldn\'t be refreshed. Try again before making changes.';

  @override
  String get ownerSessionsIssueOffline => 'Reconnect to continue.';

  @override
  String get ownerSessionsIssueAwaitingRefresh =>
      'Waiting for your latest sessions before this can be saved.';

  @override
  String get ownerSessionsIssueReconciliationFailed =>
      'Your latest sessions couldn\'t be refreshed. Try again.';

  @override
  String get ownerSessionsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get ownerSessionsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get ownerSessionsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get ownerSessionsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get ownerSessionsIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get ownerSessionsIssueNotFound =>
      'That session is no longer available.';

  @override
  String get ownerSessionsIssueConflict =>
      'That change isn\'t allowed right now.';

  @override
  String get ownerSessionsIssueThrottled =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get ownerSessionsIssueTitleRequired => 'Enter a session title.';

  @override
  String get ownerSessionsIssueTitleTooLong =>
      'Session titles must be 100 characters or fewer.';

  @override
  String get ownerSessionsIssueInvalidRequest =>
      'Check the session title and try again.';

  @override
  String get ownerSessionsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get ownerSessionsIssueGeneric =>
      'We couldn\'t complete that. Try again.';

  @override
  String get ownerSessionsNoPreview => 'No messages yet';

  @override
  String get ownerSessionsStatusActive => 'Active';

  @override
  String get ownerSessionsStatusClosed => 'Closed';

  @override
  String get ownerSessionsStatusDeleted => 'Deleted';

  @override
  String ownerSessionsMenuFor(String title) {
    return 'Actions for $title';
  }

  @override
  String get ownerSessionsMenuEditAction => 'Edit';

  @override
  String get ownerSessionsMenuDeleteAction => 'Delete';

  @override
  String get ownerSessionsEditTitle => 'Edit session';

  @override
  String ownerSessionsRenameFor(String title) {
    return 'Rename $title';
  }

  @override
  String ownerSessionsDeleteFor(String title) {
    return 'Delete $title';
  }

  @override
  String get ownerSessionsRenameFieldLabel => 'Session title';

  @override
  String get ownerSessionsRenameHelper => 'Titles can be up to 100 characters.';

  @override
  String get ownerSessionsRenameSaveAction => 'Save title';

  @override
  String get ownerSessionsRenameSaving => 'Saving title…';

  @override
  String get ownerSessionsDeleteConfirmTitle => 'Delete this session?';

  @override
  String ownerSessionsDeleteConfirmMessage(String title) {
    return 'This deletes the session \"$title\" and all its messages.';
  }

  @override
  String get ownerSessionsDeleteConfirmConsequence =>
      'Its content stops appearing in Owner Sessions and in later session searches. This can\'t be undone.';

  @override
  String get ownerSessionsDeleteConfirmAction => 'Delete session';

  @override
  String ownerSessionsDeleteError(String title) {
    return 'We couldn\'t delete \"$title\". Try again.';
  }

  @override
  String get ownerSessionsDeleteOfflineReason =>
      'You\'re offline. Reconnect to delete this session.';

  @override
  String ownerSessionsFeedbackRenamed(String title) {
    return 'Renamed the session to \"$title\".';
  }

  @override
  String ownerSessionsFeedbackDeleted(String title) {
    return 'Deleted the session \"$title\".';
  }
}
