/// State controller for Screen 10 `/sign-up` (`docs/Envoy/screens/10-sign-up.md`).
///
/// Owns the sign-up form, Authentication Service identity verification,
/// legal document review, C-002 account creation, and C-010 personal agent
/// provisioning states (`FEAT-012`, `FEAT-001`). Authentication stays behind
/// [AuthGateway] and every Core Service exchange goes through the typed
/// contract client (`C-002`, `C-007`, `C-010`).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_routes.dart';
import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';

/// Per-route configuration for the Sign Up controller.
typedef SignUpControllerConfig = ({
  String deviceLabel,
  Platform? platform,
  String initialLocale,
  DateTime Function()? now,
});

final signUpControllerConfigProvider =
    Provider<SignUpControllerConfig>((ref) {
      return (
        deviceLabel: 'This device',
        platform: null,
        initialLocale: 'en-US',
        now: null,
      );
    });

final signUpControllerProvider =
    NotifierProvider<SignUpController, int>(SignUpController.new);

/// The step the screen currently owns.
enum SignUpStage { form, provisioningPending, completed }

/// Newly created account and its provisioned personal agent.
class SignUpCompletion {
  const SignUpCompletion({
    required this.account,
    required this.personalAgent,
    required this.nextRoute,
  });

  final AccountView account;
  final PersonalAgent personalAgent;

  /// Declared destination after account creation (`docs/Envoy/screens.md`
  /// Navigation Map: Sign Up -> Onboarding).
  final String nextRoute;
}

enum _SignUpErrorScope {
  legalDocuments,
  legalDocument,
  createAccount,
  provisioning,
}

/// Drives every Screen 10 state and contract exchange without navigation.
///
/// Navigation stays in the screen callbacks so logic tests can assert the
/// resulting route without a live app shell. No write is attempted while the
/// connectivity monitor reports offline, and reconnect never automatically
/// retries an unconfirmed mutation (`apps/mobile/AGENTS.md` offline invariant).
class SignUpController extends EnvoyNotifier {
  late final AuthGateway authGateway;
  late final CoreServiceClient coreClient;
  late final Platform _platform;
  late final DateTime Function() _now;

