/// State controller for Screen 13 `/settings` Phase 1 slice
/// (`docs/Envoy/screens/13-settings.md`; `FEAT-014`, `FEAT-013`;
/// `C-006`, `C-007`, `C-008`, `C-011`–`C-018`, `C-053`;
/// `docs/Envoy/user-flow/06-manage-account-and-safety.md` Flow 6).
///
/// Owns account details, email change verification, MFA and sign-in
/// credential updates, active session revocation, legal document
/// acceptance, privacy requests and export delivery, device notification
/// settings, and account lifecycle. Every server-owned change waits for the
/// Core Service response and never confirms optimistically; offline state
/// keeps cached settings readable and blocks every mutation.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../app/app_routes.dart';
import '../../core/auth/auth.dart';
import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/offline/offline.dart';
import '../../core/platform/platform.dart';
import '../../core/push/push.dart';

/// Structured failure categories rendered with feature-local copy.
enum SettingsIssueKind {
  offline,
  awaitingRefresh,
  reconciliationFailed,
  network,
  serviceUnavailable,
  unexpectedResponse,
  unauthorized,
  permissionDenied,
  notFound,
  conflict,
  throttled,
  busy,
  legalGate,
  displayNameRequired,
  displayNameTooLong,
  localeRequired,
  localeTooLong,
  emailRequired,
  emailInvalid,
  codeRequired,
  credentialRequired,
  settingsUnavailable,
  downloadUnavailable,
  exportDeliveryFailed,
  generic,
}

/// One failure surfaced inline on the Settings screen or a confirmation.
@immutable
class SettingsIssue {
  const SettingsIssue(this.kind, {this.retryAfterSeconds});

  final SettingsIssueKind kind;
  final int? retryAfterSeconds;
}

/// Result of one server-owned Settings action.
@immutable
class SettingsActionResult {
  const SettingsActionResult.success()
    : isSuccess = true,
      issue = null;

  const SettingsActionResult.failure(this.issue) : isSuccess = false;

  final bool isSuccess;
  final SettingsIssue? issue;
}

/// Declared Settings navigation destinations and their route targets
/// (`docs/Envoy/screens.md` § Navigation Map, Screen 13).
enum SettingsDestination {
  agentControls,
  memory,
  onboarding,
  ownerProfile,
  paymentMethods,
  safetyHelp,
  notifications,
  ownerSessions,
  friendConnections,
  approvals,
  actionLog,
}

/// Drives every Phase 1 Screen 13 state without navigation.
class SettingsController extends ChangeNotifier {
  SettingsController({
    required this.coreClient,
    this.authGateway,
    NotificationSettingsGateway? notificationSettingsGateway,
    ExportFileGateway? exportFileGateway,
    this.pushGateway,
    ConnectivityMonitor? connectivityMonitor,
    this.offlineCache,
    this.deviceRegistrationId,
    this.deviceRegistrationIdLoader,
    DateTime Function()? clock,
  }) : notificationSettingsGateway =
           notificationSettingsGateway ??
           AppSettingsNotificationSettingsGateway(),
       exportFileGateway =
           exportFileGateway ?? SharePlusExportFileGateway(),
       _clock = clock ?? DateTime.now,
       _connection = connectivityMonitor?.current ?? ConnectionStatus.online,
       _reconciliationState =
           (connectivityMonitor?.current ?? ConnectionStatus.online) ==
               ConnectionStatus.offline
           ? OfflineReconciliationState.offline
           : OfflineReconciliationState.reconciling {
    _connectivitySubscription = connectivityMonitor?.changes.listen(
      _onConnectivityChange,
    );
  }

  static const String _cacheKey = 'settings.account.v1';

  final CoreServiceClient coreClient;
  final AuthGateway? authGateway;
  final NotificationSettingsGateway notificationSettingsGateway;
  final ExportFileGateway exportFileGateway;
  final PushGateway? pushGateway;
  final OfflineCache? offlineCache;
  final String? deviceRegistrationId;
  final Future<String?> Function()? deviceRegistrationIdLoader;
  final DateTime Function() _clock;
  final OfflinePolicy _offlinePolicy = const OfflinePolicy();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  ConnectionStatus _connection;
  OfflineReconciliationState _reconciliationState;
  Future<void>? _initializeFuture;
  Future<void>? _loadInFlight;

  AccountView? _account;
  List<AccountSession> _sessions = <AccountSession>[];
  List<LegalAcceptanceStatus> _legalStatuses = <LegalAcceptanceStatus>[];
  List<PrivacyRequest> _privacyRequests = <PrivacyRequest>[];

  bool _hasLoaded = false;
  bool _isLoading = false;
  bool _accountLoaded = false;
  bool _legalLoaded = false;
  bool _sessionsLoading = false;
  bool _legalLoading = false;
  bool _privacyLoading = false;

  SettingsIssue? _loadIssue;
  SettingsIssue? _sessionsLoadIssue;
  SettingsIssue? _legalLoadIssue;
  SettingsIssue? _privacyLoadIssue;

  bool _profileDraftsDirty = false;
  String _displayNameDraft = '';
  String _localeDraft = '';
  String _newEmailDraft = '';
  String _verificationCodeDraft = '';
  String _newCredentialDraft = '';

  bool _isSavingProfile = false;
  SettingsIssue? _profileIssue;

  bool _isStartingEmailChange = false;
  bool _isResendingEmail = false;
  bool _isCancellingEmail = false;
  bool _isVerifyingEmail = false;
  SettingsIssue? _emailIssue;
  SettingsIssue? _resendIssue;
  SettingsIssue? _cancelIssue;
  SettingsIssue? _codeIssue;

  bool _isSavingMfa = false;
  bool? _lastMfaTarget;
  SettingsIssue? _mfaIssue;

  bool _isChangingCredential = false;
  SettingsIssue? _credentialIssue;

  String? _busySessionId;
  String? _revokeErrorSessionId;
  SettingsIssue? _revokeIssue;

  LegalDocumentType? _acceptingLegalType;
  LegalDocumentType? _acceptErrorType;
  SettingsIssue? _acceptIssue;

  PrivacyRequestType? _submittingPrivacyType;
  PrivacyRequestType? _privacySubmitRetryType;
  SettingsIssue? _privacySubmitIssue;
  PrivacyRequest? _lastSubmittedPrivacyRequest;
  bool _lastSubmissionReturnedExisting = false;

  String? _downloadingExportId;
  String? _downloadErrorRequestId;
  SettingsIssue? _downloadIssue;

  bool _isOpeningNotificationSettings = false;
  SettingsIssue? _deviceNotificationSettingsIssue;

