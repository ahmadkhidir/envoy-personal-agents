// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'memory_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class MemoryLocalizationsEn extends MemoryLocalizations {
  MemoryLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get memoryTitle => 'Memory';

  @override
  String get memoryListHeading => 'Confirmed memory';

  @override
  String get memoryListDescription =>
      'Details your personal agent carries into later sessions.';

  @override
  String get memoryLoading => 'Loading confirmed memory…';

  @override
  String get memoryLoadErrorTitle => 'We couldn\'t load your confirmed memory';

  @override
  String get memoryRefreshErrorTitle =>
      'We couldn\'t refresh your confirmed memory';

  @override
  String get memoryOfflineTitle => 'You\'re offline';

  @override
  String get memoryOfflineMessage =>
      'Showing the confirmed memory saved on this device. Reconnect to add, correct, or delete details.';

  @override
  String get memoryOfflineNoCacheMessage =>
      'Reconnect to load your confirmed memory.';

  @override
  String get memoryOfflineBlockedReason =>
      'Adding, correcting, and deleting details are unavailable until you reconnect.';

  @override
  String get memoryDeleteOfflineReason => 'Reconnect to delete this detail.';

  @override
  String get memoryAddAction => 'Add detail';

  @override
  String get memoryEditAction => 'Edit';

  @override
  String get memoryDeleteAction => 'Delete memory';

  @override
  String get memoryEmptyTitle => 'No confirmed memory yet';

  @override
  String get memoryEmptyMessage =>
      'Only details you confirm carry into later sessions. Start an owner session to talk something through.';

  @override
  String get memoryEmptyAction => 'Start an owner session';

  @override
  String memoryUpdatedAt(String date) {
    return 'Updated $date';
  }

  @override
  String get memoryEditorNewTitle => 'New detail';

  @override
  String get memoryEditorEditTitle => 'Correct detail';

  @override
  String get memoryLabelFieldLabel => 'Label';

  @override
  String get memoryLabelFieldHelper => 'A short name for what to remember.';

  @override
  String get memoryDetailFieldLabel => 'Detail';

  @override
  String get memoryDetailFieldHelper =>
      'What your personal agent should remember in later sessions.';

  @override
  String get memorySaveNewAction => 'Save detail';

  @override
  String get memorySaveCorrectionAction => 'Save correction';

  @override
  String get memorySavingAction => 'Saving…';

  @override
  String get memoryCancelAction => 'Cancel';

  @override
  String get memoryEditorSaveErrorTitle => 'We couldn\'t save that detail';

  @override
  String get memoryEditorOfflineReason => 'Reconnect to save this detail.';

  @override
  String get memoryDeleteTitle => 'Delete this detail?';

  @override
  String memoryDeleteMessage(String label) {
    return 'Delete \"$label\" from what your personal agent remembers? Later sessions will no longer use it.';
  }

  @override
  String get memoryDeleteConsequence =>
      'The detail stops carrying into later owner sessions.';

  @override
  String get memoryDeleteConfirm => 'Delete memory';

  @override
  String get memoryDeleteErrorMessage =>
      'We couldn\'t delete that detail. It is still active. Try again.';

  @override
  String get memoryFeedbackAdded => 'Detail saved for later sessions.';

  @override
  String get memoryFeedbackCorrected => 'Detail corrected for later sessions.';

  @override
  String get memoryFeedbackDeleted =>
      'Detail deleted. Later sessions won\'t use it.';

  @override
  String get memoryIssueOffline => 'Reconnect to continue.';

  @override
  String get memoryIssueAwaitingRefresh =>
      'Waiting for your latest memory before this can be saved.';

  @override
  String get memoryIssueReconciliationFailed =>
      'Your latest memory couldn\'t be refreshed. Try again before making changes.';

  @override
  String get memoryIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get memoryIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get memoryIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get memoryIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get memoryIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get memoryIssueNotFound => 'That detail is no longer available.';

  @override
  String get memoryIssueConflict =>
      'That detail changed in another place. Refresh and try again.';

  @override
  String memoryIssueThrottled(int seconds) {
    return 'Too many requests. Try again in $seconds seconds.';
  }

  @override
  String get memoryIssueThrottledNoWait =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get memoryIssueValidation =>
      'Check the label and detail, then try again.';

  @override
  String get memoryIssueLabelRequired => 'Enter a label for this detail.';

  @override
  String get memoryIssueDetailRequired => 'Enter the detail to remember.';

  @override
  String get memoryIssueLabelTooLong =>
      'Label must be 100 characters or fewer.';

  @override
  String get memoryIssueDetailTooLong =>
      'Detail must be 5000 characters or fewer.';

  @override
  String get memoryIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get memoryIssueGeneric => 'We couldn\'t complete that. Try again.';
}