  /// Device label sent with C-002 (`AccountSession.deviceLabel`).
  late final String deviceLabel;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  StreamSubscription<AuthIdentity?>? _identitySubscription;
  bool _disposed = false;
  late bool _isOffline;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    final SignUpControllerConfig config = ref.watch(
      signUpControllerConfigProvider,
    );
    authGateway = ref.watch(authGatewayProvider);
    coreClient = ref.watch(coreServiceClientProvider);
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    deviceLabel = config.deviceLabel.trim();
    _platform = config.platform ?? _platformFor(defaultTargetPlatform);
    _now = config.now ?? DateTime.now;
    _locale = config.initialLocale;
    _isOffline = connectivity.current == ConnectionStatus.offline;
    if (deviceLabel.isEmpty || deviceLabel.length > 100) {
      throw ArgumentError.value(
        config.deviceLabel,
        'deviceLabel',
        'Must be 1 to 100 characters (C-002).',
      );
    }
    _connectivitySubscription = connectivity.changes.listen(
      _onConnectivityChanged,
    );
    _identitySubscription = authGateway.identityChanges.listen(
      _onIdentityChanged,
    );
    ref.onDispose(() {
      _disposed = true;
      markDisposed();
      unawaited(_connectivitySubscription?.cancel());
      unawaited(_identitySubscription?.cancel());
    });
    return revision;
  }

  static const List<LegalDocumentType> requiredLegalTypes = <LegalDocumentType>[
    LegalDocumentType.terms,
    LegalDocumentType.privacy,
    LegalDocumentType.aiDisclosure,
  ];

  /// Locale tag shape accepted for `Account.locale` (C-002).
  static final RegExp localePattern = RegExp(
    r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$',
  );

  SignUpStage _stage = SignUpStage.form;
  bool _isSendingVerification = false;
  bool _isResending = false;
  bool _isRefreshingVerification = false;
  bool _isCreatingAccount = false;
  bool _isProvisioning = false;
  bool _isLoadingLegalDocuments = false;
  bool _isLoadingLegalDocument = false;

  String _email = '';
  String _password = '';
  String _displayName = '';
  late String _locale;
  bool _ageConfirmed = false;
  bool _underage = false;
  bool _termsAccepted = false;
  bool _privacyAccepted = false;
  bool _aiDisclosureAccepted = false;

  bool _emailVerified = false;
  bool _verificationSent = false;
  bool _duplicateAccount = false;
  bool _resendThrottled = false;
  int? _resendAvailableAtMs;

  String? _emailError;
  String? _passwordError;
  String? _displayNameError;
  String? _localeError;
  String? _ageError;
  String? _legalError;
  String? _formError;
  String? _verificationError;
  String? _resendError;
  String? _legalDocumentsError;
  String? _provisioningError;
  String? _legalDocumentError;

  Map<LegalDocumentType, LegalDocument> _legalDocuments =
      const <LegalDocumentType, LegalDocument>{};
  LegalDocumentType? _legalDocumentType;
  LegalDocument? _loadedLegalDocument;
  AccountView? _account;
  List<LegalAcceptance> _legalAcceptances = const <LegalAcceptance>[];
  PersonalAgent? _personalAgent;
  SignUpCompletion? _completion;

  static Platform _platformFor(TargetPlatform targetPlatform) {
    return targetPlatform == TargetPlatform.android
        ? Platform.android
        : Platform.ios;
  }

  SignUpStage get stage => _stage;
  bool get isOffline => _isOffline;
  bool get isSendingVerification => _isSendingVerification;
  bool get isResending => _isResending;
  bool get isRefreshingVerification => _isRefreshingVerification;
  bool get isCreatingAccount => _isCreatingAccount;
  bool get isProvisioning => _isProvisioning;
  bool get isLoadingLegalDocuments => _isLoadingLegalDocuments;
  bool get isLoadingLegalDocument => _isLoadingLegalDocument;

  /// Account creation, verification message sending, or provisioning is in
  /// progress.
  bool get isLoading =>
      _isSendingVerification ||
      _isResending ||
      _isCreatingAccount ||
      _isProvisioning;

  /// True while the form must be disabled for an in-flight account submission
  /// or agent provisioning (`docs/Envoy/screens/10-sign-up.md` loading state).
  bool get isSubmittingAccount => _isCreatingAccount || _isProvisioning;

  /// Any server-owned exchange, document read, or refresh is in progress.
  bool get isBusy => isLoading || _isLoadingLegalDocuments;

  String get email => _email;
  String get password => _password;
  String get displayName => _displayName;
  String get locale => _locale;
  bool get ageConfirmed => _ageConfirmed;
  bool get underage => _underage;
  bool get termsAccepted => _termsAccepted;
  bool get privacyAccepted => _privacyAccepted;
  bool get aiDisclosureAccepted => _aiDisclosureAccepted;

  bool get emailVerified => _emailVerified;
  bool get verificationSent => _verificationSent;
  bool get duplicateAccount => _duplicateAccount;

  String? get emailError => _emailError;
  String? get passwordError => _passwordError;
  String? get displayNameError => _displayNameError;
  String? get localeError => _localeError;
  String? get ageError => _ageError;
  String? get legalError => _legalError;
  String? get formError => _formError;
  String? get verificationError => _verificationError;
  String? get legalDocumentsError => _legalDocumentsError;
  String? get provisioningError => _provisioningError;
  String? get legalDocumentError => _legalDocumentError;

  AccountView? get account => _account;
  List<LegalAcceptance> get legalAcceptances => _legalAcceptances;
  PersonalAgent? get personalAgent => _personalAgent;
  SignUpCompletion? get completion => _completion;

  Map<LegalDocumentType, LegalDocument> get legalDocuments => _legalDocuments;

  LegalDocument? legalDocumentFor(LegalDocumentType type) =>
      _legalDocuments[type];

  bool get hasLegalDocuments =>
      requiredLegalTypes.every(_legalDocuments.containsKey);

  LegalDocumentType? get legalDocumentType => _legalDocumentType;

  LegalDocument? get loadedLegalDocument => _loadedLegalDocument;

  String get legalDocumentTitle {
    final LegalDocumentType? type = _legalDocumentType;
    return _loadedLegalDocument?.title ??
        (type == null ? null : legalDocumentFor(type)?.title) ??
        'Legal document';
  }

  /// Remaining resend cooldown in whole seconds, or zero when resend is
  /// available.
  int get resendCooldownSeconds {
    final int? untilMs = _resendAvailableAtMs;
    if (untilMs == null) {
      return 0;
    }
    final int remainingMs = untilMs - _now().millisecondsSinceEpoch;
    if (remainingMs <= 0) {
      return 0;
    }
    return (remainingMs + 999) ~/ 1000;
  }

  bool get isResendThrottled => resendCooldownSeconds > 0;

  /// Resend failure text; throttle copy tracks the remaining cooldown and
  /// clears when the cooldown expires.
  String? get resendError {
    if (_resendThrottled) {
      final int seconds = resendCooldownSeconds;
      if (seconds > 0) {
        return 'Too many resend attempts. Try again in $seconds seconds.';
      }
      return null;
    }
    return _resendError;
  }

  bool get canSendVerification =>
      _stage == SignUpStage.form &&
      !_isOffline &&
      !isBusy &&
      !_emailVerified &&
      !_verificationSent;

  bool get canResendVerification =>
      _stage == SignUpStage.form &&
      !_isOffline &&
      !isBusy &&
      _verificationSent &&
      !_emailVerified &&
      resendCooldownSeconds == 0;

  bool get canCreateAccount =>
      _stage == SignUpStage.form &&
      !_isOffline &&
      !isBusy &&
      !_underage &&
      _emailVerified &&
      hasLegalDocuments &&
      !_duplicateAccount;

  bool get canBackToSignIn => !isSubmittingAccount;

  void updateEmail(String value) {
    if (_email == value) {
      return;
    }
    final String before = _email.trim().toLowerCase();
    _email = value;
    _emailError = null;
    _formError = null;
    final String after = value.trim().toLowerCase();
    if (after != before) {
      _duplicateAccount = false;
      _emailVerified = false;
      _verificationSent = false;
      _verificationError = null;
      _resendError = null;
      _resendThrottled = false;
      _resendAvailableAtMs = null;
    }
    _notify();
  }

  void updatePassword(String value) {
    if (_password == value) {
      return;
    }
    _password = value;
    _passwordError = null;
    _formError = null;
    _notify();
  }

  void updateDisplayName(String value) {
    if (_displayName == value) {
      return;
    }
    _displayName = value;
    _displayNameError = null;
    _formError = null;
    _notify();
  }

  void updateLocale(String value) {
    if (_locale == value) {
      return;
    }
    _locale = value;
    _localeError = null;
    _formError = null;
    _notify();
  }

  void setAgeConfirmed(bool value) {
    if (_ageConfirmed == value && !(value && _underage)) {
      _ageError = null;
      return;
    }
    _ageConfirmed = value;
    if (value) {
      _underage = false;
    }
    _ageError = null;
    _formError = null;
    _notify();
  }

  /// Records that the visitor confirmed they are under 18 (`FEAT-012`).
  void confirmUnderage() {
    _underage = true;
    _ageConfirmed = false;
    _ageError = null;
    _formError = null;
    _notify();
  }

  void setTermsAccepted(bool value) {
    if (_termsAccepted == value) {
      return;
    }
    _termsAccepted = value;
    _legalError = null;
    _formError = null;
    _notify();
  }

  void setPrivacyAccepted(bool value) {
    if (_privacyAccepted == value) {
      return;
    }
    _privacyAccepted = value;
    _legalError = null;
    _formError = null;
    _notify();
  }

  void setAiDisclosureAccepted(bool value) {
    if (_aiDisclosureAccepted == value) {
      return;
    }
    _aiDisclosureAccepted = value;
    _legalError = null;
    _formError = null;
    _notify();
  }

  /// Loads the current published legal documents (`C-007`) needed for the
  /// acceptance checkboxes and their versions.
  Future<void> initialize() async {
    if (_stage != SignUpStage.form) {
      return;
    }
    if (_isOffline) {
      if (!hasLegalDocuments && _legalDocumentsError == null) {
        _legalDocumentsError = _offlineLegalDocumentsMessage;
        _notify();
      }
      return;
    }
    if (hasLegalDocuments || _isLoadingLegalDocuments) {
      return;
    }
    await loadCurrentLegalDocuments();
  }

  /// Fetches the current Terms, Privacy, and AI disclosure documents.
  Future<void> loadCurrentLegalDocuments() async {
    if (_isLoadingLegalDocuments) {
      return;
    }
    if (_isOffline) {
      _legalDocumentsError = _offlineLegalDocumentsMessage;
      _notify();
      return;
    }
    _isLoadingLegalDocuments = true;
    _legalDocumentsError = null;
    _notify();
    try {
      final List<LegalDocument> documents = await coreClient
          .listLegalDocuments();
      final Map<LegalDocumentType, LegalDocument> byType =
          <LegalDocumentType, LegalDocument>{};
      for (final LegalDocument document in documents) {
        if (requiredLegalTypes.contains(document.documentType)) {
          byType[document.documentType] = document;
        }
      }
      _legalDocuments = Map<LegalDocumentType, LegalDocument>.unmodifiable(
        byType,
      );
      if (!requiredLegalTypes.every(byType.containsKey)) {
        _legalDocumentsError =
            "The required legal documents couldn't be loaded. Try again.";
      }
    } on CoreApiException catch (error) {
      _legalDocumentsError = _coreMessage(
        error,
        scope: _SignUpErrorScope.legalDocuments,
      );
    } on CoreTransportException {
      _legalDocumentsError = _connectionMessage;
    } on CoreProtocolException {
      _legalDocumentsError = _unexpectedResponseMessage;
    } catch (_) {
      _legalDocumentsError = "We couldn't load the legal documents. Try again.";
    } finally {
      _isLoadingLegalDocuments = false;
      _notify();
    }
  }

  /// Creates the Authentication Service identity when needed and sends its
  /// verification message (`FEAT-012`). No Core account is created here.
  Future<void> sendVerificationEmail() async {
    if (_stage != SignUpStage.form ||
        !canSendVerification ||
        _isSendingVerification) {
      return;
    }
    _verificationError = null;
    _resendError = null;
    _resendThrottled = false;
    _resendAvailableAtMs = null;
    _formError = null;
    if (!_validateIdentityFields()) {
      _notify();
      return;
    }
    _isSendingVerification = true;
    _notify();
    try {
      final String enteredEmail = _email.trim();
      final AuthIdentity? current = await authGateway.currentIdentity();
      if (current != null &&
          current.email.trim().toLowerCase() == enteredEmail.toLowerCase()) {
        if (current.emailVerified) {
          _markVerified();
          return;
        }
      } else {
        final AuthIdentity identity = await authGateway.signUpWithCredential(
          email: enteredEmail,
          password: _password,
        );
        if (identity.emailVerified) {
          _markVerified();
          return;
        }
      }
      await authGateway.sendEmailVerificationMessage();
      _verificationSent = true;
      _verificationError = null;
      _resendError = null;
    } on AuthGatewayException catch (error) {
      _handleVerificationGatewayError(error);
    } on CoreTransportException {
      _verificationError = _connectionMessage;
    } catch (_) {
      _verificationError =
          "We couldn't send the verification email. Try again.";
    } finally {
      _isSendingVerification = false;
      _notify();
    }
  }

  /// Resends the Authentication Service verification message and invalidates
  /// the previous link (`FEAT-012`). Handles throttling cooldown.
  Future<void> resendVerificationEmail() async {
    if (_stage != SignUpStage.form || !canResendVerification || _isResending) {
      return;
    }
    _resendError = null;
    _resendThrottled = false;
    _resendAvailableAtMs = null;
    _isResending = true;
    _notify();
    try {
      await authGateway.resendEmailVerificationMessage();
      _resendError = null;
      _resendThrottled = false;
      _resendAvailableAtMs = null;
    } on AuthGatewayException catch (error) {
      if (error.code == AuthGatewayErrorCode.tooManyRequests) {
        final int? wait = error.retryAfterSeconds;
        if (wait != null && wait > 0) {
          _resendThrottled = true;
          _resendAvailableAtMs = _now().millisecondsSinceEpoch + wait * 1000;
        } else {
          _resendError = error.message.isNotEmpty
              ? error.message
              : 'Too many resend attempts. Wait a moment and try again.';
        }
      } else if (error.code == AuthGatewayErrorCode.network) {
        _resendError = _connectionMessage;
      } else {
        _resendError = error.message.isEmpty
            ? "We couldn't resend the verification email. Try again."
            : error.message;
      }
    } catch (_) {
      _resendError = "We couldn't resend the verification email. Try again.";
    } finally {
      _isResending = false;
      _notify();
    }
  }

  /// Re-reads the provider identity after the visitor returns from the
  /// verification link. If the link was opened, account creation unlocks.
  Future<void> refreshVerificationStatus() async {
    if (_stage != SignUpStage.form ||
        _isOffline ||
        _isRefreshingVerification ||
        _email.trim().isEmpty) {
      return;
    }
    _isRefreshingVerification = true;
    try {
      final AuthIdentity? identity = await authGateway.currentIdentity(
        refresh: true,
      );
      if (identity != null &&
          identity.email.trim().toLowerCase() == _email.trim().toLowerCase() &&
          identity.emailVerified) {
        _markVerified();
        _notify();
      }
    } on AuthGatewayException catch (_) {
      // Background refresh never surfaces a modal; explicit actions handle
      // their own verification errors.
    } catch (_) {
      // Ignore transient refresh failures; the form state stays intact.
    } finally {
      _isRefreshingVerification = false;
    }
  }

  /// Validates the form and submits the verified identity assertion to
  /// `C-002`, recording age and legal acceptances and provisioning exactly one
  /// personal agent (`FEAT-012`, `FEAT-001`).
  Future<void> createAccount() async {
    if (_stage != SignUpStage.form ||
        _isCreatingAccount ||
        _isProvisioning ||
        isBusy ||
        _isOffline ||
        _underage ||
        _duplicateAccount) {
      return;
    }
    _formError = null;
    if (!_validateProfileAndLegalFields()) {
      _notify();
      return;
    }
    if (!_emailVerified) {
      _formError =
          'Verify your email address before creating your account. Open the '
          'verification link we emailed you, then try again.';
      _notify();
      return;
    }
    final Map<LegalDocumentType, LegalDocument> docs = _legalDocuments;
    if (!hasLegalDocuments) {
      _legalError =
          _legalDocumentsError ??
          "The legal documents aren't ready yet. Try again in a moment.";
      _notify();
      return;
    }
    _isCreatingAccount = true;
    _notify();
    try {
      final String assertion = await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signUp,
      );
      final AccountSignUpRequest request = AccountSignUpRequest(
        identityAssertion: assertion,
        displayName: _displayName.trim(),
        locale: _locale.trim(),
        ageConfirmed: true,
        legalAcceptances: <LegalAcceptanceSubmission>[
          for (final LegalDocumentType type in requiredLegalTypes)
            LegalAcceptanceSubmission(
              documentType: type,
              documentVersion: docs[type]!.version,
            ),
        ],
        deviceLabel: deviceLabel,
        platform: _platform,
      );
      final SignUpResult result = await coreClient.createAccount(request);
      _account = result.account;
      _legalAcceptances = List<LegalAcceptance>.unmodifiable(
        result.legalAcceptances,
      );
      _emailError = null;
      _passwordError = null;
      _displayNameError = null;
      _localeError = null;
      _ageError = null;
      _legalError = null;
      _formError = null;
      final PersonalAgent? agent = result.personalAgent;
      if (agent != null) {
        _complete(result.account, agent);
      } else {
        _personalAgent = null;
        _provisioningError = null;
        _stage = SignUpStage.provisioningPending;
      }
    } on AuthGatewayException catch (error) {
      _handleCreateAuthError(error);
    } on CoreApiException catch (error) {
      _handleCreateApiError(error);
    } on CoreTransportException {
      _formError = _connectionMessage;
    } on CoreProtocolException {
      _formError = _unexpectedResponseMessage;
    } catch (_) {
      _formError = "We couldn't create your account. Try again.";
    } finally {
      _isCreatingAccount = false;
      _notify();
    }
  }

  /// Retries `C-010` provisioning and returns the one personal agent without
  /// creating a duplicate (`FEAT-001`).
  Future<void> provisionPersonalAgent() async {
    final AccountView? account = _account;
    if (_stage != SignUpStage.provisioningPending ||
        account == null ||
        _isProvisioning ||
        isBusy ||
        _isOffline) {
      return;
    }
    _provisioningError = null;
    _isProvisioning = true;
    _notify();
    try {
      final PersonalAgent agent = await coreClient.provisionPersonalAgent();
      _complete(account, agent);
    } on CoreApiException catch (error) {
      _provisioningError = _coreMessage(
        error,
        scope: _SignUpErrorScope.provisioning,
      );
    } on CoreTransportException {
      _provisioningError = _connectionMessage;
    } on CoreProtocolException {
      _provisioningError = _unexpectedResponseMessage;
    } catch (_) {
      _provisioningError =
          "We couldn't finish setting up your personal agent. Try again.";
    } finally {
      _isProvisioning = false;
      _notify();
    }
  }

  /// Loads the selected legal document through `C-007` for the modal
  /// (`docs/Envoy/screens/10-sign-up.md` Legal document modal error state).
  Future<void> loadLegalDocumentForModal(LegalDocumentType type) async {
    if (_isLoadingLegalDocument) {
      return;
    }
    _legalDocumentType = type;
    _loadedLegalDocument = null;
    _legalDocumentError = null;
    _isLoadingLegalDocument = true;
    _notify();
    try {
      if (_isOffline) {
        _legalDocumentError =
            'Connect to load this legal document, then try again.';
        return;
      }
      final List<LegalDocument> documents = await coreClient.listLegalDocuments(
        documentType: type,
      );
      LegalDocument? match;
      for (final LegalDocument document in documents) {
        if (document.documentType == type) {
          match = document;
          break;
        }
      }
      if (match == null) {
        _legalDocumentError =
            "This legal document couldn't be loaded. Try again.";
        return;
      }
      _loadedLegalDocument = match;
    } on CoreApiException catch (error) {
      _legalDocumentError = _coreMessage(
        error,
        scope: _SignUpErrorScope.legalDocument,
      );
    } on CoreTransportException {
      _legalDocumentError = _connectionMessage;
    } on CoreProtocolException {
      _legalDocumentError = _unexpectedResponseMessage;
    } catch (_) {
      _legalDocumentError =
          "This legal document couldn't be loaded. Try again.";
    } finally {
      _isLoadingLegalDocument = false;
      _notify();
    }
  }

  /// Retries loading the legal document currently shown in the modal.
  Future<void> retryLegalDocumentModal() async {
    final LegalDocumentType? type = _legalDocumentType;
    if (type == null) {
      return;
    }
    await loadLegalDocumentForModal(type);
  }

  /// Clears transient modal state after the legal document modal closes.
  void clearLegalDocumentModal() {
    _loadedLegalDocument = null;
    _legalDocumentError = null;
    _legalDocumentType = null;
  }

  bool _validateIdentityFields() {
    var valid = true;
    final String trimmedEmail = _email.trim();
    if (trimmedEmail.isEmpty) {
      _emailError = 'Enter your email address.';
      valid = false;
    } else if (!contractEmailPattern.hasMatch(trimmedEmail)) {
      _emailError = 'Enter a valid email address.';
      valid = false;
    } else {
      _emailError = null;
    }
    if (_password.isEmpty) {
      _passwordError = 'Enter a password.';
      valid = false;
    } else {
      _passwordError = null;
    }
    return valid;
  }

  bool _validateProfileAndLegalFields() {
    var valid = true;
    final String name = _displayName.trim();
    if (name.isEmpty) {
      _displayNameError = 'Enter a display name.';
      valid = false;
    } else if (name.length > 100) {
      _displayNameError = 'Use 100 characters or fewer for your display name.';
      valid = false;
    } else {
      _displayNameError = null;
    }
    final String locale = _locale.trim();
    if (locale.isEmpty) {
      _localeError = 'Enter a locale, such as en-US.';
      valid = false;
    } else if (locale.length > 20 || !localePattern.hasMatch(locale)) {
      _localeError = 'Enter a locale like en-US.';
      valid = false;
    } else {
      _localeError = null;
    }
    if (!_ageConfirmed) {
      _ageError = 'Confirm that you are 18 or older.';
      valid = false;
    } else {
      _ageError = null;
    }
    if (!hasLegalDocuments) {
      _legalError =
          _legalDocumentsError ??
          "The legal documents aren't ready yet. Try again in a moment.";
      valid = false;
    } else {
      final List<String> missing = <String>[
        if (!_termsAccepted) 'Terms',
        if (!_privacyAccepted) 'Privacy Policy',
        if (!_aiDisclosureAccepted) 'AI disclosure',
      ];
      if (missing.isNotEmpty) {
        _legalError =
            'Accept the ${_joinNames(missing)} to create your account.';
        valid = false;
      } else {
        _legalError = null;
      }
    }
    return valid;
  }

  static String _joinNames(List<String> names) {
    if (names.length == 1) {
      return names.single;
    }
    return '${names.sublist(0, names.length - 1).join(', ')}, and '
        '${names.last}';
  }

  void _handleVerificationGatewayError(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.invalidEmail:
        _emailError = error.message;
      case AuthGatewayErrorCode.weakPassword:
        _passwordError = error.message;
      case AuthGatewayErrorCode.emailAlreadyInUse:
        _duplicateAccount = true;
        _verificationError = null;
      case AuthGatewayErrorCode.tooManyRequests:
        _verificationError = _throttleMessage(error);
      case AuthGatewayErrorCode.network:
        _verificationError = _connectionMessage;
      default:
        _verificationError = error.message.isEmpty
            ? "We couldn't send the verification email. Try again."
            : error.message;
    }
  }

  void _handleCreateAuthError(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.emailAlreadyInUse:
        _duplicateAccount = true;
        _formError = null;
      case AuthGatewayErrorCode.noCurrentIdentity:
        _formError =
            'Verify your email address again before creating your account. '
            'Send a new verification email and open its link.';
      case AuthGatewayErrorCode.network:
        _formError = _connectionMessage;
      case AuthGatewayErrorCode.tooManyRequests:
        _formError = _throttleMessage(error);
      default:
        _formError = error.message.isEmpty
            ? "We couldn't create your account. Try again."
            : error.message;
    }
  }

  void _handleCreateApiError(CoreApiException error) {
    if (error.isConflict) {
      _duplicateAccount = true;
      _formError = null;
      return;
    }
    if (error.statusCode == 401) {
      _formError =
          'Your email verification expired. Resend the verification email, '
          'open the new link, then try again.';
      return;
    }
    _formError = _coreMessage(error, scope: _SignUpErrorScope.createAccount);
  }

  String _throttleMessage(AuthGatewayException error) {
    final int? wait = error.retryAfterSeconds;
    if (wait != null && wait > 0) {
      return 'Too many attempts. Try again in $wait seconds.';
    }
    return error.message.isNotEmpty
        ? error.message
        : 'Too many attempts. Wait a moment and try again.';
  }

  String _coreMessage(
    CoreApiException error, {
    required _SignUpErrorScope scope,
  }) {
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      return wait == null
          ? 'Too many attempts. Wait a moment and try again.'
          : 'Too many attempts. Try again in $wait seconds.';
    }
    if (error.isForbidden) {
      if (scope == _SignUpErrorScope.provisioning) {
        return "Your account doesn't allow personal agent setup right now.";
      }
      return "You don't have permission to do that with this account.";
    }
    if (error.isUnauthorized) {
      return 'Your session ended before this finished. Try again.';
    }
    if (error.isUnprocessable || error.statusCode == 400) {
      return error.message.isEmpty
          ? 'Some details were not accepted. Check them and try again.'
          : error.message;
    }
    if (error.isServerError || error.statusCode == 408) {
      return 'The service is having trouble right now. Try again in a '
          'moment.';
    }
    if (error.isNotFound && scope == _SignUpErrorScope.legalDocument) {
      return "This legal document isn't available right now. Try again.";
    }
    if (error.message.isNotEmpty) {
      return error.message;
    }
    if (scope == _SignUpErrorScope.provisioning) {
      return "We couldn't finish setting up your personal agent. Try again.";
    }
    if (scope == _SignUpErrorScope.legalDocuments ||
        scope == _SignUpErrorScope.legalDocument) {
      return "We couldn't load the legal document. Try again.";
    }
    return "We couldn't create your account. Try again.";
  }

  void _markVerified() {
    _emailVerified = true;
    _verificationSent = false;
    _verificationError = null;
    _resendError = null;
    _resendThrottled = false;
    _resendAvailableAtMs = null;
  }

  void _complete(AccountView account, PersonalAgent agent) {
    _account = account;
    _personalAgent = agent;
    _provisioningError = null;
    _formError = null;
    _stage = SignUpStage.completed;
    _completion = SignUpCompletion(
      account: account,
      personalAgent: agent,
      nextRoute: AppRoutes.onboarding,
    );
  }

  void _onIdentityChanged(AuthIdentity? identity) {
    if (identity == null) {
      return;
    }
    final String entered = _email.trim().toLowerCase();
    if (entered.isEmpty) {
      return;
    }
    if (identity.email.trim().toLowerCase() != entered) {
      return;
    }
    if (identity.emailVerified && !_emailVerified) {
      _markVerified();
      _notify();
    }
  }

  void _onConnectivityChanged(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    if (offline) {
      if (!hasLegalDocuments && _legalDocumentsError == null) {
        _legalDocumentsError = _offlineLegalDocumentsMessage;
      }
      _notify();
      return;
    }
    _notify();
    if (!hasLegalDocuments && !_isLoadingLegalDocuments) {
      unawaited(loadCurrentLegalDocuments());
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }

  static const String _connectionMessage =
      "Couldn't connect to Envoy. Check your connection and try again.";
  static const String _unexpectedResponseMessage =
      'Envoy returned an unexpected response. Try again.';
  static const String _offlineLegalDocumentsMessage =
      'Connect to load the legal documents before accepting them.';
}
