/// State controller for Screen 1 `/sign-in` (`docs/Envoy/screens/01-sign-in.md`).
///
/// Owns the credential, MFA, legal re-acceptance, reactivation, and personal
/// agent provisioning state machine. Authentication stays behind [AuthGateway]
/// and every Core Service exchange goes through the typed contract client
/// (`C-003`, `C-004`, `C-007`, `C-010`; `FEAT-001`, `FEAT-014`).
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

/// Per-route configuration for the Sign In controller.
typedef SignInControllerConfig = ({
  String deviceLabel,
  Platform? platform,
  String? returnToRoute,
});

/// Default configuration; route wiring overrides this with the route's
/// return destination and device metadata.
final signInControllerConfigProvider =
    Provider<SignInControllerConfig>((ref) {
      return (
        deviceLabel: 'This device',
        platform: null,
        returnToRoute: null,
      );
    });

final signInControllerProvider =
    NotifierProvider<SignInController, int>(SignInController.new);

/// The step the screen currently owns.
enum SignInStage {
  credentials,
  mfa,
  legalReacceptance,
  reactivation,
  provisioning,
  completed,
}

/// Signed-in owner identity and the one provisioned personal agent.
class SignInCompletion {
  const SignInCompletion({
    required this.account,
    required this.personalAgent,
    required this.returnToRoute,
  });

  final AccountView account;
  final PersonalAgent personalAgent;

  /// Protected route remembered by the auth gate, when present.
  final String? returnToRoute;
}

/// Recovery failure surfaced back on Sign In by the recovery flow
/// (`docs/Envoy/screens/01-sign-in.md` Sign-in feedback error state).
class SignInRecoveryFeedback {
  const SignInRecoveryFeedback({required this.title, required this.message});

  final String title;
  final String message;
}

enum _SignInErrorScope {
  signIn,
  mfa,
  legal,
  reactivation,
  provisioning,
  recovery,
}

/// Drives every Screen 1 state and contract exchange without navigation.
///
/// Navigation stays in the screen callbacks so logic tests can assert the
/// resulting route without a live app shell. No write is attempted while the
/// connectivity monitor reports offline, and reconnect never automatically
/// retries an unconfirmed mutation (`apps/mobile/AGENTS.md` offline invariant).
class SignInController extends EnvoyNotifier {
  late final AuthGateway authGateway;
  late final CoreServiceClient coreClient;
  late final Platform _platform;

  /// Device label sent with C-003 (`AccountSession.deviceLabel`).
  late final String deviceLabel;

  /// Protected route to reopen after authentication, when the auth gate
  /// interrupted a deep link or an expired session.
  late final String? returnToRoute;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  bool _disposed = false;
  late bool _isOffline;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    final SignInControllerConfig config = ref.watch(
      signInControllerConfigProvider,
    );
    authGateway = ref.watch(authGatewayProvider);
    coreClient = ref.watch(coreServiceClientProvider);
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    deviceLabel = config.deviceLabel.trim();
    _platform = config.platform ?? _platformFor(defaultTargetPlatform);
    returnToRoute = config.returnToRoute;
    _isOffline = connectivity.current == ConnectionStatus.offline;
    if (deviceLabel.isEmpty || deviceLabel.length > 100) {
      throw ArgumentError.value(
        config.deviceLabel,
        'deviceLabel',
        'Must be 1 to 100 characters (C-003).',
      );
    }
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

  SignInStage _stage = SignInStage.credentials;
  bool _isAuthenticating = false;
  bool _isVerifyingMfa = false;
  bool _isAcceptingLegal = false;
  bool _isLoadingLegalDocument = false;
  bool _isReactivating = false;
  bool _isProvisioning = false;
  bool _isRetryingRecovery = false;

  String _email = '';
  String _password = '';
  String _mfaCode = '';
  String? _emailError;
  String? _passwordError;
  String? _authError;
  String? _mfaError;
  String? _legalAcceptError;
  String? _legalDocumentError;
  String? _reactivationError;
  String? _provisioningError;

  String? _mfaChallengeId;
  String? _reacceptanceToken;
  List<LegalDocument> _pendingLegalDocuments = const <LegalDocument>[];
  int _legalDocumentIndex = 0;
  bool _hasViewedCurrentLegalDocument = false;
  LegalDocument? _loadedLegalDocument;
  String? _reactivationToken;
  AccountView? _account;
  PersonalAgent? _personalAgent;
  SignInCompletion? _completion;
  SignInRecoveryFeedback? _recoveryFeedback;
  FutureOr<void> Function()? _recoveryRetry;

