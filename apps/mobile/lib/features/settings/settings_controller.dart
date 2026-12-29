/// State controller for Screen 13 `/settings`
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`).
///
/// Owns profile and email changes, Core Service MFA and sign-in credential
/// settings, active sessions, legal document acceptance, privacy requests and
/// export download, notification settings link, account lifecycle actions, and
/// sign-out. All Core Service traffic goes through the single typed contract
/// client (`C-007`, `C-008`, `C-011`–`C-018`) and authentication session
/// cleanup goes through [AuthGateway] (`C-006`).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_routes.dart';
import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';
import '../notifications/device_registration_state.dart';
import 'settings_platform.dart';

/// Per-screen configuration for the Settings controller.
typedef SettingsControllerConfig = ({
  NotificationSettingsLauncher? notificationSettingsLauncher,
  ExportFileSaver? exportFileSaver,
  String? deviceRegistrationId,
  Future<String?> Function()? deviceRegistrationIdProvider,
  DateTime Function()? now,
});

final settingsControllerConfigProvider =
    Provider<SettingsControllerConfig>((ref) {
      return (
        notificationSettingsLauncher: null,
        exportFileSaver: null,
        deviceRegistrationId: null,
        deviceRegistrationIdProvider: () async =>
            ref
                .read(activeDeviceRegistrationProvider.notifier)
                .deviceRegistrationId,
        now: null,
      );
    });

final settingsControllerProvider =
    NotifierProvider<SettingsController, int>(SettingsController.new);

/// Owner-readable failure thrown by destructive account lifecycle actions so
/// the shared destructive confirmation can show it inline with retry.
class SettingsActionException implements Exception {
  const SettingsActionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Drives every Screen 13 state without navigation.
///
/// No mutation is attempted while offline or while a current legal document
/// version awaits acceptance. Reconnect refreshes server reads but never
/// auto-retries an unconfirmed mutation (`apps/mobile/AGENTS.md` offline and
/// reconciliation invariant).
class SettingsController extends EnvoyNotifier {
  static const String _accountCacheKey = 'settings.account';
  static const String _legalCacheKey = 'settings.legal';
  static const String _sessionsCacheKey = 'settings.sessions';
  static const String _privacyCacheKey = 'settings.privacy';

  static const String _connectionMessage =
      "Couldn't connect to Envoy. Check your connection and try again.";
  static const String _unexpectedResponseMessage =
      'Envoy returned an unexpected response. Try again.';
  static const String _offlineReason =
      "You're offline. Reconnect to make changes.";
  static const String _legalBlockReason =
      'Accept the updated legal documents before changing your account.';

  late final AuthGateway authGateway;
  late final CoreServiceClient coreClient;
  late final OfflineCache? offlineCache;
  late final NotificationSettingsLauncher notificationSettingsLauncher;
  late final ExportFileSaver exportFileSaver;

  /// Device push registration id supplied to `C-006` sign-out, when known.
  late final String? deviceRegistrationId;

  /// Optional resolver for the current device push registration id.
  late final Future<String?> Function()? deviceRegistrationIdProvider;

  late final DateTime Function() _now;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  late bool _isOffline;
  bool _isInitialLoading = true;
  bool _hasInitialized = false;
  Future<void>? _initializeFuture;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    final SettingsControllerConfig config = ref.watch(
      settingsControllerConfigProvider,
    );
    authGateway = ref.watch(authGatewayProvider);
    coreClient = ref.watch(coreServiceClientProvider);
    offlineCache = ref.watch(offlineCacheProvider);
    notificationSettingsLauncher =
        config.notificationSettingsLauncher ??
        const PlatformNotificationSettingsLauncher();
    exportFileSaver = config.exportFileSaver ?? LocalExportFileSaver();
    deviceRegistrationId = config.deviceRegistrationId;
    deviceRegistrationIdProvider = config.deviceRegistrationIdProvider;
    _now = config.now ?? DateTime.now;
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    _isOffline = connectivity.current == ConnectionStatus.offline;
    _connectivitySubscription = connectivity.changes.listen(
      _onConnectivityChanged,
    );
    ref.onDispose(() {
      _disposed = true;
      markDisposed();
      unawaited(_connectivitySubscription?.cancel());
    });
    return revision;
  }

  AccountView? _account;
  List<LegalAcceptanceStatus> _legalStatuses = const <LegalAcceptanceStatus>[];
  List<AccountSession> _sessions = const <AccountSession>[];
  List<PrivacyRequest> _privacyRequests = const <PrivacyRequest>[];

  String _displayNameDraft = '';
  String _localeDraft = '';
  String _newEmailDraft = '';
  String _verificationCodeDraft = '';
  bool _mfaDraft = false;
  String _newCredentialDraft = '';

  String? _accountLoadError;
  String? _profileSaveError;
  String? _displayNameError;
  String? _localeError;
  String? _emailInputError;
  String? _emailChangeError;
  String? _emailResendError;
  String? _emailCancelError;
  String? _verificationCodeError;
  String? _emailVerifyError;
  String? _mfaSaveError;
  String? _credentialFieldError;
  String? _credentialSaveError;
  String? _sessionsLoadError;
  String? _revokeSessionError;
  String? _failedRevokeSessionId;
  String? _legalLoadError;
  String? _legalAcceptError;
  LegalDocumentType? _legalAcceptErrorType;
  String? _legalDocumentError;
  String? _privacyLoadError;
  String? _privacyCreateError;
  PrivacyRequestType? _failedPrivacyRequestType;
  String? _downloadError;
  String? _failedDownloadRequestId;
  String? _notificationSettingsError;
  String? _signOutError;

  bool _isLoadingAccount = false;
  bool _isSavingProfile = false;
  bool _isChangingEmail = false;
  bool _isResendingEmail = false;
  bool _isCancellingEmail = false;
  bool _isVerifyingEmail = false;
  bool _isSavingMfa = false;
  bool _isChangingCredential = false;
  bool _isLoadingSessions = false;
  String? _revokingSessionId;
  bool _isLoadingLegal = false;
  LegalDocumentType? _acceptingLegalType;
  bool _isLoadingLegalDocument = false;
  LegalDocumentType? _legalDocumentType;
  LegalDocument? _legalDocument;
  final Map<LegalDocumentType, String> _viewedLegalVersions =
      <LegalDocumentType, String>{};
  bool _isLoadingPrivacy = false;
  PrivacyRequestType? _submittingPrivacyType;
  String? _downloadingPrivacyId;
  bool _isOpeningNotificationSettings = false;
  bool _isSigningOut = false;
  bool _isDeactivating = false;
  bool _isDeleting = false;

  String? _feedback;
  String? _exitRoute;

  // ---------------------------------------------------------------------------
  // Read-only state exposed to the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _isOffline;
  bool get isInitialLoading => _isInitialLoading;
  bool get hasInitialized => _hasInitialized;

  AccountView? get account => _account;
  List<LegalAcceptanceStatus> get legalStatuses => _legalStatuses;
  List<LegalAcceptanceStatus> get pendingLegalStatuses =>
      List<LegalAcceptanceStatus>.unmodifiable(
        _legalStatuses.where(
          (LegalAcceptanceStatus status) => status.requiresAcceptance,
        ),
      );
  List<AccountSession> get sessions => _sessions;
  List<PrivacyRequest> get privacyRequests => _privacyRequests;

  String get displayName => _displayNameDraft;
  String get locale => _localeDraft;
  String get newEmail => _newEmailDraft;
  String get verificationCode => _verificationCodeDraft;
  bool get mfaDraft => _mfaDraft;
  String get newCredential => _newCredentialDraft;
  String get currentEmail => _account?.email ?? '';
  String? get pendingEmail => _account?.pendingEmail;

  String? get accountLoadError => _accountLoadError;
  String? get profileSaveError => _profileSaveError;
  String? get displayNameError => _displayNameError;
  String? get localeError => _localeError;
  String? get emailInputError => _emailInputError;
  String? get emailChangeError => _emailChangeError;
  String? get emailResendError => _emailResendError;
  String? get emailCancelError => _emailCancelError;
  String? get verificationCodeError => _verificationCodeError;
  String? get emailVerifyError => _emailVerifyError;
  String? get mfaSaveError => _mfaSaveError;
  String? get credentialFieldError => _credentialFieldError;
  String? get credentialSaveError => _credentialSaveError;
  String? get sessionsLoadError => _sessionsLoadError;
  String? get revokeSessionError => _revokeSessionError;
  String? get failedRevokeSessionId => _failedRevokeSessionId;
  String? get legalLoadError => _legalLoadError;
  String? get legalAcceptError => _legalAcceptError;
  LegalDocumentType? get legalAcceptErrorType => _legalAcceptErrorType;
  String? get legalDocumentError => _legalDocumentError;
  String? get privacyLoadError => _privacyLoadError;
  String? get privacyCreateError => _privacyCreateError;
  PrivacyRequestType? get failedPrivacyRequestType => _failedPrivacyRequestType;
  String? get downloadError => _downloadError;
  String? get failedDownloadRequestId => _failedDownloadRequestId;
  String? get notificationSettingsError => _notificationSettingsError;
  String? get signOutError => _signOutError;

  bool get isLoadingAccount => _isLoadingAccount;
  bool get isSavingProfile => _isSavingProfile;
  bool get isChangingEmail => _isChangingEmail;
  bool get isResendingEmail => _isResendingEmail;
  bool get isCancellingEmail => _isCancellingEmail;
  bool get isVerifyingEmail => _isVerifyingEmail;
  bool get isEmailBusy =>
      _isChangingEmail ||
      _isResendingEmail ||
      _isCancellingEmail ||
      _isVerifyingEmail;
  bool get isSavingMfa => _isSavingMfa;
  bool get isChangingCredential => _isChangingCredential;
  bool get isLoadingSessions => _isLoadingSessions;
  String? get revokingSessionId => _revokingSessionId;
  bool get isLoadingLegal => _isLoadingLegal;
  LegalDocumentType? get acceptingLegalType => _acceptingLegalType;
  bool get isLoadingLegalDocument => _isLoadingLegalDocument;
  LegalDocumentType? get legalDocumentType => _legalDocumentType;
  LegalDocument? get legalDocument => _legalDocument;
  bool get isLoadingPrivacy => _isLoadingPrivacy;
  PrivacyRequestType? get submittingPrivacyType => _submittingPrivacyType;
  String? get downloadingPrivacyId => _downloadingPrivacyId;
  bool get isOpeningNotificationSettings => _isOpeningNotificationSettings;
  bool get isSigningOut => _isSigningOut;
  bool get isDeactivating => _isDeactivating;
  bool get isDeleting => _isDeleting;

  bool get requiresLegalReacceptance => _legalStatuses.any(
    (LegalAcceptanceStatus status) => status.requiresAcceptance,
  );

  bool get accountMutationsBlocked => requiresLegalReacceptance;

  bool get canSaveProfile =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !_isSavingProfile &&
      _account != null;
  bool get canChangeEmail =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !isEmailBusy &&
      _account != null &&
      _account!.pendingEmail == null;
  bool get canResendVerificationCode =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !isEmailBusy &&
      _account?.pendingEmail != null;
  bool get canCancelPendingEmailChange =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !isEmailBusy &&
      _account?.pendingEmail != null;
  bool get canVerifyNewEmail =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !isEmailBusy &&
      _account?.pendingEmail != null;
  bool get canSaveMfa =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !_isSavingMfa &&
      _account != null &&
      _mfaDraft != (_account?.mfaEnabled ?? false);
  bool get canChangeCredential =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !_isChangingCredential &&
      _account != null;
  bool get canSignOut =>
      !_isOffline && !_isSigningOut && !_isDeactivating && !_isDeleting;
  bool get canDeactivate =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !_isSigningOut &&
      !_isDeactivating &&
      !_isDeleting &&
      _account != null;
  bool get canDelete =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      !_isSigningOut &&
      !_isDeactivating &&
      !_isDeleting &&
      _account != null;

  bool isRevokingSession(String sessionId) => _revokingSessionId == sessionId;

  bool canRevokeSession(String sessionId) =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      _revokingSessionId == null &&
      !_isSigningOut &&
      !_isDeactivating &&
      !_isDeleting &&
      _account != null &&
      sessionId.isNotEmpty;

  bool isAcceptingLegal(LegalDocumentType type) => _acceptingLegalType == type;

  bool hasViewedLegalDocument(LegalDocumentType type) {
    final LegalAcceptanceStatus? status = _findLegalStatus(type);
    if (status == null) {
      return false;
    }
    return _viewedLegalVersions[type] == status.currentDocument.version;
  }

  bool canAcceptLegalDocument(LegalDocumentType type) {
    final LegalAcceptanceStatus? status = _findLegalStatus(type);
    return !_isOffline &&
        status != null &&
        status.requiresAcceptance &&
        hasViewedLegalDocument(type) &&
        _acceptingLegalType == null;
  }

  bool canViewLegalDocument() => !_isLoadingLegalDocument;

  bool isSubmittingPrivacy(PrivacyRequestType type) =>
      _submittingPrivacyType == type;

  bool isDownloadingPrivacy(String privacyRequestId) =>
      _downloadingPrivacyId == privacyRequestId;

  bool canRequestPrivacy(PrivacyRequestType type) =>
      !_isOffline &&
      !requiresLegalReacceptance &&
      _submittingPrivacyType == null &&
      _downloadingPrivacyId == null &&
      _account != null;

  bool canDownloadPrivacy(String privacyRequestId) =>
      !_isOffline &&
      _downloadingPrivacyId == null &&
      _account != null &&
      _privacyRequests.any(
        (PrivacyRequest request) =>
            request.id == privacyRequestId &&
            request.requestType == PrivacyRequestType.export &&
            request.status == PrivacyRequestStatus.completed,
      );

  /// One-shot feedback for the Settings Snackbar.
  String? takeFeedback() {
    final String? value = _feedback;
    _feedback = null;
    return value;
  }

  /// Destination to open after sign-out, deactivation, or deletion.
  String? get exitRoute => _exitRoute;

  /// Consumes [exitRoute] once the screen has navigated.
  void consumeExitRoute() {
    _exitRoute = null;
  }

  // ---------------------------------------------------------------------------
  // Initialization and reads
  // ---------------------------------------------------------------------------

  /// Loads account settings, legal acceptances, active sessions, and privacy
  /// requests once. Offline uses the display-only cache.
  Future<void> initialize() {
    if (_initializeFuture != null) {
      return _initializeFuture!;
    }
    final Future<void> future = _runInitialize();
    _initializeFuture = future;
    return future;
  }

  Future<void> _runInitialize() async {
    if (_isOffline) {
      await _loadCachedReadViews();
      _isInitialLoading = false;
      _hasInitialized = true;
      _notify();
      return;
    }
    _isInitialLoading = true;
    _notify();
    await refresh();
    if (_disposed) {
      return;
    }
    _isInitialLoading = false;
    _hasInitialized = true;
    _notify();
  }

  /// Reloads every server-owned read view. Used on reconnect; never retries an
  /// unconfirmed mutation.
  Future<void> refresh() async {
    if (_isOffline) {
      return;
    }
    await Future.wait<void>(<Future<void>>[
      loadAccount(),
      loadLegalAcceptances(),
      loadSessions(),
      loadPrivacyRequests(),
    ]);
  }

  Future<void> _refreshAfterReconnect() async {
    if (_disposed || _isOffline) {
      return;
    }
    final bool showInitial = _account == null;
    if (showInitial) {
      _isInitialLoading = true;
      _notify();
    }
    await refresh();
    if (_disposed) {
      return;
    }
    if (showInitial) {
      _isInitialLoading = false;
    }
    _hasInitialized = true;
    _notify();
  }

  Future<void> loadAccount() async {
    if (_isLoadingAccount || _isOffline) {
      return;
    }
    _isLoadingAccount = true;
    _accountLoadError = null;
    _notify();
    try {
      final AccountView loaded = await coreClient.getAccount();
      _account = loaded;
      _displayNameDraft = loaded.displayName;
      _localeDraft = loaded.locale;
      _mfaDraft = loaded.mfaEnabled ?? false;
      _displayNameError = null;
      _localeError = null;
      _profileSaveError = null;
      _accountLoadError = null;
      await _cacheAccount(loaded);
    } on CoreApiException catch (error) {
      _accountLoadError = _mapCoreError(
        error,
        fallback: "We couldn't load your account settings. Try again.",
      );
    } on CoreTransportException {
      _accountLoadError = _connectionMessage;
    } on CoreProtocolException {
      _accountLoadError = _unexpectedResponseMessage;
    } catch (_) {
      _accountLoadError = "We couldn't load your account settings. Try again.";
    } finally {
      _isLoadingAccount = false;
      _notify();
    }
  }

  Future<void> loadLegalAcceptances() async {
    if (_isLoadingLegal || _isOffline) {
      return;
    }
    _isLoadingLegal = true;
    _legalLoadError = null;
    _notify();
    try {
      final List<LegalAcceptanceStatus> loaded = await coreClient
          .listLegalAcceptances();
      _legalStatuses = List<LegalAcceptanceStatus>.unmodifiable(loaded);
      _legalLoadError = null;
      await _cacheLegalStatuses(_legalStatuses);
    } on CoreApiException catch (error) {
      _legalLoadError = _mapCoreError(
        error,
        fallback: "We couldn't load your legal documents. Try again.",
      );
    } on CoreTransportException {
      _legalLoadError = _connectionMessage;
    } on CoreProtocolException {
      _legalLoadError = _unexpectedResponseMessage;
    } catch (_) {
      _legalLoadError = "We couldn't load your legal documents. Try again.";
    } finally {
      _isLoadingLegal = false;
      _notify();
    }
  }

  Future<void> loadSessions() async {
    if (_isLoadingSessions || _isOffline) {
      return;
    }
    _isLoadingSessions = true;
    _sessionsLoadError = null;
    _notify();
    try {
      final List<AccountSession> loaded = await coreClient
          .listAccountSessions();
      _sessions = List<AccountSession>.unmodifiable(loaded);
      _sessionsLoadError = null;
      _revokeSessionError = null;
      _failedRevokeSessionId = null;
      await _cacheSessions(_sessions);
    } on CoreApiException catch (error) {
      _sessionsLoadError = _mapCoreError(
        error,
        fallback: "We couldn't load your active sessions. Try again.",
      );
    } on CoreTransportException {
      _sessionsLoadError = _connectionMessage;
    } on CoreProtocolException {
      _sessionsLoadError = _unexpectedResponseMessage;
    } catch (_) {
      _sessionsLoadError = "We couldn't load your active sessions. Try again.";
    } finally {
      _isLoadingSessions = false;
      _notify();
    }
  }

  Future<void> loadPrivacyRequests() async {
    if (_isLoadingPrivacy || _isOffline) {
      return;
    }
    _isLoadingPrivacy = true;
    _privacyLoadError = null;
    _notify();
    try {
      final List<PrivacyRequest> loaded = await coreClient
          .listPrivacyRequests();
      _privacyRequests = List<PrivacyRequest>.unmodifiable(loaded);
      _privacyLoadError = null;
      await _cachePrivacyRequests(_privacyRequests);
    } on CoreApiException catch (error) {
      _privacyLoadError = _mapCoreError(
        error,
        fallback: "We couldn't load your privacy requests. Try again.",
      );
    } on CoreTransportException {
      _privacyLoadError = _connectionMessage;
    } on CoreProtocolException {
      _privacyLoadError = _unexpectedResponseMessage;
    } catch (_) {
      _privacyLoadError = "We couldn't load your privacy requests. Try again.";
    } finally {
      _isLoadingPrivacy = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Profile and email (`C-011`, `C-013`)
  // ---------------------------------------------------------------------------

  void updateDisplayName(String value) {
    if (_displayNameDraft == value) {
      return;
    }
    _displayNameDraft = value;
    _displayNameError = null;
    _profileSaveError = null;
    _notify();
  }

  void updateLocale(String value) {
    if (_localeDraft == value) {
      return;
    }
    _localeDraft = value;
    _localeError = null;
    _profileSaveError = null;
    _notify();
  }

  /// Saves the displayed display name and locale through `C-011`.
  Future<void> saveProfile() async {
    if (_isOffline ||
        requiresLegalReacceptance ||
        _isSavingProfile ||
        _account == null) {
      return;
    }
    final String name = _displayNameDraft.trim();
    final String locale = _localeDraft.trim();
    _displayNameError = name.isEmpty
        ? 'Enter a display name.'
        : name.length > 100
        ? 'Use 100 characters or fewer.'
        : null;
    _localeError = locale.isEmpty
        ? 'Enter a locale.'
        : locale.length > 20
        ? 'Use 20 characters or fewer.'
        : null;
    if (_displayNameError != null || _localeError != null) {
      _profileSaveError = null;
      _notify();
      return;
    }
    _profileSaveError = null;
    _isSavingProfile = true;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(displayName: name, locale: locale),
      );
      await _applyAccount(updated, syncProfile: true);
      _displayNameError = null;
      _localeError = null;
      _profileSaveError = null;
      _feedback = 'Profile saved.';
    } on CoreApiException catch (error) {
      _profileSaveError = _mapCoreError(
        error,
        fallback: "We couldn't save your profile. Try again.",
      );
    } on CoreTransportException {
      _profileSaveError = _connectionMessage;
    } on CoreProtocolException {
      _profileSaveError = _unexpectedResponseMessage;
    } catch (_) {
      _profileSaveError = "We couldn't save your profile. Try again.";
    } finally {
      _isSavingProfile = false;
      _notify();
    }
  }

  void updateNewEmail(String value) {
    if (_newEmailDraft == value) {
      return;
    }
    _newEmailDraft = value;
    _emailInputError = null;
    _emailChangeError = null;
    _notify();
  }

  void updateVerificationCode(String value) {
    if (_verificationCodeDraft == value) {
      return;
    }
    _verificationCodeDraft = value;
    _verificationCodeError = null;
    _emailVerifyError = null;
    _notify();
  }

  /// Starts an email change through `C-013`; the new address stays pending
  /// until its verification code is accepted.
  Future<void> changeEmail() async {
    if (!canChangeEmail) {
      if (!_isOffline &&
          !requiresLegalReacceptance &&
          !isEmailBusy &&
          _account?.pendingEmail != null) {
        _emailChangeError = 'Verify or cancel the pending email change before starting another.';
        _notify();
      }
      return;
    }
    final String email = _newEmailDraft.trim();
    if (email.isEmpty) {
      _emailInputError = 'Enter a new email address.';
      _notify();
      return;
    }
    if (!contractEmailPattern.hasMatch(email)) {
      _emailInputError = 'Enter a valid email address.';
      _notify();
      return;
    }
    if (email.toLowerCase() == _account!.email.toLowerCase()) {
      _emailInputError = 'Enter a different email address.';
      _notify();
      return;
    }
    _emailInputError = null;
    _emailChangeError = null;
    _isChangingEmail = true;
    _notify();
    try {
      final AccountView updated = await coreClient.startOrResendEmailChange(
        EmailChangeRequest(email: email),
      );
      await _applyAccount(updated);
      _newEmailDraft = '';
      _verificationCodeDraft = '';
      _verificationCodeError = null;
      _emailVerifyError = null;
      _emailResendError = null;
      _emailCancelError = null;
      _feedback = 'Verification code sent to ${updated.pendingEmail ?? email}.';
    } on CoreApiException catch (error) {
      _emailChangeError = _mapCoreError(
        error,
        fallback: "We couldn't save the new email address. Try again.",
      );
    } on CoreTransportException {
      _emailChangeError = _connectionMessage;
    } on CoreProtocolException {
      _emailChangeError = _unexpectedResponseMessage;
    } catch (_) {
      _emailChangeError = "We couldn't save the new email address. Try again.";
    } finally {
      _isChangingEmail = false;
      _notify();
    }
  }

  /// Resends the verification code through `C-013`; earlier codes no longer
  /// work (`FEAT-014`).
  Future<void> resendVerificationCode() async {
    if (!canResendVerificationCode) {
      return;
    }
    final String pending = _account!.pendingEmail!;
    _emailResendError = null;
    _emailVerifyError = null;
    _verificationCodeDraft = '';
    _verificationCodeError = null;
    _isResendingEmail = true;
    _notify();
    try {
      final AccountView updated = await coreClient.startOrResendEmailChange(
        EmailChangeRequest(email: pending),
      );
      await _applyAccount(updated);
      _feedback =
          'A new verification code was sent. Earlier codes no longer work.';
    } on CoreApiException catch (error) {
      _emailResendError = _mapCoreError(
        error,
        fallback: "We couldn't resend the verification code. Try again.",
      );
    } on CoreTransportException {
      _emailResendError = _connectionMessage;
    } on CoreProtocolException {
      _emailResendError = _unexpectedResponseMessage;
    } catch (_) {
      _emailResendError =
          "We couldn't resend the verification code. Try again.";
    } finally {
      _isResendingEmail = false;
      _notify();
    }
  }

  /// Cancels a pending email change through `C-013` and keeps the old email.
  Future<void> cancelPendingEmailChange() async {
    if (!canCancelPendingEmailChange) {
      return;
    }
    _emailCancelError = null;
    _emailResendError = null;
    _emailVerifyError = null;
    _isCancellingEmail = true;
    _notify();
    try {
      final AccountView updated = await coreClient.cancelEmailChange();
      await _applyAccount(updated);
      _verificationCodeDraft = '';
      _verificationCodeError = null;
      _feedback =
          'Pending email change cancelled. Your current email is unchanged.';
    } on CoreApiException catch (error) {
      _emailCancelError = _mapCoreError(
        error,
        fallback: "We couldn't cancel the pending email change. Try again.",
      );
    } on CoreTransportException {
      _emailCancelError = _connectionMessage;
    } on CoreProtocolException {
      _emailCancelError = _unexpectedResponseMessage;
    } catch (_) {
      _emailCancelError =
          "We couldn't cancel the pending email change. Try again.";
    } finally {
      _isCancellingEmail = false;
      _notify();
    }
  }

  /// Verifies the pending email code through `C-013`; a wrong or expired code
  /// keeps the old email and pending notice.
  Future<void> verifyNewEmail() async {
    if (!canVerifyNewEmail) {
      return;
    }
    final String code = _verificationCodeDraft.trim();
    if (code.isEmpty) {
      _verificationCodeError = 'Enter the verification code.';
      _notify();
      return;
    }
    _verificationCodeError = null;
    _emailVerifyError = null;
    _isVerifyingEmail = true;
    _notify();
    try {
      final AccountView updated = await coreClient.verifyEmailChange(
        VerifyEmailChangeRequest(verificationCode: code),
      );
      await _applyAccount(updated);
      _verificationCodeDraft = '';
      _verificationCodeError = null;
      _emailVerifyError = null;
      _emailResendError = null;
      _emailCancelError = null;
      _feedback = 'Email updated to ${updated.email}.';
    } on CoreApiException catch (error) {
      _emailVerifyError = error.isConflict
          ? 'That code is wrong or expired. Check the latest email and try '
                'again.'
          : _mapCoreError(
              error,
              fallback: "We couldn't verify that code. Try again.",
            );
    } on CoreTransportException {
      _emailVerifyError = _connectionMessage;
    } on CoreProtocolException {
      _emailVerifyError = _unexpectedResponseMessage;
    } catch (_) {
      _emailVerifyError = "We couldn't verify that code. Try again.";
    } finally {
      _isVerifyingEmail = false;
      _notify();
    }
  }

  Future<void> retryEmailChange() => changeEmail();
  Future<void> retryResendVerificationCode() => resendVerificationCode();
  Future<void> retryCancelPendingEmailChange() => cancelPendingEmailChange();
  Future<void> retryVerifyNewEmail() => verifyNewEmail();

  // ---------------------------------------------------------------------------
  // Security (`C-011`, `C-014`, `C-015`)
  // ---------------------------------------------------------------------------

  void updateMfaDraft(bool value) {
    if (_isSavingMfa || _mfaDraft == value) {
      return;
    }
    _mfaDraft = value;
    _mfaSaveError = null;
    _notify();
  }

  /// Saves the displayed Core Service MFA gate setting through `C-011`.
  Future<void> saveMfaSetting() async {
    if (!canSaveMfa) {
      return;
    }
    _mfaSaveError = null;
    _isSavingMfa = true;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(mfaEnabled: _mfaDraft),
      );
      await _applyAccount(updated, syncMfa: true);
      _mfaSaveError = null;
      _feedback = _mfaDraft
          ? 'Multi-factor authentication is on. We will email you a code '
                'after you sign in.'
          : 'Multi-factor authentication is off.';
    } on CoreApiException catch (error) {
      _mfaSaveError = _mapCoreError(
        error,
        fallback: "We couldn't save the multi-factor setting. Try again.",
      );
    } on CoreTransportException {
      _mfaSaveError = _connectionMessage;
    } on CoreProtocolException {
      _mfaSaveError = _unexpectedResponseMessage;
    } catch (_) {
      _mfaSaveError = "We couldn't save the multi-factor setting. Try again.";
    } finally {
      _isSavingMfa = false;
      _notify();
    }
  }

  void updateNewCredential(String value) {
    if (_newCredentialDraft == value) {
      return;
    }
    _newCredentialDraft = value;
    _credentialFieldError = null;
    _credentialSaveError = null;
    _notify();
  }

  /// Changes the sign-in credential through `C-011`; the Core Service records
  /// the change time and revokes other active sessions.
  Future<void> changeSignInCredential() async {
    if (!canChangeCredential) {
      return;
    }
    final String credential = _newCredentialDraft;
    if (credential.trim().isEmpty) {
      _credentialFieldError = 'Enter a new sign-in credential.';
      _notify();
      return;
    }
    _credentialFieldError = null;
    _credentialSaveError = null;
    _isChangingCredential = true;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(newCredential: credential),
      );
      await _applyAccount(updated);
      _newCredentialDraft = '';
      _credentialFieldError = null;
      _credentialSaveError = null;
      _feedback =
          'Sign-in credential updated. Other active sessions were revoked.';
      await _refreshSessionsAfterMutation();
    } on CoreApiException catch (error) {
      _credentialSaveError = _mapCoreError(
        error,
        fallback: "We couldn't change your sign-in credential. Try again.",
      );
    } on CoreTransportException {
      _credentialSaveError = _connectionMessage;
    } on CoreProtocolException {
      _credentialSaveError = _unexpectedResponseMessage;
    } catch (_) {
      _credentialSaveError =
          "We couldn't change your sign-in credential. Try again.";
    } finally {
      _isChangingCredential = false;
      _notify();
    }
  }

  Future<void> _refreshSessionsAfterMutation() async {
    try {
      final List<AccountSession> loaded = await coreClient
          .listAccountSessions();
      _sessions = List<AccountSession>.unmodifiable(loaded);
      _sessionsLoadError = null;
      await _cacheSessions(_sessions);
    } catch (_) {
      // The credential change already succeeded; keep the previous list
      // readable rather than reporting a false failure.
    }
  }

  /// Revokes one active session through `C-015`.
  Future<void> revokeSession(String sessionId) async {
    if (!canRevokeSession(sessionId)) {
      return;
    }
    _revokeSessionError = null;
    _failedRevokeSessionId = null;
    _revokingSessionId = sessionId;
    _notify();
    try {
      final AccountSession revoked = await coreClient.revokeAccountSession(
        sessionId,
      );
      final List<AccountSession> updated = List<AccountSession>.of(_sessions);
      final int index = updated.indexWhere(
        (AccountSession session) => session.id == revoked.id,
      );
      if (index >= 0) {
        updated[index] = revoked;
      } else {
        updated.add(revoked);
      }
      _sessions = List<AccountSession>.unmodifiable(updated);
      await _cacheSessions(_sessions);
      _feedback = 'Session revoked.';
    } on CoreApiException catch (error) {
      _revokeSessionError = _mapCoreError(
        error,
        fallback: "We couldn't revoke that session. Try again.",
      );
      _failedRevokeSessionId = sessionId;
    } on CoreTransportException {
      _revokeSessionError = _connectionMessage;
      _failedRevokeSessionId = sessionId;
    } on CoreProtocolException {
      _revokeSessionError = _unexpectedResponseMessage;
      _failedRevokeSessionId = sessionId;
    } catch (_) {
      _revokeSessionError = "We couldn't revoke that session. Try again.";
      _failedRevokeSessionId = sessionId;
    } finally {
      _revokingSessionId = null;
      _notify();
    }
  }

  Future<void> retryRevokeSession() async {
    final String? sessionId = _failedRevokeSessionId;
    if (sessionId != null) {
      await revokeSession(sessionId);
    }
  }

  // ---------------------------------------------------------------------------
  // Legal documents (`C-007`, `C-008`)
  // ---------------------------------------------------------------------------

  LegalAcceptanceStatus? _findLegalStatus(LegalDocumentType type) {
    for (final LegalAcceptanceStatus status in _legalStatuses) {
      if (status.currentDocument.documentType == type) {
        return status;
      }
    }
    return null;
  }

  /// Loads the selected current legal document through `C-007` for the modal.
  /// Offline falls back to the cached current document text when available.
  Future<void> loadLegalDocument(LegalDocumentType type) async {
    if (_isLoadingLegalDocument) {
      return;
    }
    _legalDocumentType = type;
    _legalDocument = null;
    _legalDocumentError = null;
    _isLoadingLegalDocument = true;
    _notify();
    if (_isOffline) {
      final LegalDocument? cached = _findLegalStatus(type)?.currentDocument;
      _isLoadingLegalDocument = false;
      if (cached != null) {
        _legalDocument = cached;
        _viewedLegalVersions[type] = cached.version;
      } else {
        _legalDocumentError =
            "You're offline. Reconnect to load the legal document.";
      }
      _notify();
      return;
    }
    try {
      final List<LegalDocument> documents = await coreClient.listLegalDocuments(
        documentType: type,
      );
      LegalDocument? document;
      for (final LegalDocument candidate in documents) {
        if (candidate.documentType == type) {
          document = candidate;
          break;
        }
      }
      if (document == null) {
        _legalDocumentError =
            "That legal document isn't available right now. Try again.";
      } else {
        _legalDocument = document;
        _viewedLegalVersions[type] = document.version;
        final LegalAcceptanceStatus? status = _findLegalStatus(type);
        if (status != null &&
            status.currentDocument.version != document.version) {
          _replaceLegalStatus(
            type,
            LegalAcceptanceStatus(
              accepted: status.accepted,
              currentDocument: document,
              requiresAcceptance:
                  status.accepted?.documentVersion != document.version,
            ),
          );
          await _cacheLegalStatuses(_legalStatuses);
        }
      }
    } on CoreApiException catch (error) {
      _legalDocumentError = _mapCoreError(
        error,
        fallback: "The legal document couldn't be loaded. Try again.",
      );
    } on CoreTransportException {
      _legalDocumentError = _connectionMessage;
    } on CoreProtocolException {
      _legalDocumentError = _unexpectedResponseMessage;
    } catch (_) {
      _legalDocumentError = "The legal document couldn't be loaded. Try again.";
    } finally {
      _isLoadingLegalDocument = false;
      _notify();
    }
  }

  Future<void> retryLegalDocument() async {
    final LegalDocumentType? type = _legalDocumentType;
    if (type != null) {
      await loadLegalDocument(type);
    }
  }

  void _replaceLegalStatus(
    LegalDocumentType type,
    LegalAcceptanceStatus replacement,
  ) {
    final List<LegalAcceptanceStatus> updated = List<LegalAcceptanceStatus>.of(
      _legalStatuses,
    );
    final int index = updated.indexWhere(
      (LegalAcceptanceStatus status) =>
          status.currentDocument.documentType == type,
    );
    if (index >= 0) {
      updated[index] = replacement;
    } else {
      updated.add(replacement);
    }
    _legalStatuses = List<LegalAcceptanceStatus>.unmodifiable(updated);
  }

  /// Accepts the current published legal document version through `C-008`.
  Future<void> acceptLegalDocument(LegalDocumentType type) async {
    if (_isOffline || _acceptingLegalType != null) {
      return;
    }
    final LegalAcceptanceStatus? status = _findLegalStatus(type);
    if (status == null || !status.requiresAcceptance) {
      return;
    }
    if (!hasViewedLegalDocument(type)) {
      _legalAcceptError =
          'Open the updated legal document before accepting it.';
      _legalAcceptErrorType = null;
      _notify();
      return;
    }
    _legalAcceptError = null;
    _legalAcceptErrorType = null;
    _acceptingLegalType = type;
    _notify();
    try {
      final LegalAcceptance acceptance = await coreClient.acceptLegalDocument(
        AcceptLegalDocumentRequest(
          documentType: type,
          documentVersion: status.currentDocument.version,
        ),
      );
      try {
        final List<LegalAcceptanceStatus> loaded = await coreClient
            .listLegalAcceptances();
        _legalStatuses = List<LegalAcceptanceStatus>.unmodifiable(loaded);
        await _cacheLegalStatuses(_legalStatuses);
      } catch (_) {
        _replaceLegalStatus(
          type,
          LegalAcceptanceStatus(
            accepted: acceptance,
            currentDocument: status.currentDocument,
            requiresAcceptance: false,
          ),
        );
        await _cacheLegalStatuses(_legalStatuses);
      }
      _feedback = '${_legalDocumentLabel(type)} accepted.';
    } on CoreApiException catch (error) {
      _legalAcceptError = _mapCoreError(
        error,
        fallback: "We couldn't save your legal acceptance. Try again.",
      );
      _legalAcceptErrorType = type;
    } on CoreTransportException {
      _legalAcceptError = _connectionMessage;
      _legalAcceptErrorType = type;
    } on CoreProtocolException {
      _legalAcceptError = _unexpectedResponseMessage;
      _legalAcceptErrorType = type;
    } catch (_) {
      _legalAcceptError = "We couldn't save your legal acceptance. Try again.";
      _legalAcceptErrorType = type;
    } finally {
      _acceptingLegalType = null;
      _notify();
    }
  }

  Future<void> retryAcceptLegalDocument() async {
    final LegalDocumentType? type = _legalAcceptErrorType;
    if (type != null) {
      await acceptLegalDocument(type);
    }
  }

  // ---------------------------------------------------------------------------
  // Privacy requests and export (`C-016`, `C-017`)
  // ---------------------------------------------------------------------------

  /// Submits an access, export, correction, or erasure privacy request through
  /// `C-016`. A duplicate open request is shown once.
  Future<void> requestPrivacyRequest(PrivacyRequestType type) async {
    if (!canRequestPrivacy(type)) {
      return;
    }
    _privacyCreateError = null;
    _failedPrivacyRequestType = null;
    _submittingPrivacyType = type;
    _notify();
    try {
      final PrivacyRequest created = await coreClient.createPrivacyRequest(
        type,
      );
      final bool existed = _privacyRequests.any(
        (PrivacyRequest request) => request.id == created.id,
      );
      final List<PrivacyRequest> updated = List<PrivacyRequest>.of(
        _privacyRequests,
      );
      final int index = updated.indexWhere(
        (PrivacyRequest request) => request.id == created.id,
      );
      if (index >= 0) {
        updated[index] = created;
      } else {
        updated.insert(0, created);
      }
      _privacyRequests = List<PrivacyRequest>.unmodifiable(updated);
      await _cachePrivacyRequests(_privacyRequests);
      final String label = _privacyRequestLabel(type);
      _feedback = existed
          ? 'You already have an open ${label.toLowerCase()} request. It is '
                'shown below.'
          : '$label request submitted.';
    } on CoreApiException catch (error) {
      _privacyCreateError = _mapCoreError(
        error,
        fallback: "We couldn't submit your privacy request. Try again.",
      );
      _failedPrivacyRequestType = type;
    } on CoreTransportException {
      _privacyCreateError = _connectionMessage;
      _failedPrivacyRequestType = type;
    } on CoreProtocolException {
      _privacyCreateError = _unexpectedResponseMessage;
      _failedPrivacyRequestType = type;
    } catch (_) {
      _privacyCreateError =
          "We couldn't submit your privacy request. Try again.";
      _failedPrivacyRequestType = type;
    } finally {
      _submittingPrivacyType = null;
      _notify();
    }
  }

  Future<void> requestDataExport() =>
      requestPrivacyRequest(PrivacyRequestType.export);
  Future<void> requestDataCorrection() =>
      requestPrivacyRequest(PrivacyRequestType.correction);
  Future<void> requestDataErasure() =>
      requestPrivacyRequest(PrivacyRequestType.erasure);
  Future<void> requestDataAccess() =>
      requestPrivacyRequest(PrivacyRequestType.access);

  Future<void> retryPrivacyRequest() async {
    final PrivacyRequestType? type = _failedPrivacyRequestType;
    if (type != null) {
      await requestPrivacyRequest(type);
    }
  }

  /// Downloads a completed export through `C-017` and saves the single UTF-8
  /// JSON file named `envoy-export-<privacyRequestId>.json`.
  Future<void> downloadPrivacyExport(String privacyRequestId) async {
    if (_isOffline || _downloadingPrivacyId != null) {
      return;
    }
    PrivacyRequest? request;
    for (final PrivacyRequest candidate in _privacyRequests) {
      if (candidate.id == privacyRequestId) {
        request = candidate;
        break;
      }
    }
    if (request == null ||
        request.requestType != PrivacyRequestType.export ||
        request.status != PrivacyRequestStatus.completed) {
      _downloadError = 'No completed export is available to download yet.';
      _failedDownloadRequestId = privacyRequestId;
      _notify();
      return;
    }
    _downloadError = null;
    _failedDownloadRequestId = null;
    _downloadingPrivacyId = privacyRequestId;
    _notify();
    try {
      final PrivacyExportDownload download = await coreClient
          .downloadPrivacyExport(privacyRequestId);
      final String expectedFileName = 'envoy-export-$privacyRequestId.json';
      if (download.fileNameForRequest != expectedFileName) {
        throw CoreProtocolException(
          contractId: 'C-017',
          message: 'Export file name does not match the request.',
          correlationId: 'settings-export',
        );
      }
      final String jsonContent = jsonEncode(download.export.toJson());
      final SavedExportFile saved = await exportFileSaver.save(
        fileName: expectedFileName,
        jsonContent: jsonContent,
      );
      _feedback = 'Saved ${saved.fileName}.';
    } on CoreApiException catch (error) {
      _downloadError = error.isConflict || error.isNotFound
          ? "That export isn't available right now. Try again."
          : _mapCoreError(
              error,
              fallback: "We couldn't download your export. Try again.",
            );
      _failedDownloadRequestId = privacyRequestId;
    } on CoreTransportException {
      _downloadError = _connectionMessage;
      _failedDownloadRequestId = privacyRequestId;
    } on CoreProtocolException {
      _downloadError = _unexpectedResponseMessage;
      _failedDownloadRequestId = privacyRequestId;
    } catch (_) {
      _downloadError = "We couldn't download your export. Try again.";
      _failedDownloadRequestId = privacyRequestId;
    } finally {
      _downloadingPrivacyId = null;
      _notify();
    }
  }

  Future<void> retryDownloadExport() async {
    final String? requestId = _failedDownloadRequestId;
    if (requestId != null) {
      await downloadPrivacyExport(requestId);
    }
  }

  // ---------------------------------------------------------------------------
  // Notification settings, sign-out, and lifecycle
  // ---------------------------------------------------------------------------

  /// Opens the device notification settings for Envoy.
  Future<void> openNotificationSettings() async {
    if (_isOpeningNotificationSettings) {
      return;
    }
    _notificationSettingsError = null;
    _isOpeningNotificationSettings = true;
    _notify();
    try {
      await notificationSettingsLauncher.open();
      _feedback = 'Notification settings opened.';
    } on SettingsPlatformException catch (error) {
      _notificationSettingsError = error.message;
    } catch (_) {
      _notificationSettingsError =
          "We couldn't open notification settings on this device. Open your "
          'device settings and choose Envoy.';
    } finally {
      _isOpeningNotificationSettings = false;
      _notify();
    }
  }

  /// Revokes the active session and device push registration through `C-006`,
  /// clears the provider session, and returns to Sign In.
  Future<void> signOut() async {
    if (!canSignOut) {
      return;
    }
    _signOutError = null;
    _isSigningOut = true;
    _notify();
    try {
      String? registrationId = deviceRegistrationId;
      final Future<String?> Function()? provider = deviceRegistrationIdProvider;
      if (provider != null) {
        try {
          registrationId = await provider();
        } catch (_) {
          // Keep the configured registration id when the resolver fails.
        }
      }
      await coreClient.signOut(deviceRegistrationId: registrationId);
      await _completeExit();
      _feedback = 'You have been signed out.';
    } on CoreApiException catch (error) {
      if (error.sessionEnded || error.isUnauthorized) {
        await _completeExit();
        _feedback = 'You have been signed out.';
      } else {
        _signOutError = _mapCoreError(
          error,
          fallback: "We couldn't sign you out. Try again.",
        );
      }
    } on CoreTransportException {
      _signOutError = _connectionMessage;
    } on CoreProtocolException {
      _signOutError = _unexpectedResponseMessage;
    } catch (_) {
      _signOutError = "We couldn't sign you out. Try again.";
    } finally {
      _isSigningOut = false;
      _notify();
    }
  }

  Future<void> retrySignOut() => signOut();

  /// Deactivates the account through `C-012`, stops personal agent actions,
  /// and signs the owner out. Failures throw [SettingsActionException] for the
  /// destructive confirmation modal.
  Future<void> deactivateAccount() async {
    if (_isOffline) {
      throw const SettingsActionException(_offlineReason);
    }
    if (requiresLegalReacceptance) {
      throw const SettingsActionException(_legalBlockReason);
    }
    if (_isDeactivating || _isDeleting || _isSigningOut) {
      return;
    }
    _isDeactivating = true;
    _notify();
    try {
      await coreClient.deactivateAccount();
      await _completeExit();
      _feedback = 'Account deactivated. Sign in again to reactivate.';
    } on CoreApiException catch (error) {
      throw SettingsActionException(
        _mapCoreError(
          error,
          fallback: "We couldn't deactivate your account. Try again.",
        ),
      );
    } on CoreTransportException {
      throw const SettingsActionException(_connectionMessage);
    } on CoreProtocolException {
      throw const SettingsActionException(_unexpectedResponseMessage);
    } on SettingsActionException {
      rethrow;
    } catch (_) {
      throw const SettingsActionException(
        "We couldn't deactivate your account. Try again.",
      );
    } finally {
      _isDeactivating = false;
      _notify();
    }
  }

  /// Deletes the account through `C-011`, stops personal agent actions, and
  /// signs the owner out. Failures throw [SettingsActionException] for the
  /// destructive confirmation modal.
  Future<void> deleteAccount() async {
    if (_isOffline) {
      throw const SettingsActionException(_offlineReason);
    }
    if (requiresLegalReacceptance) {
      throw const SettingsActionException(_legalBlockReason);
    }
    if (_isDeactivating || _isDeleting || _isSigningOut) {
      return;
    }
    _isDeleting = true;
    _notify();
    try {
      await coreClient.deleteAccount();
      await _completeExit();
      _feedback = 'Account deleted. You have been signed out.';
    } on CoreApiException catch (error) {
      throw SettingsActionException(
        _mapCoreError(
          error,
          fallback: "We couldn't delete your account. Try again.",
        ),
      );
    } on CoreTransportException {
      throw const SettingsActionException(_connectionMessage);
    } on CoreProtocolException {
      throw const SettingsActionException(_unexpectedResponseMessage);
    } on SettingsActionException {
      rethrow;
    } catch (_) {
      throw const SettingsActionException(
        "We couldn't delete your account. Try again.",
      );
    } finally {
      _isDeleting = false;
      _notify();
    }
  }

  Future<void> _completeExit() async {
    try {
      await offlineCache?.clear();
    } catch (_) {
      // Cache cleanup is best effort; the server session is already revoked.
    }
    try {
      await authGateway.signOut();
    } catch (_) {
      // The Core session is revoked even if the provider sign-out is slow.
    }
    ref.read(activeDeviceRegistrationProvider.notifier).clear();
    _exitRoute = AppRoutes.signIn;
  }

  // ---------------------------------------------------------------------------
  // Connectivity, cache, and failure mapping
  // ---------------------------------------------------------------------------

  void _onConnectivityChanged(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    _notify();
    if (!offline) {
      unawaited(_refreshAfterReconnect());
    }
  }

  Future<void> _applyAccount(
    AccountView updated, {
    bool syncProfile = false,
    bool syncMfa = false,
  }) async {
    _account = updated;
    if (syncProfile) {
      _displayNameDraft = updated.displayName;
      _localeDraft = updated.locale;
    }
    if (syncMfa) {
      _mfaDraft = updated.mfaEnabled ?? _mfaDraft;
    }
    await _cacheAccount(updated);
  }

  Future<void> _cacheAccount(AccountView account) async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _accountCacheKey,
        payload: account.toJson(),
      );
    } catch (_) {
      // Display cache is optional; never block a server-confirmed mutation.
    }
  }

  Future<void> _cacheLegalStatuses(List<LegalAcceptanceStatus> statuses) async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _legalCacheKey,
        payload: <String, Object?>{
          'items': statuses
              .map((LegalAcceptanceStatus value) => value.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // Display cache is optional.
    }
  }

  Future<void> _cacheSessions(List<AccountSession> sessions) async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _sessionsCacheKey,
        payload: <String, Object?>{
          'items': sessions
              .map((AccountSession value) => value.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // Display cache is optional.
    }
  }

  Future<void> _cachePrivacyRequests(List<PrivacyRequest> requests) async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _privacyCacheKey,
        payload: <String, Object?>{
          'items': requests
              .map((PrivacyRequest value) => value.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // Display cache is optional.
    }
  }

  Future<void> _loadCachedReadViews() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      final OfflineCacheEntry? accountEntry = await cache.readReadView(
        _accountCacheKey,
      );
      if (accountEntry != null) {
        try {
          final AccountView cached = AccountView.fromJson(
            accountEntry.payload,
            contractId: 'C-011',
          );
          _account = cached;
          _displayNameDraft = cached.displayName;
          _localeDraft = cached.locale;
          _mfaDraft = cached.mfaEnabled ?? false;
        } catch (_) {
          // Ignore an unreadable cached account view.
        }
      }
    } catch (_) {
      // Ignore cache read failures.
    }
    try {
      final OfflineCacheEntry? legalEntry = await cache.readReadView(
        _legalCacheKey,
      );
      final Object? raw = legalEntry?.payload['items'];
      if (raw is List) {
        try {
          _legalStatuses = List<LegalAcceptanceStatus>.unmodifiable(
            <LegalAcceptanceStatus>[
              for (final Object? item in raw)
                LegalAcceptanceStatus.fromJson(item, contractId: 'C-008'),
            ],
          );
        } catch (_) {
          // Ignore an unreadable cached legal view.
        }
      }
    } catch (_) {
      // Ignore cache read failures.
    }
    try {
      final OfflineCacheEntry? sessionsEntry = await cache.readReadView(
        _sessionsCacheKey,
      );
      final Object? raw = sessionsEntry?.payload['items'];
      if (raw is List) {
        try {
          _sessions = List<AccountSession>.unmodifiable(<AccountSession>[
            for (final Object? item in raw)
              AccountSession.fromJson(item, contractId: 'C-014'),
          ]);
        } catch (_) {
          // Ignore an unreadable cached sessions view.
        }
      }
    } catch (_) {
      // Ignore cache read failures.
    }
    try {
      final OfflineCacheEntry? privacyEntry = await cache.readReadView(
        _privacyCacheKey,
      );
      final Object? raw = privacyEntry?.payload['items'];
      if (raw is List) {
        try {
          _privacyRequests = List<PrivacyRequest>.unmodifiable(<PrivacyRequest>[
            for (final Object? item in raw)
              PrivacyRequest.fromJson(item, contractId: 'C-016'),
          ]);
        } catch (_) {
          // Ignore an unreadable cached privacy view.
        }
      }
    } catch (_) {
      // Ignore cache read failures.
    }
  }

  String _mapCoreError(CoreApiException error, {required String fallback}) {
    if (error.isUnauthorized) {
      return error.message.isEmpty
          ? 'Your session ended. Sign in again.'
          : error.message;
    }
    if (error.isForbidden) {
      return error.message.isEmpty
          ? "You don't have permission to make this change."
          : error.message;
    }
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      if (wait != null) {
        return 'Too many attempts. Try again in $wait seconds.';
      }
      return error.message.isEmpty
          ? 'Too many attempts. Wait a moment and try again.'
          : error.message;
    }
    if (error.isServerError || error.statusCode == 408) {
      return 'The service is having trouble right now. Try again in a moment.';
    }
    if (error.isConflict || error.isUnprocessable) {
      return error.message.isEmpty ? fallback : error.message;
    }
    return error.message.isEmpty ? fallback : error.message;
  }

  static String _legalDocumentLabel(LegalDocumentType type) {
    switch (type) {
      case LegalDocumentType.terms:
        return 'Terms';
      case LegalDocumentType.privacy:
        return 'Privacy Policy';
      case LegalDocumentType.aiDisclosure:
        return 'AI disclosure';
    }
  }

  static String _privacyRequestLabel(PrivacyRequestType type) {
    switch (type) {
      case PrivacyRequestType.access:
        return 'Access';
      case PrivacyRequestType.export:
        return 'Export';
      case PrivacyRequestType.correction:
        return 'Correction';
      case PrivacyRequestType.erasure:
        return 'Erasure';
    }
  }

  /// Formats a timestamp using platform locale APIs from the screen.
  DateTime now() => _now();

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }
}
