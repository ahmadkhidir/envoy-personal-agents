// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'profile_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class ProfileLocalizationsEn extends ProfileLocalizations {
  ProfileLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get profileTitle => 'Owner profile';

  @override
  String get profileLead =>
      'Tell your personal agent when you\'re free, what you prefer, and where your boundaries are.';

  @override
  String get profileLoading => 'Loading your owner profile…';

  @override
  String get profileLoadErrorTitle => 'We couldn\'t load your owner profile';

  @override
  String get profileRefreshErrorTitle =>
      'We couldn\'t refresh your owner profile';

  @override
  String get profileOfflineTitle => 'You\'re offline';

  @override
  String get profileOfflineMessage =>
      'Showing the owner profile saved on this device. Reconnect to save changes.';

  @override
  String get profileOfflineNoCacheMessage =>
      'Reconnect to load and edit your owner profile.';

  @override
  String get profileOfflineBlockedReason =>
      'Saving your owner profile is unavailable until you reconnect.';

  @override
  String get profileIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get profileIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get profileIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get profileIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get profileIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get profileIssueNotFound =>
      'That owner profile is no longer available.';

  @override
  String get profileIssueConflict =>
      'That change conflicts with your latest owner profile. Refresh and try again.';

  @override
  String profileIssueThrottled(int seconds) {
    return 'Too many requests. Try again in $seconds seconds.';
  }

  @override
  String get profileIssueThrottledNoWait =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get profileIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get profileIssueOffline => 'Reconnect to save your owner profile.';

  @override
  String get profileIssueAwaitingRefresh =>
      'Waiting for your latest owner profile before this can be saved.';

  @override
  String get profileIssueReconciliationFailed =>
      'Your latest owner profile couldn\'t be refreshed. Try again before saving.';

  @override
  String get profileIssueAvailabilityTooLong =>
      'Availability must be 2,000 characters or fewer.';

  @override
  String get profileIssuePreferencesTooLong =>
      'Preferences must be 2,000 characters or fewer.';

  @override
  String get profileIssueBoundariesTooLong =>
      'Boundaries must be 2,000 characters or fewer.';

  @override
  String get profileIssueNotLoaded =>
      'Reload your owner profile before saving.';

  @override
  String get profileIssueGeneric => 'We couldn\'t complete that. Try again.';

  @override
  String get profileAvailabilityLabel => 'Availability';

  @override
  String get profileAvailabilityHelper =>
      'When you\'re generally free, and how your personal agent should schedule around it.';

  @override
  String get profilePreferencesLabel => 'Preferences';

  @override
  String get profilePreferencesHelper =>
      'How you like plans, messages, and suggestions handled.';

  @override
  String get profileBoundariesLabel => 'Boundaries';

  @override
  String get profileBoundariesHelper =>
      'What your personal agent should never decide or share on your behalf.';

  @override
  String get profileSaveAction => 'Save profile';

  @override
  String get profileSaving => 'Saving profile…';

  @override
  String get profileSaved => 'Owner profile saved.';

  @override
  String get profileSaveErrorTitle => 'We couldn\'t save your owner profile';

  @override
  String get profileEmptyTitle => 'No profile details yet';

  @override
  String get profileEmptyMessage =>
      'Availability, preferences, and boundaries shape how your personal agent coordinates. Start with when you\'re available.';

  @override
  String get profileEmptyAction => 'Fill in availability';

  @override
  String get profilePolicyNote =>
      'Saved details stay available to your personal agent only inside the policy you set.';

  @override
  String get profilePolicyLink => 'Review policy limits';
}