  static Platform _platformFor(TargetPlatform targetPlatform) {
    return targetPlatform == TargetPlatform.android
        ? Platform.android
        : Platform.ios;
  }

  SignInStage get stage => _stage;
  bool get isOffline => _isOffline;
  bool get isAuthenticating => _isAuthenticating;
  bool get isVerifyingMfa => _isVerifyingMfa;
  bool get isAcceptingLegal => _isAcceptingLegal;
  bool get isLoadingLegalDocument => _isLoadingLegalDocument;
  bool get isReactivating => _isReactivating;
  bool get isProvisioning => _isProvisioning;
  bool get isRetryingRecovery => _isRetryingRecovery;

  /// Authentication, MFA, legal acceptance, reactivation, or provisioning is in
  /// progress.
  bool get isLoading =>
      _isAuthenticating ||
      _isVerifyingMfa ||
      _isAcceptingLegal ||
      _isReactivating ||
      _isProvisioning;

  /// Any server-owned exchange or document read is in progress.
  bool get isBusy => isLoading || _isLoadingLegalDocument;

  String get email => _email;
  String get password => _password;
  String get mfaCode => _mfaCode;
  String? get emailError => _emailError;
  String? get passwordError => _passwordError;
  String? get authError => _authError;
  String? get mfaError => _mfaError;
  String? get legalAcceptError => _legalAcceptError;
  String? get legalDocumentError => _legalDocumentError;
  String? get reactivationError => _reactivationError;
  String? get provisioningError => _provisioningError;

  String? get mfaChallengeId => _mfaChallengeId;

  List<LegalDocument> get pendingLegalDocuments => _pendingLegalDocuments;

  /// The legal document currently awaiting re-acceptance, or null when none
  /// is pending.
  LegalDocument? get currentLegalDocument {
    if (_legalDocumentIndex < 0 ||
        _legalDocumentIndex >= _pendingLegalDocuments.length) {
      return null;
    }
    return _pendingLegalDocuments[_legalDocumentIndex];
  }

  /// One-based position of [currentLegalDocument] among pending documents.
  int get legalDocumentPosition => _legalDocumentIndex + 1;

  bool get hasMultiplePendingLegalDocuments =>
      _pendingLegalDocuments.length > 1;

  bool get hasViewedCurrentLegalDocument => _hasViewedCurrentLegalDocument;

  /// The loaded current legal document shown inside the legal modal.
  LegalDocument? get loadedLegalDocument => _loadedLegalDocument;

  /// Acceptance stays paused until the current version loaded successfully.
  bool get canAcceptCurrentLegalDocument =>
      _stage == SignInStage.legalReacceptance &&
      currentLegalDocument != null &&
      _hasViewedCurrentLegalDocument &&
      !_isAcceptingLegal &&
      !_isOffline;

  PersonalAgent? get personalAgent => _personalAgent;
  AccountView? get account => _account;
  SignInCompletion? get completion => _completion;
  SignInRecoveryFeedback? get recoveryFeedback => _recoveryFeedback;
  bool get canRetryRecovery => _recoveryRetry != null;

  /// Owner-readable destination for the re-auth notice, or null when no
  /// interrupted destination is being reopened.
  String? get reauthDestinationLabel => destinationLabelFor(returnToRoute);

  /// Route to open after successful authentication, defaulting to Owner
  /// Sessions (`docs/Envoy/screens.md` Navigation Map).
  String get postSignInDestination {
    final String? route = returnToRoute;
    if (route == null ||
        route.isEmpty ||
        route == AppRoutes.signIn ||
        route == AppRoutes.launch) {
      return AppRoutes.ownerSessions;
    }
    return route;
  }

