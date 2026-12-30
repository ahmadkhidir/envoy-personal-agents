/// Feature-local copy mapping for Screen 13 `/settings`
/// (`docs/Envoy/screens/13-settings.md`; NFR-027).
///
/// Maps controller failure categories, offline decisions, and contract enum
/// labels onto the Settings ARB catalog so no screen widget builds
/// user-facing sentences inline.
library;

import '../../core/contracts/contracts.dart';
import '../../core/offline/offline.dart';
import 'l10n/settings_l10n.dart';
import 'settings_controller.dart';

/// Owner-readable message for one Settings failure category.
String settingsIssueMessage(
  SettingsLocalizations l10n,
  SettingsIssue issue,
) {
  return switch (issue.kind) {
    SettingsIssueKind.offline => l10n.settingsIssueOffline,
    SettingsIssueKind.awaitingRefresh => l10n.settingsIssueAwaitingRefresh,
    SettingsIssueKind.reconciliationFailed =>
      l10n.settingsIssueReconciliationFailed,
    SettingsIssueKind.network => l10n.settingsIssueNetwork,
    SettingsIssueKind.serviceUnavailable => l10n.settingsIssueService,
    SettingsIssueKind.unexpectedResponse => l10n.settingsIssueUnexpected,
    SettingsIssueKind.unauthorized => l10n.settingsIssueUnauthorized,
    SettingsIssueKind.permissionDenied => l10n.settingsIssuePermission,
    SettingsIssueKind.notFound => l10n.settingsIssueNotFound,
    SettingsIssueKind.conflict => l10n.settingsIssueConflict,
    SettingsIssueKind.throttled => issue.retryAfterSeconds == null
        ? l10n.settingsIssueThrottledNoWait
        : l10n.settingsIssueThrottled(issue.retryAfterSeconds!),
    SettingsIssueKind.busy => l10n.settingsIssueBusy,
    SettingsIssueKind.legalGate => l10n.settingsIssueLegalGate,
    SettingsIssueKind.displayNameRequired =>
      l10n.settingsIssueDisplayNameRequired,
    SettingsIssueKind.displayNameTooLong =>
      l10n.settingsIssueDisplayNameTooLong,
    SettingsIssueKind.localeRequired => l10n.settingsIssueLocaleRequired,
    SettingsIssueKind.localeTooLong => l10n.settingsIssueLocaleTooLong,
    SettingsIssueKind.emailRequired => l10n.settingsIssueEmailRequired,
    SettingsIssueKind.emailInvalid => l10n.settingsIssueEmailInvalid,
    SettingsIssueKind.codeRequired => l10n.settingsIssueCodeRequired,
    SettingsIssueKind.credentialRequired =>
      l10n.settingsIssueCredentialRequired,
    SettingsIssueKind.settingsUnavailable =>
      l10n.settingsIssueSettingsUnavailable,
    SettingsIssueKind.downloadUnavailable =>
      l10n.settingsIssueDownloadUnavailable,
    SettingsIssueKind.exportDeliveryFailed =>
      l10n.settingsIssueExportDeliveryFailed,
    SettingsIssueKind.generic => l10n.settingsIssueGeneric,
  };
}

/// Owner-readable reason a blocked action cannot proceed.
String settingsBlockedReason(
  SettingsLocalizations l10n,
  OfflineBlockReason? reason,
) {
  return switch (reason) {
    OfflineBlockReason.offline => l10n.settingsOfflineBlockedReason,
    OfflineBlockReason.awaitingReconciliation =>
      l10n.settingsIssueAwaitingRefresh,
    OfflineBlockReason.reconciliationFailed =>
      l10n.settingsIssueReconciliationFailed,
    null => l10n.settingsIssueAwaitingRefresh,
  };
}

/// Owner-readable label for a signed-in session platform.
String settingsPlatformLabel(SettingsLocalizations l10n, Platform platform) {
  return switch (platform) {
    Platform.ios => l10n.settingsPlatformIos,
    Platform.android => l10n.settingsPlatformAndroid,
  };
}

/// Owner-readable label for a session lifecycle status.
String settingsSessionStatusLabel(
  SettingsLocalizations l10n,
  AccountSessionStatus status,
) {
  return switch (status) {
    AccountSessionStatus.active => l10n.settingsSessionStatusActive,
    AccountSessionStatus.revoked => l10n.settingsSessionStatusRevoked,
  };
}

/// Owner-readable label for a legal document type.
String settingsLegalDocumentTypeLabel(
  SettingsLocalizations l10n,
  LegalDocumentType type,
) {
  return switch (type) {
    LegalDocumentType.terms => l10n.settingsLegalDocumentTerms,
    LegalDocumentType.privacy => l10n.settingsLegalDocumentPrivacy,
    LegalDocumentType.aiDisclosure => l10n.settingsLegalDocumentAiDisclosure,
  };
}

/// Owner-readable label for a privacy request type.
String settingsPrivacyTypeLabel(
  SettingsLocalizations l10n,
  PrivacyRequestType type,
) {
  return switch (type) {
    PrivacyRequestType.access => l10n.settingsPrivacyTypeAccess,
    PrivacyRequestType.export => l10n.settingsPrivacyTypeExport,
    PrivacyRequestType.correction => l10n.settingsPrivacyTypeCorrection,
    PrivacyRequestType.erasure => l10n.settingsPrivacyTypeErasure,
  };
}

/// Owner-readable label for a privacy request status.
String settingsPrivacyStatusLabel(
  SettingsLocalizations l10n,
  PrivacyRequestStatus status,
) {
  return switch (status) {
    PrivacyRequestStatus.open => l10n.settingsPrivacyStatusOpen,
    PrivacyRequestStatus.inProgress => l10n.settingsPrivacyStatusInProgress,
    PrivacyRequestStatus.completed => l10n.settingsPrivacyStatusCompleted,
    PrivacyRequestStatus.rejected => l10n.settingsPrivacyStatusRejected,
  };
}

/// Action label for submitting one privacy request type.
String settingsPrivacyRequestActionLabel(
  SettingsLocalizations l10n,
  PrivacyRequestType type,
) {
  return switch (type) {
    PrivacyRequestType.access => l10n.settingsPrivacyRequestAccessAction,
    PrivacyRequestType.export => l10n.settingsPrivacyRequestExportAction,
    PrivacyRequestType.correction =>
      l10n.settingsPrivacyRequestCorrectionAction,
    PrivacyRequestType.erasure => l10n.settingsPrivacyRequestErasureAction,
  };
}

/// Title used when a legal acceptance attempt fails.
String settingsLegalAcceptErrorTitle(SettingsLocalizations l10n) =>
    l10n.settingsLegalAcceptErrorTitle;