  bool _isSigningOut = false;
  SettingsIssue? _signOutIssue;

  bool _isDeactivating = false;
  SettingsIssue? _deactivateIssue;

  bool _isDeleting = false;
  SettingsIssue? _deleteIssue;

  // ---------------------------------------------------------------------------
  // Read-only state for the screen
  // ---------------------------------------------------------------------------

  bool get isOffline => _connection == ConnectionStatus.offline;
  bool get hasLoaded => _hasLoaded;
  bool get isLoading => _isLoading;
  bool get isInitialLoading => !_hasLoaded && _isLoading;
  bool get isRefreshing => _hasLoaded && _isLoading;
  bool get requiresReauth =>
      _loadIssue?.kind == SettingsIssueKind.unauthorized;

  SettingsIssue? get loadIssue => _loadIssue;
  SettingsIssue? get sessionsLoadIssue => _sessionsLoadIssue;
  SettingsIssue? get legalLoadIssue => _legalLoadIssue;
  SettingsIssue? get privacyLoadIssue => _privacyLoadIssue;
  bool get isSessionsLoading => _sessionsLoading;
  bool get isLegalLoading => _legalLoading;
  bool get isPrivacyLoading => _privacyLoading;

  AccountView? get account => _account;
  String get displayNameDraft => _displayNameDraft;
  String get localeDraft => _localeDraft;
  String get newEmailDraft => _newEmailDraft;
  String get verificationCodeDraft => _verificationCodeDraft;
  String get newCredentialDraft => _newCredentialDraft;
  String? get pendingEmail => _account?.pendingEmail;

  /// Active and returned signed-in sessions from C-014.
  List<AccountSession> get sessions =>
      List<AccountSession>.unmodifiable(_sessions);

  /// Legal acceptance statuses for Terms, Privacy, and AI disclosure.
  List<LegalAcceptanceStatus> get legalStatuses =>
      List<LegalAcceptanceStatus>.unmodifiable(_legalStatuses);

  /// Legal document types whose current published version requires acceptance.
  List<LegalAcceptanceStatus> get pendingLegalDocuments =>
      List<LegalAcceptanceStatus>.unmodifiable(
        _legalStatuses.where(
          (LegalAcceptanceStatus status) => status.requiresAcceptance,
        ),
      );

  bool get legalReacceptanceRequired => pendingLegalDocuments.isNotEmpty;

  List<PrivacyRequest> get privacyRequests =>
      List<PrivacyRequest>.unmodifiable(_privacyRequests);

  /// The most recently submitted or returned open privacy request.
  PrivacyRequest? get lastSubmittedPrivacyRequest => _lastSubmittedPrivacyRequest;

  /// True when C-016 returned an existing open request instead of creating
  /// a duplicate.
  bool get lastSubmissionReturnedExisting =>
      _lastSubmissionReturnedExisting;

  bool get isSavingProfile => _isSavingProfile;
  SettingsIssue? get profileIssue => _profileIssue;

  bool get isStartingEmailChange => _isStartingEmailChange;
  bool get isResendingEmail => _isResendingEmail;
  bool get isCancellingEmail => _isCancellingEmail;
  bool get isVerifyingEmail => _isVerifyingEmail;
  SettingsIssue? get emailIssue => _emailIssue;
  SettingsIssue? get resendIssue => _resendIssue;
  SettingsIssue? get cancelIssue => _cancelIssue;
  SettingsIssue? get codeIssue => _codeIssue;

  bool get isSavingMfa => _isSavingMfa;
  SettingsIssue? get mfaIssue => _mfaIssue;
  bool get isMfaEnabled => _account?.mfaEnabled ?? false;

  bool get isChangingCredential => _isChangingCredential;
  SettingsIssue? get credentialIssue => _credentialIssue;

  String? get busySessionId => _busySessionId;
  String? get revokeErrorSessionId => _revokeErrorSessionId;
  SettingsIssue? get revokeIssue => _revokeIssue;
  bool isSessionBusy(String sessionId) => _busySessionId == sessionId;

  LegalDocumentType? get acceptingLegalType => _acceptingLegalType;
  SettingsIssue? get acceptIssue => _acceptIssue;
  bool isAcceptingLegal(LegalDocumentType type) =>
      _acceptingLegalType == type;

  PrivacyRequestType? get submittingPrivacyType => _submittingPrivacyType;
  PrivacyRequestType? get privacySubmitRetryType => _privacySubmitRetryType;
  SettingsIssue? get privacySubmitIssue => _privacySubmitIssue;
  String? get downloadingExportId => _downloadingExportId;
  String? get downloadErrorRequestId => _downloadErrorRequestId;
  SettingsIssue? get downloadIssue => _downloadIssue;
  bool isDownloadingExport(String requestId) =>
      _downloadingExportId == requestId;

  bool get isOpeningNotificationSettings => _isOpeningNotificationSettings;
  SettingsIssue? get deviceNotificationSettingsIssue =>
      _deviceNotificationSettingsIssue;

  bool get isSigningOut => _isSigningOut;
  SettingsIssue? get signOutIssue => _signOutIssue;

  bool get isDeactivating => _isDeactivating;
  SettingsIssue? get deactivateIssue => _deactivateIssue;

  bool get isDeleting => _isDeleting;
  SettingsIssue? get deleteIssue => _deleteIssue;

  /// True while any server-owned write or platform action is in flight;
  /// every mutating action disables and duplicate submits are prevented.
  bool get isSubmitting =>
      _isSavingProfile ||
      _isStartingEmailChange ||
      _isResendingEmail ||
      _isCancellingEmail ||
      _isVerifyingEmail ||
      _isSavingMfa ||
      _isChangingCredential ||
      _busySessionId != null ||
      _acceptingLegalType != null ||
      _submittingPrivacyType != null ||
      _downloadingExportId != null ||
      _isOpeningNotificationSettings ||
      _isSigningOut ||
      _isDeactivating ||
      _isDeleting;

  /// Current offline policy decision for one action kind.
  OfflineWriteDecision writeDecision(OfflineActionKind kind) {
    return _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
  }

  bool get canSaveProfile => _canMutate();
  bool get canChangeEmail => _canMutate();
  bool get canChangeMfa => _canMutate();
  bool get canChangeCredential => _canMutate();
  bool get canRevokeSessions => _canMutate();
  bool get canSubmitPrivacyRequest => _canMutate();
  bool get canManageLifecycle => _canMutate();

  /// Sign-out only needs connectivity; it stays available even when a
  /// settings read failed or a legal re-acceptance is pending.
  bool get canSignOut => !_disposed && !isSubmitting && !isOffline;