  /// Resolves a declared route to its screen name for the re-auth notice.
  static String? destinationLabelFor(String? route) {
    if (route == null || route.isEmpty || route == AppRoutes.signIn) {
      return null;
    }
    final String path = Uri.tryParse(route)?.path ?? route;
    if (path == AppRoutes.launch) {
      return null;
    }
    const Map<String, String> labels = <String, String>{
      AppRoutes.ownerSessions: 'Owner Sessions',
      AppRoutes.friendConnections: 'Friend Connections',
      AppRoutes.agentControls: 'Agent Controls',
      AppRoutes.memory: 'Memory',
      AppRoutes.approvals: 'Approvals',
      AppRoutes.actionLog: 'Action Log',
      AppRoutes.signUp: 'Sign Up',
      AppRoutes.onboarding: 'Onboarding',
      AppRoutes.notifications: 'Notifications',
      AppRoutes.settings: 'Settings',
      AppRoutes.ownerProfile: 'Owner Profile',
      AppRoutes.paymentMethods: 'Payment Methods',
      AppRoutes.safetyHelp: 'Safety & Help',
      AppRoutes.recoverAccess: 'Recover Access',
      AppRoutes.signIn: 'Sign In',
    };
    final String? exact = labels[path];
    if (exact != null) {
      return exact == 'Sign In' ? null : exact;
    }
    if (path.startsWith('${AppRoutes.ownerSessions}/')) {
      return 'Owner Session';
    }
    if (path.startsWith('/threads/')) {
      return 'Friend Thread';
    }
    return 'the screen you requested';
  }

  void updateEmail(String value) {
    if (_email == value) {
      return;
    }
    _email = value;
    _emailError = null;
    _authError = null;
    _notify();
  }

  void updatePassword(String value) {
    if (_password == value) {
      return;
    }
    _password = value;
    _passwordError = null;
    _authError = null;
    _notify();
  }

  void updateMfaCode(String value) {
    if (_mfaCode == value) {
      return;
    }
    _mfaCode = value;
    _mfaError = null;
    _notify();
  }

  /// Surfaces a recovery-email failure reported back to Sign In with an
  /// optional retry operation (`docs/Envoy/screens/01-sign-in.md`).
  void reportRecoveryFailure({
    required String message,
    String? title,
    FutureOr<void> Function()? onRetry,
  }) {
    _recoveryFeedback = SignInRecoveryFeedback(
      title: title ?? "Recovery email couldn't be sent",
      message: message,
    );
    _recoveryRetry = onRetry;
    _notify();
  }

  void clearRecoveryFeedback() {
    if (_recoveryFeedback == null && _recoveryRetry == null) {
      return;
    }
    _recoveryFeedback = null;
    _recoveryRetry = null;
    _notify();
  }

  /// Retries a failed recovery operation through the caller-supplied retry.
  Future<void> retryRecovery() async {
    final FutureOr<void> Function()? retry = _recoveryRetry;
    if (retry == null || _isRetryingRecovery) {
      return;
    }
    _isRetryingRecovery = true;
    _notify();
    try {
      await retry();
      _recoveryFeedback = null;
      _recoveryRetry = null;
    } on AuthGatewayException catch (error) {
      _recoveryFeedback = SignInRecoveryFeedback(
        title: _recoveryFeedback?.title ?? "Recovery email couldn't be sent",
        message: _authGatewayMessage(error),
      );
    } on CoreApiException catch (error) {
      _recoveryFeedback = SignInRecoveryFeedback(
        title: _recoveryFeedback?.title ?? "Recovery email couldn't be sent",
        message: _coreMessage(error, scope: _SignInErrorScope.recovery),
      );
    } on CoreTransportException {
      _recoveryFeedback = SignInRecoveryFeedback(
        title: _recoveryFeedback?.title ?? "Recovery email couldn't be sent",
        message: _connectionMessage,
      );
    } on CoreProtocolException {
      _recoveryFeedback = SignInRecoveryFeedback(
        title: _recoveryFeedback?.title ?? "Recovery email couldn't be sent",
        message: _unexpectedResponseMessage,
      );
    } catch (_) {
      _recoveryFeedback = SignInRecoveryFeedback(
        title: _recoveryFeedback?.title ?? "Recovery email couldn't be sent",
        message: "The recovery email couldn't be sent. Try again.",
      );
    } finally {
      _isRetryingRecovery = false;
      _notify();
    }
  }

