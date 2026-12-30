// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'settings_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class SettingsLocalizationsEn extends SettingsLocalizations {
  SettingsLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLoading => 'Loading your settings…';

  @override
  String get settingsLoadErrorTitle => 'We couldn\'t load your settings';

  @override
  String get settingsRefreshErrorTitle => 'We couldn\'t refresh your settings';

  @override
  String get settingsOfflineTitle => 'You\'re offline';

  @override
  String get settingsOfflineMessage =>
      'Showing the settings saved on this device. Reconnect to change your account.';

  @override
  String get settingsOfflineNoCacheMessage =>
      'Reconnect to load your settings.';

  @override
  String get settingsOfflineBlockedReason =>
      'Profile, email, security, privacy request, and account lifecycle changes are unavailable until you reconnect.';

  @override
  String get settingsLegalGateBlockedReason =>
      'Accept the updated legal documents before changing account or security settings.';

  @override
  String get settingsIssueNetwork =>
      'Couldn\'t connect to Envoy. Check your connection and try again.';

  @override
  String get settingsIssueService =>
      'Envoy is having trouble right now. Try again in a moment.';

  @override
  String get settingsIssueUnexpected =>
      'Envoy returned an unexpected response. Try again.';

  @override
  String get settingsIssueUnauthorized =>
      'Your session ended. Sign in again to continue.';

  @override
  String get settingsIssuePermission =>
      'Your account can\'t make that change right now.';

  @override
  String get settingsIssueNotFound => 'That item is no longer available.';

  @override
  String get settingsIssueConflict =>
      'That change conflicts with the latest account state. Refresh and try again.';

  @override
  String settingsIssueThrottled(int seconds) {
    return 'Too many requests. Try again in $seconds seconds.';
  }

  @override
  String get settingsIssueThrottledNoWait =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get settingsIssueBusy =>
      'An action is already in progress. Wait for it to finish.';

  @override
  String get settingsIssueOffline => 'Reconnect to continue.';

  @override
  String get settingsIssueAwaitingRefresh =>
      'Waiting for your latest settings before this change can be saved.';

  @override
  String get settingsIssueReconciliationFailed =>
      'Your latest settings couldn\'t be refreshed. Try again before making changes.';

  @override
  String get settingsIssueLegalGate =>
      'Accept the updated legal documents before changing account or security settings.';

  @override
  String get settingsIssueDisplayNameRequired => 'Enter a display name.';

  @override
  String get settingsIssueDisplayNameTooLong =>
      'Display name must be 100 characters or fewer.';

  @override
  String get settingsIssueLocaleRequired => 'Enter a locale, such as en-US.';

  @override
  String get settingsIssueLocaleTooLong =>
      'Locale must be 20 characters or fewer.';

  @override
  String get settingsIssueEmailRequired => 'Enter a new email address.';

  @override
  String get settingsIssueEmailInvalid => 'Enter a valid email address.';

  @override
  String get settingsIssueCodeRequired =>
      'Enter the verification code from your email.';

  @override
  String get settingsIssueCredentialRequired =>
      'Enter a new sign-in credential.';

  @override
  String get settingsIssueSettingsUnavailable =>
      'This device couldn\'t open Envoy\'s notification settings. Open your device Settings app instead.';

  @override
  String get settingsIssueDownloadUnavailable =>
      'This completed export isn\'t available to download right now.';

  @override
  String get settingsIssueExportDeliveryFailed =>
      'The export couldn\'t be saved or shared. Try again.';

  @override
  String get settingsIssueGeneric => 'We couldn\'t complete that. Try again.';

  @override
  String get settingsAccountDetailsHeading => 'Account details';

  @override
  String get settingsAccountDetailsDescription =>
      'Keep the name and locale your personal agent uses.';

  @override
  String get settingsDisplayNameLabel => 'Display name';

  @override
  String get settingsLocaleLabel => 'Locale';

  @override
  String get settingsLocaleHelper => 'Use a language tag like en-US.';

  @override
  String get settingsSaveProfileAction => 'Save profile';

  @override
  String get settingsSavingProfile => 'Saving profile…';

  @override
  String get settingsProfileErrorTitle => 'We couldn\'t save your profile';

  @override
  String get settingsCurrentEmailLabel => 'Current email';

  @override
  String settingsEmailVerifiedAt(String date) {
    return 'Verified $date';
  }

  @override
  String get settingsEmailNotVerified => 'Not verified yet';

  @override
  String get settingsEmailChangeHeading => 'Change email';

  @override
  String get settingsNewEmailLabel => 'New email address';

  @override
  String get settingsSendVerificationCodeAction => 'Send verification code';

  @override
  String get settingsSendingCode => 'Sending verification code…';

  @override
  String get settingsEmailErrorTitle => 'We couldn\'t start the email change';

  @override
  String get settingsPendingEmailTitle => 'Verify your new email';

  @override
  String settingsPendingEmailMessage(String email) {
    return 'We sent a verification code to $email. Your current email stays active until you verify it.';
  }

  @override
  String get settingsResendCodeAction => 'Resend code';

  @override
  String get settingsResendingCode => 'Resending code…';

  @override
  String get settingsCancelEmailChangeAction => 'Cancel email change';

  @override
  String get settingsCancellingEmailChange => 'Cancelling email change…';

  @override
  String get settingsResendErrorTitle => 'We couldn\'t resend the code';

  @override
  String get settingsCancelErrorTitle => 'We couldn\'t cancel the email change';

  @override
  String get settingsVerificationCodeLabel => 'Verification code';

  @override
  String get settingsVerifyEmailAction => 'Verify new email';

  @override
  String get settingsVerifyingEmail => 'Verifying new email…';

  @override
  String get settingsCodeErrorTitle => 'That code didn\'t work';

  @override
  String get settingsSecurityHeading => 'Sign-in security';

  @override
  String get settingsMfaTitle => 'Multi-factor authentication';

  @override
  String get settingsMfaDescription =>
      'When on, signing in asks for a second-factor code sent to your email after your password is verified.';

  @override
  String get settingsMfaErrorTitle =>
      'We couldn\'t update multi-factor authentication';

  @override
  String get settingsCredentialHeading => 'Change sign-in credential';

  @override
  String get settingsNewCredentialLabel => 'New sign-in credential';

  @override
  String get settingsCredentialHelper =>
      'Saving a new credential records the change time and signs out your other active sessions.';

  @override
  String get settingsUpdateCredentialAction => 'Update sign-in credential';

  @override
  String get settingsUpdatingCredential => 'Updating sign-in credential…';

  @override
  String get settingsCredentialErrorTitle =>
      'We couldn\'t update your sign-in credential';

  @override
  String settingsCredentialLastChanged(String date) {
    return 'Last changed $date';
  }

  @override
  String get settingsSessionsHeading => 'Active sessions';

  @override
  String get settingsSessionsLoading => 'Loading active sessions…';

  @override
  String get settingsSessionsErrorTitle => 'We couldn\'t load active sessions';

  @override
  String get settingsSessionsEmpty =>
      'Your active signed-in sessions will appear here.';

  @override
  String get settingsPlatformIos => 'iOS';

  @override
  String get settingsPlatformAndroid => 'Android';

  @override
  String settingsSessionPlatform(String platform) {
    return 'Platform: $platform';
  }

  @override
  String settingsSessionLastActive(String date) {
    return 'Last active $date';
  }

  @override
  String get settingsSessionStatusActive => 'Active';

  @override
  String get settingsSessionStatusRevoked => 'Revoked';

  @override
  String get settingsRevokeSessionAction => 'Revoke session';

  @override
  String get settingsRevokingSession => 'Revoking session…';

  @override
  String get settingsRevokeErrorTitle => 'We couldn\'t revoke that session';

  @override
  String get settingsLegalHeading => 'Legal documents';

  @override
  String get settingsLegalDocumentTerms => 'Terms of Service';

  @override
  String get settingsLegalDocumentPrivacy => 'Privacy Policy';

  @override
  String get settingsLegalDocumentAiDisclosure => 'AI Disclosure';

  @override
  String get settingsLegalLoading => 'Loading legal documents…';

  @override
  String get settingsLegalLoadErrorTitle => 'We couldn\'t load legal documents';

  @override
  String get settingsLegalPendingTitle =>
      'Updated legal documents need your acceptance';

  @override
  String get settingsLegalPendingMessage =>
      'Account and agent actions pause until you review and accept the updated versions.';

  @override
  String settingsLegalPendingSingle(String document) {
    return '$document has an updated version waiting.';
  }

  @override
  String settingsLegalPendingMultiple(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count legal documents have updated versions waiting.',
      one: '1 legal document has an updated version waiting.',
    );
    return '$_temp0';
  }

  @override
  String settingsLegalAcceptedVersion(String version, String date) {
    return 'Accepted version $version on $date';
  }

  @override
  String get settingsLegalNotAccepted => 'Not accepted yet';

  @override
  String settingsLegalCurrentVersion(String version) {
    return 'Current published version $version';
  }

  @override
  String get settingsLegalNeedsAcceptance => 'Needs acceptance';

  @override
  String get settingsLegalViewAction => 'View';

  @override
  String get settingsLegalAcceptAction => 'Accept';

  @override
  String get settingsLegalAccepting => 'Accepting…';

  @override
  String get settingsLegalAcceptErrorTitle =>
      'We couldn\'t save your acceptance';

  @override
  String get settingsNoLegalDocuments =>
      'No legal documents are available right now.';

  @override
  String get settingsPrivacyHeading => 'Privacy requests';

  @override
  String get settingsPrivacyDescription =>
      'Ask for a copy of your data, a correction, or erasure. Each request appears here with its status.';

  @override
  String get settingsPrivacyLoading => 'Loading privacy requests…';

  @override
  String get settingsPrivacyLoadErrorTitle =>
      'We couldn\'t load your privacy requests';

  @override
  String get settingsPrivacyEmptyTitle => 'No privacy requests yet';

  @override
  String get settingsPrivacyEmptyMessage =>
      'Request an export, access copy, correction, or erasure of your account data when you need it.';

  @override
  String get settingsPrivacyRequestExportAction => 'Request data export';

  @override
  String get settingsPrivacyRequestAccessAction => 'Request access';

  @override
  String get settingsPrivacyRequestCorrectionAction => 'Request correction';

  @override
  String get settingsPrivacyRequestErasureAction => 'Request erasure';

  @override
  String get settingsPrivacySubmittingAction => 'Sending request…';

  @override
  String get settingsPrivacySubmitErrorTitle =>
      'We couldn\'t submit that privacy request';

  @override
  String get settingsPrivacyExistingNotice =>
      'You already have an open request of this type. We\'ve shown it below instead of creating a duplicate.';

  @override
  String get settingsPrivacySubmittedNotice =>
      'Your privacy request was submitted.';

  @override
  String get settingsPrivacyTypeAccess => 'Access';

  @override
  String get settingsPrivacyTypeExport => 'Data export';

  @override
  String get settingsPrivacyTypeCorrection => 'Correction';

  @override
  String get settingsPrivacyTypeErasure => 'Erasure';

  @override
  String get settingsPrivacyStatusOpen => 'Open';

  @override
  String get settingsPrivacyStatusInProgress => 'In progress';

  @override
  String get settingsPrivacyStatusCompleted => 'Completed';

  @override
  String get settingsPrivacyStatusRejected => 'Rejected';

  @override
  String settingsPrivacyRequestedAt(String date) {
    return 'Requested $date';
  }

  @override
  String settingsPrivacyCompletedAt(String date) {
    return 'Completed $date';
  }

  @override
  String get settingsDownloadExportAction => 'Download data export';

  @override
  String get settingsDownloadingExport => 'Preparing your export…';

  @override
  String get settingsDownloadErrorTitle => 'We couldn\'t download that export';

  @override
  String get settingsDownloadUnavailable =>
      'This completed export isn\'t available to download right now.';

  @override
  String get settingsExportDeliveryFailed =>
      'The export couldn\'t be saved or shared. Try again.';

  @override
  String get settingsNavigationHeading => 'More settings';

  @override
  String get settingsNavAgentControls => 'Agent Controls';

  @override
  String get settingsNavAgentControlsDescription =>
      'Policies, connected accounts, and spending';

  @override
  String get settingsNavMemory => 'Memory';

  @override
  String get settingsNavMemoryDescription =>
      'What your personal agent remembers';

  @override
  String get settingsNavOnboarding => 'Onboarding';

  @override
  String get settingsNavOnboardingDescription => 'Reopen your setup checklist';

  @override
  String get settingsNavNotifications => 'Notifications';

  @override
  String get settingsNavNotificationsDescription =>
      'Invitations, approvals, and activity';

  @override
  String get settingsNavOwnerProfile => 'Owner Profile';

  @override
  String get settingsNavOwnerProfileDescription =>
      'What your personal agent knows about you';

  @override
  String get settingsNavPaymentMethods => 'Payment Methods';

  @override
  String get settingsNavPaymentMethodsDescription =>
      'Cards and purchase history';

  @override
  String get settingsNavSafetyHelp => 'Safety & Help';

  @override
  String get settingsNavSafetyHelpDescription =>
      'Blocked owners, reports, and support';

  @override
  String get settingsDeviceNotifications => 'Device notification settings';

  @override
  String get settingsDeviceNotificationsDescription =>
      'Open Envoy\'s notification settings on this device';

  @override
  String get settingsDeviceNotificationsErrorTitle =>
      'We couldn\'t open device settings';

  @override
  String get settingsDeviceNotificationsErrorMessage =>
      'Open your device Settings app to change notifications for Envoy.';

  @override
  String get settingsLifecycleHeading => 'Account lifecycle';

  @override
  String get settingsLifecycleDescription =>
      'Sign out on this device, or deactivate or delete your account.';

  @override
  String get settingsSignOutAction => 'Sign out';

  @override
  String get settingsSigningOut => 'Signing out…';

  @override
  String get settingsSignOutErrorTitle => 'We couldn\'t sign you out';

  @override
  String get settingsDeactivateAction => 'Deactivate account';

  @override
  String get settingsDeactivateTitle => 'Deactivate your account?';

  @override
  String settingsDeactivateMessage(String name) {
    return 'Deactivate $name\'s account? Your personal agent will stop all actions, and you\'ll be signed out.';
  }

  @override
  String get settingsDeactivateConsequence =>
      'You can reactivate the account the next time you sign in. Until then, your personal agent cannot act.';

  @override
  String get settingsDeactivateConfirm => 'Deactivate account';

  @override
  String get settingsDeactivateError =>
      'We couldn\'t deactivate your account. It is still active. Try again.';

  @override
  String get settingsDeleteAction => 'Delete account';

  @override
  String get settingsDeleteTitle => 'Delete your account?';

  @override
  String settingsDeleteMessage(String name) {
    return 'Delete $name\'s account? Your personal agent will stop all actions, and you\'ll be signed out.';
  }

  @override
  String get settingsDeleteConsequence =>
      'Account deletion is permanent. Data retention follows Envoy\'s retention rules.';

  @override
  String get settingsDeleteConfirm => 'Delete account';

  @override
  String get settingsDeleteError =>
      'We couldn\'t delete your account. It is still active. Try again.';

  @override
  String get settingsOfflineConfirmReason =>
      'Reconnect to confirm this account change.';

  @override
  String get settingsProfileSaved => 'Profile saved.';

  @override
  String get settingsEmailCodeSent => 'Verification code sent.';

  @override
  String get settingsEmailCodeResent => 'A new verification code was sent.';

  @override
  String get settingsEmailChangeCancelled => 'Email change cancelled.';

  @override
  String get settingsEmailVerified => 'Email updated.';

  @override
  String get settingsMfaUpdated => 'Multi-factor authentication updated.';

  @override
  String get settingsCredentialUpdated =>
      'Sign-in credential updated. Your other sessions were signed out.';

  @override
  String get settingsLegalAccepted => 'Legal document accepted.';

  @override
  String get settingsSessionRevoked => 'Session revoked.';

  @override
  String get settingsDownloadedExport =>
      'Your export is ready to save or share.';
}