  /// Legal acceptance stays reachable while the legal gate is pending but
  /// still requires connectivity and reconciled server state.
  bool get canAcceptLegal =>
      !_disposed &&
      !isSubmitting &&
      _preconditionIssue(
            kind: OfflineActionKind.legalAcceptance,
            respectLegalGate: false,
          ) ==
          null;

  /// Downloading a completed export requires connectivity and reconciled
  /// server state, but is not blocked by a pending legal re-acceptance.
  bool get canDownloadExport =>
      !_disposed &&
      !isSubmitting &&
      _preconditionIssue(
            kind: OfflineActionKind.ordinaryServerMutation,
            respectLegalGate: false,
          ) ==
          null;

  /// Opening the platform's notification settings is local and remains
  /// available while offline.
  bool get canOpenDeviceNotificationSettings =>
      !_disposed && !_isOpeningNotificationSettings && !isSubmitting;

  bool get canRetryLoad =>
      !_disposed && !_isLoading && !isOffline;

  bool get canRetrySessions =>
      !_disposed && !_sessionsLoading && !isOffline;

  bool get canRetryLegal => !_disposed && !_legalLoading && !isOffline;

  bool get canRetryPrivacy => !_disposed && !_privacyLoading && !isOffline;

  /// Route target for one declared Settings destination.
  String destinationRoute(SettingsDestination destination) {
    return switch (destination) {
      SettingsDestination.agentControls => AppRoutes.agentControls,
      SettingsDestination.memory => AppRoutes.memory,
      SettingsDestination.onboarding => AppRoutes.onboarding,
      SettingsDestination.ownerProfile => AppRoutes.ownerProfile,
      SettingsDestination.paymentMethods => AppRoutes.paymentMethods,
      SettingsDestination.safetyHelp => AppRoutes.safetyHelp,
      SettingsDestination.notifications => AppRoutes.notifications,
      SettingsDestination.ownerSessions => AppRoutes.ownerSessions,
      SettingsDestination.friendConnections => AppRoutes.friendConnections,
      SettingsDestination.approvals => AppRoutes.approvals,
      SettingsDestination.actionLog => AppRoutes.actionLog,
    };
  }