  /// Authenticates through the Authentication Service and bootstraps the Core
  /// Service session (`C-003`), then advances through any Core Service gate.
  Future<void> continueWithCredentials() async {
    if (_stage != SignInStage.credentials ||
        _isAuthenticating ||
        isBusy ||
        _isOffline) {
      return;
    }
    _authError = null;
    _emailError = null;
    _passwordError = null;
    if (!_validateCredentials()) {
      _notify();
      return;
    }
    _isAuthenticating = true;
    _notify();
    try {
      final AuthIdentity identity = await authGateway.signInWithCredential(
        email: _email.trim(),
        password: _password,
      );
      if (!identity.emailVerified) {
        _authError =
            'Verify your email address before signing in. Open the '
            'verification link we sent you, then try again.';
        return;
      }
      final String assertion = await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signIn,
      );
      final SignInResult result = await coreClient.signIn(
        SignInRequest(
          identityAssertion: assertion,
          deviceLabel: deviceLabel,
          platform: _platform,
        ),
      );
      _isAuthenticating = false;
      await _applySignInResult(result);
    } on AuthGatewayException catch (error) {
      _handleAuthGatewayError(error, field: _AuthField.email);
    } on CoreApiException catch (error) {
      _authError = _coreMessage(error, scope: _SignInErrorScope.signIn);
    } on CoreTransportException {
      _authError = _connectionMessage;
    } on CoreProtocolException {
      _authError = _unexpectedResponseMessage;
    } catch (_) {
      _authError = _genericSignInMessage;
    } finally {
      _isAuthenticating = false;
      _notify();
    }
  }

  /// Submits the second-factor code to the Core Service (`C-004`).
  Future<void> submitMfaCode() async {
    final String? challengeId = _mfaChallengeId;
    if (_stage != SignInStage.mfa ||
        challengeId == null ||
        _isVerifyingMfa ||
        isBusy ||
        _isOffline) {
      return;
    }
    _mfaError = null;
    final String code = _mfaCode.trim();
    if (code.isEmpty) {
      _mfaError = 'Enter the verification code from your email.';
      _notify();
      return;
    }
    _isVerifyingMfa = true;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.mfa,
      );
      final SignInResult result = await coreClient.continueSignIn(
        MfaSignInContinuation(mfaChallengeId: challengeId, code: code),
      );
      _isVerifyingMfa = false;
      await _applySignInResult(result);
    } on AuthGatewayException catch (error) {
      _mfaError = _authGatewayMessage(error);
    } on CoreApiException catch (error) {
      _mfaError = _coreMessage(error, scope: _SignInErrorScope.mfa);
    } on CoreTransportException {
      _mfaError = _connectionMessage;
    } on CoreProtocolException {
      _mfaError = _unexpectedResponseMessage;
    } catch (_) {
      _mfaError = "We couldn't verify that code. Try again.";
    } finally {
      _isVerifyingMfa = false;
      _notify();
    }
  }

  /// Loads the current published legal document through `C-007` for the legal
  /// modal. Acceptance stays paused until this succeeds.
  Future<void> loadCurrentLegalDocument() async {
    final LegalDocument? pending = currentLegalDocument;
    if (_stage != SignInStage.legalReacceptance ||
        pending == null ||
        _isLoadingLegalDocument ||
        _isOffline) {
      return;
    }
    _isLoadingLegalDocument = true;
    _legalDocumentError = null;
    _loadedLegalDocument = null;
    _hasViewedCurrentLegalDocument = false;
    _notify();
    try {
      final List<LegalDocument> documents = await coreClient.listLegalDocuments(
        documentType: pending.documentType,
      );
      LegalDocument? current;
      for (final LegalDocument document in documents) {
        if (document.documentType == pending.documentType) {
          current = document;
          break;
        }
      }
      if (current == null) {
        _legalDocumentError =
            "The updated legal document couldn't be loaded. Try again.";
        return;
      }
      _loadedLegalDocument = current;
      _hasViewedCurrentLegalDocument = true;
      if (current.version != pending.version ||
          current.title != pending.title ||
          current.bodyText != pending.bodyText) {
        final List<LegalDocument> updated = List<LegalDocument>.of(
          _pendingLegalDocuments,
        );
        updated[_legalDocumentIndex] = current;
        _pendingLegalDocuments = List<LegalDocument>.unmodifiable(updated);
      }
    } on AuthGatewayException catch (error) {
      _legalDocumentError = _authGatewayMessage(error);
    } on CoreApiException catch (error) {
      _legalDocumentError = _coreMessage(error, scope: _SignInErrorScope.legal);
    } on CoreTransportException {
      _legalDocumentError = _connectionMessage;
    } on CoreProtocolException {
      _legalDocumentError = _unexpectedResponseMessage;
    } catch (_) {
      _legalDocumentError =
          "The updated legal document couldn't be loaded. Try again.";
    } finally {
      _isLoadingLegalDocument = false;
      _notify();
    }
  }

  /// Accepts the current legal document version and continues sign-in through
  /// `C-004`.
  Future<void> acceptCurrentLegalDocument() async {
    final LegalDocument? document = currentLegalDocument;
    final String? token = _reacceptanceToken;
    if (_stage != SignInStage.legalReacceptance ||
        document == null ||
        token == null ||
        _isAcceptingLegal ||
        isBusy ||
        _isOffline) {
      return;
    }
    _legalAcceptError = null;
    if (!_hasViewedCurrentLegalDocument) {
      _legalAcceptError =
          'Open the updated legal document before accepting it.';
      _notify();
      return;
    }
    _isAcceptingLegal = true;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.legalReacceptance,
      );
      final SignInResult result = await coreClient.continueSignIn(
        LegalReacceptanceSignInContinuation(
          reacceptanceToken: token,
          documentType: document.documentType,
          documentVersion: document.version,
        ),
      );
      _isAcceptingLegal = false;
      await _applySignInResult(result);
    } on AuthGatewayException catch (error) {
      _legalAcceptError = _authGatewayMessage(error);
    } on CoreApiException catch (error) {
      if (error.isConflict) {
        _hasViewedCurrentLegalDocument = false;
        _loadedLegalDocument = null;
      }
      _legalAcceptError = _coreMessage(error, scope: _SignInErrorScope.legal);
    } on CoreTransportException {
      _legalAcceptError = _connectionMessage;
    } on CoreProtocolException {
      _legalAcceptError = _unexpectedResponseMessage;
    } catch (_) {
      _legalAcceptError = "We couldn't save your legal acceptance. Try again.";
    } finally {
      _isAcceptingLegal = false;
      _notify();
    }
  }

  /// Reactivates a deactivated account through `C-004`.
  Future<void> reactivateAccount() async {
    final String? token = _reactivationToken;
    if (_stage != SignInStage.reactivation ||
        token == null ||
        _isReactivating ||
        isBusy ||
        _isOffline) {
      return;
    }
    _reactivationError = null;
    _isReactivating = true;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.reactivation,
      );
      final SignInResult result = await coreClient.continueSignIn(
        ReactivationSignInContinuation(reactivationToken: token),
      );
      _isReactivating = false;
      await _applySignInResult(result);
    } on AuthGatewayException catch (error) {
      _reactivationError = _authGatewayMessage(error);
    } on CoreApiException catch (error) {
      _reactivationError = _coreMessage(
        error,
        scope: _SignInErrorScope.reactivation,
      );
    } on CoreTransportException {
      _reactivationError = _connectionMessage;
    } on CoreProtocolException {
      _reactivationError = _unexpectedResponseMessage;
    } catch (_) {
      _reactivationError =
          "We couldn't reactivate your account. Your account is still "
          'deactivated. Try again.';
    } finally {
      _isReactivating = false;
      _notify();
    }
  }

  /// Idempotently provisions or retries the one personal agent (`C-010`).
  Future<void> provisionPersonalAgent() async {
    final AccountView? account = _account;
    if (_stage != SignInStage.provisioning ||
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
      _isProvisioning = false;
      _completeSignIn(account, agent);
    } on CoreApiException catch (error) {
      _provisioningError = _coreMessage(
        error,
        scope: _SignInErrorScope.provisioning,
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

  Future<void> _applySignInResult(SignInResult result) async {
    switch (result.status) {
      case SignInStatus.signedIn:
        final AccountView account = result.account!;
        final PersonalAgent? agent = result.personalAgent;
        _account = account;
        _authError = null;
        _mfaError = null;
        _legalAcceptError = null;
        _legalDocumentError = null;
        _reactivationError = null;
        _mfaChallengeId = null;
        _mfaCode = '';
        _reacceptanceToken = null;
        _pendingLegalDocuments = const <LegalDocument>[];
        _legalDocumentIndex = 0;
        _hasViewedCurrentLegalDocument = false;
        _loadedLegalDocument = null;
        _reactivationToken = null;
        if (agent != null) {
          _completeSignIn(account, agent);
          return;
        }
        _stage = SignInStage.provisioning;
        _personalAgent = null;
        _provisioningError = null;
        _notify();
        await provisionPersonalAgent();
      case SignInStatus.mfaRequired:
        _stage = SignInStage.mfa;
        _mfaChallengeId = result.mfaChallengeId;
        _mfaCode = '';
        _mfaError = null;
        _authError = null;
        _notify();
      case SignInStatus.legalReacceptanceRequired:
        _stage = SignInStage.legalReacceptance;
        _reacceptanceToken = result.reacceptanceToken;
        _pendingLegalDocuments = List<LegalDocument>.unmodifiable(
          result.pendingLegalDocuments ?? const <LegalDocument>[],
        );
        _legalDocumentIndex = 0;
        _hasViewedCurrentLegalDocument = false;
        _loadedLegalDocument = null;
        _legalDocumentError = null;
        _legalAcceptError = null;
        _notify();
      case SignInStatus.reactivationRequired:
        _stage = SignInStage.reactivation;
        _reactivationToken = result.reactivationToken;
        _reactivationError = null;
        _notify();
    }
  }

  void _completeSignIn(AccountView account, PersonalAgent agent) {
    _account = account;
    _personalAgent = agent;
    _stage = SignInStage.completed;
    _completion = SignInCompletion(
      account: account,
      personalAgent: agent,
      returnToRoute: postSignInDestination,
    );
    _notify();
  }

  bool _validateCredentials() {
    var valid = true;
    final String trimmedEmail = _email.trim();
    if (trimmedEmail.isEmpty) {
      _emailError = 'Enter your email address.';
      valid = false;
    } else if (!contractEmailPattern.hasMatch(trimmedEmail)) {
      _emailError = 'Enter a valid email address.';
      valid = false;
    }
    if (_password.isEmpty) {
      _passwordError = 'Enter your password.';
      valid = false;
    }
    return valid;
  }

  void _handleAuthGatewayError(
    AuthGatewayException error, {
    required _AuthField field,
  }) {
    if (error.code == AuthGatewayErrorCode.invalidEmail) {
      if (field == _AuthField.mfa) {
        _mfaError = error.message;
      } else {
        _emailError = error.message;
      }
      return;
    }
    final String message = _authGatewayMessage(error);
    if (field == _AuthField.mfa) {
      _mfaError = message;
      return;
    }
    _authError = message;
  }

  String _authGatewayMessage(AuthGatewayException error) {
    if (error.code == AuthGatewayErrorCode.tooManyRequests &&
        error.retryAfterSeconds != null) {
      return 'Too many attempts. Try again in ${error.retryAfterSeconds} '
          'seconds.';
    }
    return error.message.isEmpty ? _genericSignInMessage : error.message;
  }

  String _coreMessage(
    CoreApiException error, {
    required _SignInErrorScope scope,
  }) {
    if (error.isThrottled) {
      final int? wait = error.retryAfterSeconds;
      return wait == null
          ? 'Too many attempts. Wait a moment and try again.'
          : 'Too many attempts. Try again in $wait seconds.';
    }
    if (error.isForbidden) {
      return "You don't have permission to sign in with this account.";
    }
    if (error.isConflict && scope == _SignInErrorScope.legal) {
      return 'This legal document changed again. Open the updated document '
          'and accept it to continue.';
    }
    if (error.isNotFound && scope == _SignInErrorScope.signIn) {
      return 'No Envoy account uses this email yet. Create an account to get '
          'started.';
    }
    if (error.isUnauthorized) {
      switch (scope) {
        case _SignInErrorScope.signIn:
          return "We couldn't verify that sign-in. Try again.";
        case _SignInErrorScope.mfa:
          return "That verification code didn't match or has expired. Check "
              'the code and try again.';
        case _SignInErrorScope.legal:
          return 'Your legal acceptance could not be verified. Try again.';
        case _SignInErrorScope.reactivation:
          return 'Your reactivation session could not be verified. Try again.';
        case _SignInErrorScope.provisioning:
          return 'Your session ended before setup finished. Sign in again.';
        case _SignInErrorScope.recovery:
          return 'Your recovery session could not be verified. Try again.';
      }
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
    if (error.message.isNotEmpty) {
      return error.message;
    }
    return _genericSignInMessage;
  }

  void _onConnectivityChanged(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    _notify();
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
  static const String _genericSignInMessage =
      "We couldn't sign you in. Try again.";
}

enum _AuthField { email, mfa }