  /// Legal acceptance status for one document type, when loaded.
  LegalAcceptanceStatus? legalStatusFor(LegalDocumentType type) {
    for (final LegalAcceptanceStatus status in _legalStatuses) {
      if (status.currentDocument.documentType == type) {
        return status;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Draft setters
  // ---------------------------------------------------------------------------

  void setDisplayNameDraft(String value) {
    if (_displayNameDraft == value) {
      return;
    }
    _displayNameDraft = value;
    _profileDraftsDirty = true;
    _notify();
  }

  void setLocaleDraft(String value) {
    if (_localeDraft == value) {
      return;
    }
    _localeDraft = value;
    _profileDraftsDirty = true;
    _notify();
  }

  void setNewEmailDraft(String value) {
    if (_newEmailDraft == value) {
      return;
    }
    _newEmailDraft = value;
    if (_emailIssue?.kind == SettingsIssueKind.emailRequired ||
        _emailIssue?.kind == SettingsIssueKind.emailInvalid) {
      _emailIssue = null;
    }
    _notify();
  }

  void setVerificationCodeDraft(String value) {
    if (_verificationCodeDraft == value) {
      return;
    }
    _verificationCodeDraft = value;
    if (_codeIssue?.kind == SettingsIssueKind.codeRequired) {
      _codeIssue = null;
    }
    _notify();
  }

  void setNewCredentialDraft(String value) {
    if (_newCredentialDraft == value) {
      return;
    }
    _newCredentialDraft = value;
    if (_credentialIssue?.kind == SettingsIssueKind.credentialRequired) {
      _credentialIssue = null;
    }
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Loading, offline cache, reconnect reconciliation
  // ---------------------------------------------------------------------------

  /// Loads account, sessions, legal statuses, and privacy requests once.
  Future<void> initialize() => _initializeFuture ??= _loadAll();

  /// Reloads every Settings read, or reads the cache while offline.
  Future<void> refresh() {
    final Future<void>? existing = _loadInFlight;
    if (existing != null) {
      return existing;
    }
    return _loadAll();
  }

  Future<void> _loadAll() {
    late final Future<void> future;
    future = _performLoadAll().whenComplete(() {
      if (identical(_loadInFlight, future)) {
        _loadInFlight = null;
      }
    });
    _loadInFlight = future;
    return future;
  }

  Future<void> _performLoadAll() async {
    if (_disposed) {
      return;
    }
    _isLoading = true;
    _loadIssue = null;
    _sessionsLoadIssue = null;
    _legalLoadIssue = null;
    _privacyLoadIssue = null;
    _notify();
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      await _loadCache();
      _hasLoaded = true;
      _isLoading = false;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _sessionsLoading = true;
    _legalLoading = true;
    _privacyLoading = true;
    _notify();
    await Future.wait<void>(<Future<void>>[
      _fetchAccount(),
      _fetchSessions(),
      _fetchLegalStatuses(),
      _fetchPrivacyRequests(),
    ]);
    if (_disposed) {
      return;
    }
    _hasLoaded = true;
    _isLoading = false;
    _sessionsLoading = false;
    _legalLoading = false;
    _privacyLoading = false;
    _recomputeReconciliation();
    if (_account != null) {
      await _saveCache();
    }
    _notify();
  }

  Future<void> _fetchAccount() async {
    try {
      final AccountView account = await coreClient.getAccount();
      if (_disposed) {
        return;
      }
      _account = account;
      _accountLoaded = true;
      _loadIssue = null;
      _syncProfileDraftsFromAccount();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _accountLoaded = false;
      _loadIssue = _issueForCore(error);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _accountLoaded = false;
      _loadIssue = const SettingsIssue(SettingsIssueKind.network);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _accountLoaded = false;
      _loadIssue = const SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _accountLoaded = false;
      _loadIssue = const SettingsIssue(SettingsIssueKind.generic);
    }
  }

  Future<void> _fetchSessions() async {
    try {
      final List<AccountSession> sessions = await coreClient
          .listAccountSessions();
      if (_disposed) {
        return;
      }
      _sessions = List<AccountSession>.of(sessions);
      _sessionsLoadIssue = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _sessionsLoadIssue = _issueForCore(error);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _sessionsLoadIssue = const SettingsIssue(SettingsIssueKind.network);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _sessionsLoadIssue = const SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _sessionsLoadIssue = const SettingsIssue(SettingsIssueKind.generic);
    } finally {
      _sessionsLoading = false;
    }
  }

  Future<void> _fetchLegalStatuses() async {
    try {
      final List<LegalAcceptanceStatus> statuses = await coreClient
          .listLegalAcceptances();
      if (_disposed) {
        return;
      }
      _legalStatuses = _sortLegalStatuses(statuses);
      _legalLoaded = true;
      _legalLoadIssue = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _legalLoaded = false;
      _legalLoadIssue = _issueForCore(error);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _legalLoaded = false;
      _legalLoadIssue = const SettingsIssue(SettingsIssueKind.network);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _legalLoaded = false;
      _legalLoadIssue = const SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _legalLoaded = false;
      _legalLoadIssue = const SettingsIssue(SettingsIssueKind.generic);
    } finally {
      _legalLoading = false;
    }
  }

  Future<void> _fetchPrivacyRequests() async {
    try {
      final List<PrivacyRequest> requests = await coreClient
          .listPrivacyRequests();
      if (_disposed) {
        return;
      }
      _privacyRequests = List<PrivacyRequest>.of(requests);
      _privacyLoadIssue = null;
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _privacyLoadIssue = _issueForCore(error);
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _privacyLoadIssue = const SettingsIssue(SettingsIssueKind.network);
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _privacyLoadIssue = const SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      _privacyLoadIssue = const SettingsIssue(SettingsIssueKind.generic);
    } finally {
      _privacyLoading = false;
    }
  }

  /// Retries only the active-sessions read, keeping other sections intact.
  Future<void> retrySessionsLoad() async {
    if (!canRetrySessions) {
      return;
    }
    _sessionsLoading = true;
    _sessionsLoadIssue = null;
    _notify();
    await _fetchSessions();
    if (_disposed) {
      return;
    }
    _recomputeReconciliation();
    _notify();
  }

  /// Retries only the legal-documents read, keeping other sections intact.
  Future<void> retryLegalLoad() async {
    if (!canRetryLegal) {
      return;
    }
    _legalLoading = true;
    _legalLoadIssue = null;
    _notify();
    await _fetchLegalStatuses();
    if (_disposed) {
      return;
    }
    _recomputeReconciliation();
    if (_account != null) {
      await _saveCache();
    }
    _notify();
  }

  /// Retries only the privacy-requests read, keeping other sections intact.
  Future<void> retryPrivacyLoad() async {
    if (!canRetryPrivacy) {
      return;
    }
    _privacyLoading = true;
    _privacyLoadIssue = null;
    _notify();
    await _fetchPrivacyRequests();
    if (_disposed) {
      return;
    }
    if (_account != null) {
      await _saveCache();
    }
    _notify();
  }

  void _recomputeReconciliation() {
    if (_connection == ConnectionStatus.offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      return;
    }
    if (!_hasLoaded) {
      return;
    }
    _reconciliationState = _accountLoaded && _legalLoaded
        ? OfflineReconciliationState.ready
        : OfflineReconciliationState.failed;
  }

  void _onConnectivityChange(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_connection == status) {
      return;
    }
    _connection = status;
    if (offline) {
      _reconciliationState = OfflineReconciliationState.offline;
      _notify();
      return;
    }
    _reconciliationState = OfflineReconciliationState.reconciling;
    _notify();
    unawaited(refresh());
  }

  Future<void> _loadCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    OfflineCacheEntry? entry;
    try {
      entry = await cache.readReadView(_cacheKey);
    } catch (_) {
      entry = null;
    }
    if (_disposed || entry == null) {
      return;
    }
    try {
      final Object? rawAccount = entry.payload['account'];
      if (rawAccount is Map) {
        _account = AccountView.fromJson(rawAccount, contractId: 'C-011');
        _syncProfileDraftsFromAccount();
      }
      final Object? rawSessions = entry.payload['sessions'];
      if (rawSessions is List) {
        _sessions = <AccountSession>[
          for (final Object? item in rawSessions)
            AccountSession.fromJson(item, contractId: 'C-014'),
        ];
      }
      final Object? rawLegal = entry.payload['legalStatuses'];
      if (rawLegal is List) {
        _legalStatuses = _sortLegalStatuses(<LegalAcceptanceStatus>[
          for (final Object? item in rawLegal)
            LegalAcceptanceStatus.fromJson(item, contractId: 'C-008'),
        ]);
      }
      final Object? rawPrivacy = entry.payload['privacyRequests'];
      if (rawPrivacy is List) {
        _privacyRequests = <PrivacyRequest>[
          for (final Object? item in rawPrivacy)
            PrivacyRequest.fromJson(item, contractId: 'C-016'),
        ];
      }
    } catch (_) {
      // A malformed display cache is discarded; live reads remain authoritative.
      await _removeCache();
    }
  }

  Future<void> _saveCache() async {
    final OfflineCache? cache = offlineCache;
    final AccountView? account = _account;
    if (cache == null || account == null) {
      return;
    }
    try {
      await cache.saveReadView(
        key: _cacheKey,
        payload: <String, Object?>{
          'account': account.toJson(),
          'sessions': _sessions
              .map((AccountSession value) => value.toJson())
              .toList(growable: false),
          'legalStatuses': _legalStatuses
              .map((LegalAcceptanceStatus value) => value.toJson())
              .toList(growable: false),
          'privacyRequests': _privacyRequests
              .map((PrivacyRequest value) => value.toJson())
              .toList(growable: false),
        },
      );
    } catch (_) {
      // Display cache persistence never blocks a confirmed server operation.
    }
  }

  Future<void> _removeCache() async {
    final OfflineCache? cache = offlineCache;
    if (cache == null) {
      return;
    }
    try {
      await cache.remove(_cacheKey);
    } catch (_) {
      // Cache cleanup is best effort; state is already cleared in memory.
    }
  }

  // ---------------------------------------------------------------------------
  // Account details
  // ---------------------------------------------------------------------------

  /// Saves display name and locale through C-011.
  Future<SettingsActionResult> saveProfile() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.profile);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _profileIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final String displayName = _displayNameDraft.trim();
    final String locale = _localeDraft.trim();
    final SettingsIssue? validation = _validateProfile(displayName, locale);
    if (validation != null) {
      _profileIssue = validation;
      _notify();
      return SettingsActionResult.failure(validation);
    }
    _isSavingProfile = true;
    _profileIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(displayName: displayName, locale: locale),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _profileDraftsDirty = false;
      _applyAccount(updated);
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _profileIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _profileIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _profileIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _profileIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isSavingProfile = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryProfileSave() => saveProfile();

  // ---------------------------------------------------------------------------
  // Email change (C-013)
  // ---------------------------------------------------------------------------

  /// Starts an email change and sends the verification code through C-013.
  Future<SettingsActionResult> startEmailChange() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.email);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _emailIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final String email = _newEmailDraft.trim();
    if (email.isEmpty) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.emailRequired);
      _emailIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    if (!contractEmailPattern.hasMatch(email)) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.emailInvalid);
      _emailIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _isStartingEmailChange = true;
    _emailIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.startOrResendEmailChange(
        EmailChangeRequest(email: email),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      _newEmailDraft = '';
      _verificationCodeDraft = '';
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _emailIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _emailIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _emailIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _emailIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isStartingEmailChange = false;
      _notify();
    }
  }

  /// Retries the failed pending-email save or code delivery.
  Future<SettingsActionResult> retryEmailChange() => startEmailChange();

  /// Resends the verification code for the pending email through C-013.
  Future<SettingsActionResult> resendPendingEmail() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.resend);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _resendIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final String? pending = _account?.pendingEmail;
    if (pending == null || pending.isEmpty) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.notFound);
      _resendIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _isResendingEmail = true;
    _resendIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.startOrResendEmailChange(
        EmailChangeRequest(email: pending),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      // A resend invalidates the previous verification code.
      _verificationCodeDraft = '';
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _resendIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _resendIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _resendIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _resendIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isResendingEmail = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryResendEmail() => resendPendingEmail();

  /// Cancels the pending email change through C-013.
  Future<SettingsActionResult> cancelPendingEmail() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.cancel);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _cancelIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    if (_account?.pendingEmail == null) {
      return const SettingsActionResult.success();
    }
    _isCancellingEmail = true;
    _cancelIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.cancelEmailChange();
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      _verificationCodeDraft = '';
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _cancelIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _cancelIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _cancelIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _cancelIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isCancellingEmail = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryCancelEmail() => cancelPendingEmail();

  /// Verifies the pending email change code through C-013.
  Future<SettingsActionResult> verifyPendingEmail() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.code);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _codeIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final String code = _verificationCodeDraft.trim();
    if (code.isEmpty) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.codeRequired);
      _codeIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _isVerifyingEmail = true;
    _codeIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.verifyEmailChange(
        VerifyEmailChangeRequest(verificationCode: code),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      _verificationCodeDraft = '';
      _newEmailDraft = '';
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _codeIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _codeIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _codeIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _codeIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isVerifyingEmail = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryVerifyEmail() => verifyPendingEmail();

  // ---------------------------------------------------------------------------
  // Sign-in security
  // ---------------------------------------------------------------------------

  /// Turns Core Service MFA on or off through C-011.
  Future<SettingsActionResult> setMfaEnabled(bool enabled) async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.mfa);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _mfaIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    _isSavingMfa = true;
    _lastMfaTarget = enabled;
    _mfaIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(mfaEnabled: enabled),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _mfaIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _mfaIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _mfaIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _mfaIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isSavingMfa = false;
      _notify();
    }
  }

  /// Retries the failed MFA target, keeping the previous setting on failure.
  Future<SettingsActionResult> retryMfa() {
    return setMfaEnabled(_lastMfaTarget ?? !isMfaEnabled);
  }

  /// Changes the sign-in credential through C-011. The Core Service delegates
  /// the write-only credential to the Authentication Service, records
  /// `credentialUpdatedAt`, and revokes other active sessions.
  Future<SettingsActionResult> changeCredential() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.credential);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _credentialIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final String credential = _newCredentialDraft;
    if (credential.isEmpty) {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.credentialRequired,
      );
      _credentialIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _isChangingCredential = true;
    _credentialIssue = null;
    _notify();
    try {
      final AccountView updated = await coreClient.updateAccount(
        AccountSettingsUpdate(newCredential: credential),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _applyAccount(updated);
      _newCredentialDraft = '';
      final String? currentSessionId =
          coreClient.sessionManager.accountSessionId;
      _sessions = <AccountSession>[
        for (final AccountSession session in _sessions)
          if (session.status != AccountSessionStatus.active ||
              session.id == currentSessionId)
            session
          else
            AccountSession(
              id: session.id,
              accountId: session.accountId,
              deviceLabel: session.deviceLabel,
              platform: session.platform,
              lastActiveAt: session.lastActiveAt,
              status: AccountSessionStatus.revoked,
              revokedAt: _clock().toUtc(),
              createdAt: session.createdAt,
              updatedAt: _clock().toUtc(),
            ),
      ];
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _credentialIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _credentialIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _credentialIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _credentialIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isChangingCredential = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryCredentialChange() => changeCredential();

  // ---------------------------------------------------------------------------
  // Active sessions
  // ---------------------------------------------------------------------------

  /// Revokes one selected active session through C-015.
  Future<SettingsActionResult> revokeSession(String accountSessionId) async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.revoke);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _revokeIssue = blocked;
      _revokeErrorSessionId = accountSessionId;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final int index = _sessions.indexWhere(
      (AccountSession session) => session.id == accountSessionId,
    );
    if (index < 0) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.notFound);
      _revokeIssue = issue;
      _revokeErrorSessionId = accountSessionId;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _busySessionId = accountSessionId;
    _revokeIssue = null;
    _revokeErrorSessionId = null;
    _notify();
    try {
      final AccountSession revoked = await coreClient.revokeAccountSession(
        accountSessionId,
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      final int currentIndex = _sessions.indexWhere(
        (AccountSession session) => session.id == accountSessionId,
      );
      if (currentIndex >= 0) {
        _sessions[currentIndex] = revoked;
      } else {
        _sessions.add(revoked);
      }
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _revokeIssue = issue;
        _revokeErrorSessionId = accountSessionId;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _revokeIssue = issue;
        _revokeErrorSessionId = accountSessionId;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _revokeIssue = issue;
        _revokeErrorSessionId = accountSessionId;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _revokeIssue = issue;
        _revokeErrorSessionId = accountSessionId;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _busySessionId = null;
      _notify();
    }
  }

  /// Retries revocation of the session whose last revocation failed.
  Future<SettingsActionResult> retryRevokeSession() {
    final String? id = _revokeErrorSessionId;
    if (id == null) {
      return Future<SettingsActionResult>.value(
        const SettingsActionResult.failure(
          SettingsIssue(SettingsIssueKind.generic),
        ),
      );
    }
    return revokeSession(id);
  }

  // ---------------------------------------------------------------------------
  // Legal documents
  // ---------------------------------------------------------------------------

  /// Accepts the current published version of one legal document through
  /// C-008. The pending notice stays on failure.
  Future<SettingsActionResult> acceptLegalDocument(
    LegalDocumentType documentType,
  ) async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.legal);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.legalAcceptance,
      respectLegalGate: false,
    );
    if (blocked != null) {
      _acceptIssue = blocked;
      _acceptErrorType = documentType;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    final LegalAcceptanceStatus? status = legalStatusFor(documentType);
    if (status == null) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.notFound);
      _acceptIssue = issue;
      _acceptErrorType = documentType;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _acceptingLegalType = documentType;
    _acceptIssue = null;
    _acceptErrorType = null;
    _notify();
    try {
      final LegalAcceptance acceptance = await coreClient.acceptLegalDocument(
        AcceptLegalDocumentRequest(
          documentType: documentType,
          documentVersion: status.currentDocument.version,
        ),
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _legalStatuses = _sortLegalStatuses(<LegalAcceptanceStatus>[
        for (final LegalAcceptanceStatus entry in _legalStatuses)
          if (entry.currentDocument.documentType == documentType)
            LegalAcceptanceStatus(
              accepted: acceptance,
              currentDocument: entry.currentDocument,
              requiresAcceptance: false,
            )
          else
            entry,
      ]);
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _acceptIssue = issue;
        _acceptErrorType = documentType;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _acceptIssue = issue;
        _acceptErrorType = documentType;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _acceptIssue = issue;
        _acceptErrorType = documentType;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _acceptIssue = issue;
        _acceptErrorType = documentType;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _acceptingLegalType = null;
      _notify();
    }
  }

  /// Retries acceptance of the legal document whose last attempt failed.
  Future<SettingsActionResult> retryAcceptLegalDocument() {
    final LegalDocumentType? type =
        _acceptErrorType ?? _firstPendingLegalType();
    if (type == null) {
      return Future<SettingsActionResult>.value(
        const SettingsActionResult.failure(
          SettingsIssue(SettingsIssueKind.notFound),
        ),
      );
    }
    return acceptLegalDocument(type);
  }

  LegalDocumentType? _firstPendingLegalType() {
    final List<LegalAcceptanceStatus> pending = pendingLegalDocuments;
    return pending.isEmpty ? null : pending.first.currentDocument.documentType;
  }

  // ---------------------------------------------------------------------------
  // Privacy requests and export delivery
  // ---------------------------------------------------------------------------

  /// Submits one access, export, correction, or erasure request through C-016.
  /// An existing open request returned by the server is shown without a
  /// duplicate row.
  Future<SettingsActionResult> submitPrivacyRequest(
    PrivacyRequestType requestType,
  ) async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.privacy);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _privacySubmitIssue = blocked;
      _privacySubmitRetryType = requestType;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    _submittingPrivacyType = requestType;
    _privacySubmitRetryType = requestType;
    _privacySubmitIssue = null;
    _notify();
    try {
      final PrivacyRequest request = await coreClient.createPrivacyRequest(
        requestType,
      );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      _lastSubmissionReturnedExisting = _privacyRequests.any(
        (PrivacyRequest existing) =>
            existing.id == request.id &&
            existing.status == PrivacyRequestStatus.open,
      );
      _upsertPrivacyRequest(request);
      _lastSubmittedPrivacyRequest = request;
      await _saveCache();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _privacySubmitIssue = issue;
        _privacySubmitRetryType = requestType;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _privacySubmitIssue = issue;
        _privacySubmitRetryType = requestType;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _privacySubmitIssue = issue;
        _privacySubmitRetryType = requestType;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _privacySubmitIssue = issue;
        _privacySubmitRetryType = requestType;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _submittingPrivacyType = null;
      _notify();
    }
  }

  /// Retries the failed privacy request submission.
  Future<SettingsActionResult> retrySubmitPrivacyRequest() {
    final PrivacyRequestType? type = _privacySubmitRetryType;
    if (type == null) {
      return Future<SettingsActionResult>.value(
        const SettingsActionResult.failure(
          SettingsIssue(SettingsIssueKind.generic),
        ),
      );
    }
    return submitPrivacyRequest(type);
  }

  /// Downloads one completed export through C-017 and delivers the single
  /// UTF-8 JSON file through [exportFileGateway] as
  /// `envoy-export-<privacyRequestId>.json`.
  Future<SettingsActionResult> downloadExport(String privacyRequestId) async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(
        SettingsIssueKind.busy,
        target: _IssueTarget.download,
        requestId: privacyRequestId,
      );
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.ordinaryServerMutation,
      respectLegalGate: false,
    );
    if (blocked != null) {
      _downloadIssue = blocked;
      _downloadErrorRequestId = privacyRequestId;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    PrivacyRequest? request;
    for (final PrivacyRequest value in _privacyRequests) {
      if (value.id == privacyRequestId) {
        request = value;
        break;
      }
    }
    if (request == null ||
        request.requestType != PrivacyRequestType.export ||
        request.status != PrivacyRequestStatus.completed) {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.downloadUnavailable,
      );
      _downloadIssue = issue;
      _downloadErrorRequestId = privacyRequestId;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _downloadingExportId = privacyRequestId;
    _downloadIssue = null;
    _downloadErrorRequestId = null;
    _notify();
    try {
      final PrivacyExportDownload download = await coreClient
          .downloadPrivacyExport(privacyRequestId);
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      if (download.fileName != exportFileName(privacyRequestId)) {
        const SettingsIssue issue = SettingsIssue(
          SettingsIssueKind.exportDeliveryFailed,
        );
        if (!_disposed) {
          _downloadIssue = issue;
          _downloadErrorRequestId = privacyRequestId;
        }
        return const SettingsActionResult.failure(issue);
      }
      final List<int> bytes = utf8.encode(
        jsonEncode(download.export.toJson()),
      );
      final ExportDeliveryResult delivery = await exportFileGateway
          .deliverExport(
            privacyRequestId: privacyRequestId,
            jsonBytes: bytes,
          );
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      if (delivery == ExportDeliveryResult.failed) {
        const SettingsIssue issue = SettingsIssue(
          SettingsIssueKind.exportDeliveryFailed,
        );
        _downloadIssue = issue;
        _downloadErrorRequestId = privacyRequestId;
        return const SettingsActionResult.failure(issue);
      }
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue =
          error.isNotFound || error.isConflict || error.isUnprocessable
          ? const SettingsIssue(SettingsIssueKind.downloadUnavailable)
          : _issueForCore(error);
      if (!_disposed) {
        _downloadIssue = issue;
        _downloadErrorRequestId = privacyRequestId;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _downloadIssue = issue;
        _downloadErrorRequestId = privacyRequestId;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _downloadIssue = issue;
        _downloadErrorRequestId = privacyRequestId;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.exportDeliveryFailed,
      );
      if (!_disposed) {
        _downloadIssue = issue;
        _downloadErrorRequestId = privacyRequestId;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _downloadingExportId = null;
      _notify();
    }
  }

  /// Retries the failed completed-export download.
  Future<SettingsActionResult> retryDownloadExport() {
    final String? id = _downloadErrorRequestId;
    if (id == null) {
      return Future<SettingsActionResult>.value(
        const SettingsActionResult.failure(
          SettingsIssue(SettingsIssueKind.downloadUnavailable),
        ),
      );
    }
    return downloadExport(id);
  }

  // ---------------------------------------------------------------------------
  // Device notification settings
  // ---------------------------------------------------------------------------

  /// Opens Envoy's system notification settings through the platform gateway.
  Future<SettingsActionResult> openDeviceNotificationSettings() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (_isOpeningNotificationSettings || isSubmitting) {
      return _failure(
        SettingsIssueKind.busy,
        target: _IssueTarget.deviceSettings,
      );
    }
    _isOpeningNotificationSettings = true;
    _deviceNotificationSettingsIssue = null;
    _notify();
    try {
      final NotificationSettingsResult result =
          await notificationSettingsGateway.openNotificationSettings();
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      if (result == NotificationSettingsResult.opened) {
        return const SettingsActionResult.success();
      }
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.settingsUnavailable,
      );
      _deviceNotificationSettingsIssue = issue;
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.settingsUnavailable,
      );
      if (!_disposed) {
        _deviceNotificationSettingsIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isOpeningNotificationSettings = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryOpenDeviceNotificationSettings() =>
      openDeviceNotificationSettings();

  // ---------------------------------------------------------------------------
  // Account lifecycle
  // ---------------------------------------------------------------------------

  /// Signs out through C-006 and revokes this device's push registration
  /// through C-053 when its identifier is available. Success clears all
  /// cached settings state and the provider session.
  Future<SettingsActionResult> signOut() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.signOut);
    }
    if (_connection == ConnectionStatus.offline) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.offline);
      _signOutIssue = issue;
      _notify();
      return const SettingsActionResult.failure(issue);
    }
    _isSigningOut = true;
    _signOutIssue = null;
    _notify();
    try {
      final String? registrationId = await _resolveDeviceRegistrationId();
      if (registrationId != null && registrationId.trim().isNotEmpty) {
        try {
          await coreClient.revokeDevice(registrationId.trim());
        } on CoreApiException catch (error) {
          if (!error.isNotFound) {
            rethrow;
          }
        }
      }
      await coreClient.signOut();
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      await _deletePushTokenBestEffort();
      await _clearForSignOut();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _signOutIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _signOutIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _signOutIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _signOutIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isSigningOut = false;
      _notify();
    }
  }

  /// Deactivates the account through C-012 and clears local state on success.
  Future<SettingsActionResult> deactivateAccount() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(
        SettingsIssueKind.busy,
        target: _IssueTarget.deactivate,
      );
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _deactivateIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    _isDeactivating = true;
    _deactivateIssue = null;
    _notify();
    try {
      await coreClient.deactivateAccount();
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      await _deletePushTokenBestEffort();
      await _clearForSignOut();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _deactivateIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _deactivateIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _deactivateIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _deactivateIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isDeactivating = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryDeactivateAccount() => deactivateAccount();

  /// Deletes the account through C-011 and clears local state on success.
  Future<SettingsActionResult> deleteAccount() async {
    if (_disposed) {
      return _failure(SettingsIssueKind.generic);
    }
    if (isSubmitting) {
      return _failure(SettingsIssueKind.busy, target: _IssueTarget.delete);
    }
    final SettingsIssue? blocked = _preconditionIssue(
      kind: OfflineActionKind.accountMutation,
    );
    if (blocked != null) {
      _deleteIssue = blocked;
      _notify();
      return SettingsActionResult.failure(blocked);
    }
    _isDeleting = true;
    _deleteIssue = null;
    _notify();
    try {
      await coreClient.deleteAccount();
      if (_disposed) {
        return _failure(SettingsIssueKind.generic);
      }
      await _deletePushTokenBestEffort();
      await _clearForSignOut();
      return const SettingsActionResult.success();
    } on CoreApiException catch (error) {
      final SettingsIssue issue = _issueForCore(error);
      if (!_disposed) {
        _deleteIssue = issue;
      }
      return SettingsActionResult.failure(issue);
    } on CoreTransportException {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.network);
      if (!_disposed) {
        _deleteIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } on CoreProtocolException {
      const SettingsIssue issue = SettingsIssue(
        SettingsIssueKind.unexpectedResponse,
      );
      if (!_disposed) {
        _deleteIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } catch (_) {
      const SettingsIssue issue = SettingsIssue(SettingsIssueKind.generic);
      if (!_disposed) {
        _deleteIssue = issue;
      }
      return const SettingsActionResult.failure(issue);
    } finally {
      _isDeleting = false;
      _notify();
    }
  }

  Future<SettingsActionResult> retryDeleteAccount() => deleteAccount();

  // ---------------------------------------------------------------------------
  // Shared helpers
  // ---------------------------------------------------------------------------

  bool _canMutate() =>
      !_disposed && !isSubmitting && _preconditionIssue(
            kind: OfflineActionKind.accountMutation,
          ) ==
          null;

  SettingsIssue? _preconditionIssue({
    required OfflineActionKind kind,
    bool respectLegalGate = true,
  }) {
    final OfflineWriteDecision decision = _offlinePolicy.check(
      kind: kind,
      connection: _connection,
      reconciliation: _reconciliationState,
    );
    if (!decision.isAllowed) {
      return _issueForDecision(decision);
    }
    if (respectLegalGate && legalReacceptanceRequired) {
      return const SettingsIssue(SettingsIssueKind.legalGate);
    }
    return null;
  }

  SettingsIssue? _validateProfile(String displayName, String locale) {
    if (displayName.isEmpty) {
      return const SettingsIssue(SettingsIssueKind.displayNameRequired);
    }
    if (displayName.length > 100) {
      return const SettingsIssue(SettingsIssueKind.displayNameTooLong);
    }
    if (locale.isEmpty) {
      return const SettingsIssue(SettingsIssueKind.localeRequired);
    }
    if (locale.length > 20) {
      return const SettingsIssue(SettingsIssueKind.localeTooLong);
    }
    return null;
  }

  void _applyAccount(AccountView updated) {
    _account = updated;
    _accountLoaded = true;
    _loadIssue = null;
    _syncProfileDraftsFromAccount();
  }

  void _syncProfileDraftsFromAccount() {
    final AccountView? account = _account;
    if (account == null) {
      return;
    }
    if (!_profileDraftsDirty) {
      _displayNameDraft = account.displayName;
      _localeDraft = account.locale;
    }
  }

  List<LegalAcceptanceStatus> _sortLegalStatuses(
    List<LegalAcceptanceStatus> statuses,
  ) {
    final List<LegalAcceptanceStatus> sorted = List<LegalAcceptanceStatus>.of(
      statuses,
    );
    sorted.sort(
      (LegalAcceptanceStatus a, LegalAcceptanceStatus b) =>
          a.currentDocument.documentType.index.compareTo(
            b.currentDocument.documentType.index,
          ),
    );
    return sorted;
  }

  void _upsertPrivacyRequest(PrivacyRequest request) {
    final int index = _privacyRequests.indexWhere(
      (PrivacyRequest existing) => existing.id == request.id,
    );
    if (index >= 0) {
      _privacyRequests[index] = request;
    } else {
      _privacyRequests.insert(0, request);
    }
  }

  Future<String?> _resolveDeviceRegistrationId() async {
    final Future<String?> Function()? loader = deviceRegistrationIdLoader;
    if (loader != null) {
      try {
        return await loader();
      } catch (_) {
        return null;
      }
    }
    return deviceRegistrationId;
  }

  Future<void> _deletePushTokenBestEffort() async {
    final PushGateway? gateway = pushGateway;
    if (gateway == null) {
      return;
    }
    try {
      await gateway.deleteToken();
    } catch (_) {
      // The server-side session and registration are already revoked.
    }
  }

  Future<void> _clearForSignOut() async {
    try {
      await authGateway?.signOut();
    } catch (_) {
      // The Core session is already revoked; provider sign-out is best effort.
    }
    await _removeCache();
    _account = null;
    _sessions = <AccountSession>[];
    _legalStatuses = <LegalAcceptanceStatus>[];
    _privacyRequests = <PrivacyRequest>[];
    _hasLoaded = false;
    _accountLoaded = false;
    _legalLoaded = false;
    _isLoading = false;
    _sessionsLoading = false;
    _legalLoading = false;
    _privacyLoading = false;
    _loadIssue = null;
    _sessionsLoadIssue = null;
    _legalLoadIssue = null;
    _privacyLoadIssue = null;
    _profileDraftsDirty = false;
    _displayNameDraft = '';
    _localeDraft = '';
    _newEmailDraft = '';
    _verificationCodeDraft = '';
    _newCredentialDraft = '';
    _profileIssue = null;
    _emailIssue = null;
    _resendIssue = null;
    _cancelIssue = null;
    _codeIssue = null;
    _mfaIssue = null;
    _lastMfaTarget = null;
    _credentialIssue = null;
    _revokeIssue = null;
    _revokeErrorSessionId = null;
    _acceptIssue = null;
    _acceptErrorType = null;
    _privacySubmitIssue = null;
    _privacySubmitRetryType = null;
    _lastSubmittedPrivacyRequest = null;
    _lastSubmissionReturnedExisting = false;
    _downloadIssue = null;
    _downloadErrorRequestId = null;
    _deviceNotificationSettingsIssue = null;
    _signOutIssue = null;
    _deactivateIssue = null;
    _deleteIssue = null;
  }

  SettingsIssue _issueForCore(CoreApiException error) {
    if (error.isUnauthorized || error.sessionEnded) {
      return const SettingsIssue(SettingsIssueKind.unauthorized);
    }
    if (error.isForbidden) {
      return const SettingsIssue(SettingsIssueKind.permissionDenied);
    }
    if (error.isNotFound) {
      return const SettingsIssue(SettingsIssueKind.notFound);
    }
    if (error.isConflict) {
      return const SettingsIssue(SettingsIssueKind.conflict);
    }
    if (error.isThrottled) {
      return SettingsIssue(
        SettingsIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnprocessable) {
      return const SettingsIssue(SettingsIssueKind.generic);
    }
    if (error.isServerError || error.isRetryable) {
      return const SettingsIssue(SettingsIssueKind.serviceUnavailable);
    }
    return const SettingsIssue(SettingsIssueKind.generic);
  }

  SettingsIssue _issueForDecision(OfflineWriteDecision decision) {
    return switch (decision.blockReason) {
      OfflineBlockReason.offline => const SettingsIssue(
        SettingsIssueKind.offline,
      ),
      OfflineBlockReason.awaitingReconciliation => const SettingsIssue(
        SettingsIssueKind.awaitingRefresh,
      ),
      OfflineBlockReason.reconciliationFailed => const SettingsIssue(
        SettingsIssueKind.reconciliationFailed,
      ),
      null => const SettingsIssue(SettingsIssueKind.generic),
    };
  }

  SettingsActionResult _failure(
    SettingsIssueKind kind, {
    _IssueTarget? target,
    String? requestId,
  }) {
    final SettingsIssue issue = SettingsIssue(kind);
    if (!_disposed) {
      switch (target) {
        case _IssueTarget.profile:
          _profileIssue = issue;
        case _IssueTarget.email:
          _emailIssue = issue;
        case _IssueTarget.resend:
          _resendIssue = issue;
        case _IssueTarget.cancel:
          _cancelIssue = issue;
        case _IssueTarget.code:
          _codeIssue = issue;
        case _IssueTarget.mfa:
          _mfaIssue = issue;
        case _IssueTarget.credential:
          _credentialIssue = issue;
        case _IssueTarget.revoke:
          _revokeIssue = issue;
        case _IssueTarget.legal:
          _acceptIssue = issue;
        case _IssueTarget.privacy:
          _privacySubmitIssue = issue;
        case _IssueTarget.download:
          _downloadIssue = issue;
          _downloadErrorRequestId = requestId;
        case _IssueTarget.deviceSettings:
          _deviceNotificationSettingsIssue = issue;
        case _IssueTarget.signOut:
          _signOutIssue = issue;
        case _IssueTarget.deactivate:
          _deactivateIssue = issue;
        case _IssueTarget.delete:
          _deleteIssue = issue;
        case null:
          break;
      }
      _notify();
    }
    return SettingsActionResult.failure(issue);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    super.dispose();
  }
}

enum _IssueTarget {
  profile,
  email,
  resend,
  cancel,
  code,
  mfa,
  credential,
  revoke,
  legal,
  privacy,
  download,
  deviceSettings,
  signOut,
  deactivate,
  delete,
}
