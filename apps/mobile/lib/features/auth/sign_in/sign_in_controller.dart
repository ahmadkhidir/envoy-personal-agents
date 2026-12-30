/// Screen 1 `/sign-in` state and authentication flow
/// (`docs/Envoy/screens/01-sign-in.md`; `FEAT-012`, `FEAT-014`, `FEAT-001`;
/// `.contracts/api/paths/C-003`, `C-004`, `C-007`, `C-008` models, `C-010`;
/// `docs/Envoy/user-flow.md` § Global Flows).
///
/// The controller owns the Screen 1 state machine: credential sign-in through
/// the provider-neutral [AuthGateway], the Core Service C-003/C-004 steps
/// (MFA email code, legal re-acceptance recorded as the C-008 LegalAcceptance
/// entity, reactivation), the C-006 rotating session established by the single
/// Core client on `signedIn`, and C-010 personal agent status after
/// authentication. Server-owned state is never confirmed optimistically: the
/// screen advances only after a validated contract response arrives.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';

/// Device metadata sent with C-003 sign-in as `deviceLabel` and `platform`.
@immutable
class SignInDeviceInfo {
  const SignInDeviceInfo({required this.deviceLabel, required this.platform});

  final String deviceLabel;
  final Platform platform;
}

/// Default platform metadata for the mobile target window.
SignInDeviceInfo defaultSignInDeviceInfo() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return const SignInDeviceInfo(
        deviceLabel: 'iOS device',
        platform: Platform.ios,
      );
    case TargetPlatform.android:
    case TargetPlatform.fuchsia:
    case TargetPlatform.linux:
    case TargetPlatform.macOS:
    case TargetPlatform.windows:
      return const SignInDeviceInfo(
        deviceLabel: 'Android device',
        platform: Platform.android,
      );
  }
}

/// Which Screen 1 surface currently owns the body.
enum SignInStage {
  credentials,
  mfaChallenge,
  legalReacceptance,
  reactivationNotice,
  provisioningStatus,
  authenticated,
}

/// Owner-readable failure categories rendered with feature-local copy.
enum SignInIssueKind {
  invalidCredentials,
  invalidEmail,
  emailNotFound,
  tooManyRequests,
  network,
  serviceUnavailable,
  unexpectedResponse,
  identityUnavailable,
  incompleteVerificationCode,
  invalidVerificationCode,
  legalAcceptanceFailed,
  legalAcceptanceConflict,
  reactivationFailed,
  provisioningFailed,
  generic,
}

/// One failure surfaced inline, with optional server retry-after seconds.
@immutable
class SignInIssue {
  const SignInIssue(this.kind, {this.retryAfterSeconds});

  final SignInIssueKind kind;
  final int? retryAfterSeconds;
}

/// Outcome passed to the screen after C-003/C-004 and C-010 complete.
@immutable
class SignInOutcome {
  const SignInOutcome({required this.personalAgent, required this.reactivated});

  final PersonalAgent personalAgent;
  final bool reactivated;
}

/// State machine for Screen 1 `/sign-in`.
class SignInController extends ChangeNotifier {
  SignInController({
    required this.authGateway,
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    SignInDeviceInfo? deviceInfo,
  }) : _deviceInfo = deviceInfo ?? defaultSignInDeviceInfo() {
    final ConnectivityMonitor? monitor = connectivityMonitor;
    if (monitor != null) {
      _offline = monitor.current == ConnectionStatus.offline;
      _connectivitySubscription = monitor.changes.listen(
        _onConnectivityChange,
      );
    }
  }

  final AuthGateway authGateway;
  final CoreServiceClient coreClient;
  final SignInDeviceInfo _deviceInfo;
  StreamSubscription<ConnectionStatus>? _connectivitySubscription;

  bool _disposed = false;
  bool _offline = false;
  SignInStage _stage = SignInStage.credentials;
  bool _submitting = false;
  SignInIssue? _credentialsIssue;
  String? _mfaChallengeId;
  String? _mfaEmail;
  SignInIssue? _mfaIssue;
  List<LegalDocument> _pendingLegalDocuments = const <LegalDocument>[];
  String? _reacceptanceToken;
  LegalDocument? _legalAcceptingDocument;
  LegalDocument? _legalRetryDocument;
  SignInIssue? _legalIssue;
  String? _reactivationToken;
  SignInIssue? _reactivationIssue;
  PersonalAgent? _personalAgent;
  bool _provisioningPending = false;
  SignInIssue? _provisioningIssue;
  bool _pendingReactivated = false;
  SignInOutcome? _outcome;

  SignInStage get stage => _stage;
  bool get submitting => _submitting;
  bool get isOffline => _offline;
  SignInIssue? get credentialsIssue => _credentialsIssue;
  String? get mfaChallengeId => _mfaChallengeId;
  String? get mfaEmail => _mfaEmail;
  SignInIssue? get mfaIssue => _mfaIssue;
  List<LegalDocument> get pendingLegalDocuments => _pendingLegalDocuments;
  String? get reacceptanceToken => _reacceptanceToken;
  LegalDocument? get legalAcceptingDocument => _legalAcceptingDocument;
  LegalDocument? get legalRetryDocument => _legalRetryDocument;
  SignInIssue? get legalIssue => _legalIssue;
  String? get reactivationToken => _reactivationToken;
  SignInIssue? get reactivationIssue => _reactivationIssue;
  PersonalAgent? get personalAgent => _personalAgent;
  bool get provisioningPending => _provisioningPending;
  SignInIssue? get provisioningIssue => _provisioningIssue;
  SignInOutcome? get outcome => _outcome;

  /// Whether the credential form may submit right now.
  bool get canSubmitCredentials =>
      !_submitting && !_offline && _stage == SignInStage.credentials;

  /// Whether an MFA code may be verified right now.
  bool get canVerifyMfa => !_submitting && !_offline;

  /// Whether legal acceptance may be submitted right now.
  bool get canAcceptLegal => !_submitting && !_offline;

  /// Whether reactivation may be submitted right now.
  bool get canReactivate => !_submitting && !_offline;

  /// Whether provisioning retry may be submitted right now.
  bool get canRetryProvisioning => !_submitting && !_offline;

  /// Signs in with Authentication Service credentials, then continues through
  /// Core Service C-003 (`FEAT-012`, `FEAT-014`).
  Future<void> submitCredentials({
    required String email,
    required String password,
  }) async {
    if (_disposed || !canSubmitCredentials) {
      return;
    }
    final String normalizedEmail = email.trim();
    _submitting = true;
    _credentialsIssue = null;
    _notify();
    try {
      final AuthIdentity identity = await authGateway.signInWithCredential(
        email: normalizedEmail,
        password: password,
      );
      if (_disposed) {
        return;
      }
      _mfaEmail = identity.email.isEmpty ? normalizedEmail : identity.email;
      final String assertion = await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signIn,
      );
      if (_disposed) {
        return;
      }
      final SignInResult result = await coreClient.signIn(
        SignInRequest(
          identityAssertion: assertion,
          deviceLabel: _deviceInfo.deviceLabel,
          platform: _deviceInfo.platform,
        ),
      );
      if (_disposed) {
        return;
      }
      await _applySignInResult(result, reactivated: false);
    } on AuthGatewayException catch (error) {
      _failCredentials(_mapAuthException(error));
    } on CoreApiException catch (error) {
      _failCredentials(_mapInitialCoreException(error));
    } on CoreTransportException {
      _failCredentials(const SignInIssue(SignInIssueKind.network));
    } on CoreProtocolException {
      _failCredentials(const SignInIssue(SignInIssueKind.unexpectedResponse));
    } catch (_) {
      _failCredentials(const SignInIssue(SignInIssueKind.generic));
    }
  }

  /// Verifies the second-factor email code through C-004.
  Future<void> verifyMfaCode(String code) async {
    if (_disposed || !canVerifyMfa) {
      return;
    }
    final String? challengeId = _mfaChallengeId;
    if (_stage != SignInStage.mfaChallenge || challengeId == null) {
      return;
    }
    final String normalized = code.trim();
    if (normalized.length != 6 || int.tryParse(normalized) == null) {
      _mfaIssue = const SignInIssue(
        SignInIssueKind.incompleteVerificationCode,
      );
      _notify();
      return;
    }
    _submitting = true;
    _mfaIssue = null;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.mfa,
      );
      if (_disposed) {
        return;
      }
      final SignInResult result = await coreClient.continueSignIn(
        MfaSignInContinuation(mfaChallengeId: challengeId, code: normalized),
      );
      if (_disposed) {
        return;
      }
      await _applySignInResult(result, reactivated: false);
    } on AuthGatewayException catch (error) {
      _failMfa(_mapContinuationAuthException(error));
    } on CoreApiException catch (error) {
      _failMfa(_mapMfaCoreException(error));
    } on CoreTransportException {
      _failMfa(const SignInIssue(SignInIssueKind.network));
    } on CoreProtocolException {
      _failMfa(const SignInIssue(SignInIssueKind.unexpectedResponse));
    } catch (_) {
      _failMfa(const SignInIssue(SignInIssueKind.generic));
    }
  }

  /// Records legal re-acceptance through C-004 for one pending document.
  Future<void> acceptLegalDocument(LegalDocument document) async {
    if (_disposed || !canAcceptLegal) {
      return;
    }
    final String? token = _reacceptanceToken;
    if (_stage != SignInStage.legalReacceptance || token == null) {
      return;
    }
    _submitting = true;
    _legalIssue = null;
    _legalRetryDocument = document;
    _legalAcceptingDocument = document;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.legalReacceptance,
      );
      if (_disposed) {
        return;
      }
      final SignInResult result = await coreClient.continueSignIn(
        LegalReacceptanceSignInContinuation(
          reacceptanceToken: token,
          documentType: document.documentType,
          documentVersion: document.version,
        ),
      );
      if (_disposed) {
        return;
      }
      _legalAcceptingDocument = null;
      await _applySignInResult(result, reactivated: false);
    } on AuthGatewayException catch (error) {
      _legalAcceptingDocument = null;
      _failLegal(_mapContinuationAuthException(error));
    } on CoreApiException catch (error) {
      _legalAcceptingDocument = null;
      if (error.isConflict) {
        await _refreshPendingLegalDocuments();
        if (_disposed) {
          return;
        }
      }
      _failLegal(_mapLegalCoreException(error));
    } on CoreTransportException {
      _legalAcceptingDocument = null;
      _failLegal(const SignInIssue(SignInIssueKind.network));
    } on CoreProtocolException {
      _legalAcceptingDocument = null;
      _failLegal(const SignInIssue(SignInIssueKind.unexpectedResponse));
    } catch (_) {
      _legalAcceptingDocument = null;
      _failLegal(const SignInIssue(SignInIssueKind.legalAcceptanceFailed));
    }
  }

  /// Retries the last legal acceptance that failed, staying paused.
  Future<void> retryLegalAcceptance() async {
    final LegalDocument? document = _legalRetryDocument;
    if (document == null) {
      return;
    }
    await acceptLegalDocument(document);
  }

  /// Reactivates a deactivated account through C-004 (`FEAT-014`).
  Future<void> reactivateAccount() async {
    if (_disposed || !canReactivate) {
      return;
    }
    final String? token = _reactivationToken;
    if (_stage != SignInStage.reactivationNotice || token == null) {
      return;
    }
    _submitting = true;
    _reactivationIssue = null;
    _notify();
    try {
      await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.reactivation,
      );
      if (_disposed) {
        return;
      }
      final SignInResult result = await coreClient.continueSignIn(
        ReactivationSignInContinuation(reactivationToken: token),
      );
      if (_disposed) {
        return;
      }
      await _applySignInResult(result, reactivated: true);
    } on AuthGatewayException catch (error) {
      _failReactivation(_mapContinuationAuthException(error));
    } on CoreApiException catch (error) {
      _failReactivation(_mapReactivationCoreException(error));
    } on CoreTransportException {
      _failReactivation(const SignInIssue(SignInIssueKind.network));
    } on CoreProtocolException {
      _failReactivation(const SignInIssue(SignInIssueKind.unexpectedResponse));
    } catch (_) {
      _failReactivation(
        const SignInIssue(SignInIssueKind.reactivationFailed),
      );
    }
  }

  /// Retries idempotent C-010 personal agent provisioning without creating a
  /// duplicate personal agent (`FEAT-001`).
  Future<void> retryProvisioning() async {
    if (_disposed || !canRetryProvisioning) {
      return;
    }
    if (_stage != SignInStage.provisioningStatus) {
      return;
    }
    _submitting = true;
    _provisioningIssue = null;
    _notify();
    await _provisionThenFinish();
  }

  /// Clears the credential error while the owner edits their details.
  void clearCredentialIssue() {
    if (_credentialsIssue == null) {
      return;
    }
    _credentialsIssue = null;
    _notify();
  }

  /// Clears the MFA error while the owner edits the code.
  void clearMfaIssue() {
    if (_mfaIssue == null) {
      return;
    }
    _mfaIssue = null;
    _notify();
  }

  Future<void> _applySignInResult(
    SignInResult result, {
    required bool reactivated,
  }) async {
    switch (result.status) {
      case SignInStatus.signedIn:
        // CoreServiceClient established the C-006 session on this response.
        await _completeSignedIn(result, reactivated: reactivated);
      case SignInStatus.mfaRequired:
        _stage = SignInStage.mfaChallenge;
        _mfaChallengeId = result.mfaChallengeId;
        _mfaIssue = null;
        _pendingLegalDocuments = const <LegalDocument>[];
        _reacceptanceToken = null;
        _legalAcceptingDocument = null;
        _legalRetryDocument = null;
        _legalIssue = null;
        _reactivationToken = null;
        _reactivationIssue = null;
        _submitting = false;
        _notify();
      case SignInStatus.legalReacceptanceRequired:
        _stage = SignInStage.legalReacceptance;
        _pendingLegalDocuments = List<LegalDocument>.unmodifiable(
          result.pendingLegalDocuments ?? const <LegalDocument>[],
        );
        _reacceptanceToken = result.reacceptanceToken;
        _legalAcceptingDocument = null;
        _legalRetryDocument = null;
        _legalIssue = null;
        _mfaChallengeId = null;
        _mfaIssue = null;
        _reactivationToken = null;
        _reactivationIssue = null;
        _submitting = false;
        _notify();
      case SignInStatus.reactivationRequired:
        _stage = SignInStage.reactivationNotice;
        _reactivationToken = result.reactivationToken;
        _reactivationIssue = null;
        _mfaChallengeId = null;
        _mfaIssue = null;
        _pendingLegalDocuments = const <LegalDocument>[];
        _reacceptanceToken = null;
        _legalAcceptingDocument = null;
        _legalRetryDocument = null;
        _legalIssue = null;
        _submitting = false;
        _notify();
    }
  }

  Future<void> _completeSignedIn(
    SignInResult result, {
    required bool reactivated,
  }) async {
    _pendingReactivated = reactivated;
    _mfaChallengeId = null;
    _mfaIssue = null;
    _pendingLegalDocuments = const <LegalDocument>[];
    _reacceptanceToken = null;
    _legalAcceptingDocument = null;
    _legalRetryDocument = null;
    _legalIssue = null;
    _reactivationToken = null;
    _reactivationIssue = null;
    final PersonalAgent? existing = result.personalAgent;
    if (existing != null) {
      _finish(existing);
      return;
    }
    _stage = SignInStage.provisioningStatus;
    _provisioningPending = true;
    _provisioningIssue = null;
    _submitting = true;
    _notify();
    await _provisionThenFinish();
  }

  Future<void> _provisionThenFinish() async {
    try {
      final PersonalAgent agent = await _ensurePersonalAgent();
      if (_disposed) {
        return;
      }
      _finish(agent);
    } on CoreApiException catch (error) {
      _failProvisioning(_mapProvisioningCoreException(error));
    } on CoreTransportException {
      _failProvisioning(const SignInIssue(SignInIssueKind.network));
    } on CoreProtocolException {
      _failProvisioning(const SignInIssue(SignInIssueKind.unexpectedResponse));
    } catch (_) {
      _failProvisioning(const SignInIssue(SignInIssueKind.provisioningFailed));
    }
  }

  /// Reads the owner's single personal agent (C-010 GET); only when it does not
  /// exist yet calls the idempotent C-010 POST so retries never duplicate it.
  Future<PersonalAgent> _ensurePersonalAgent() async {
    try {
      return await coreClient.getPersonalAgent();
    } on CoreApiException catch (error) {
      if (!error.isNotFound) {
        rethrow;
      }
    }
    return coreClient.provisionPersonalAgent();
  }

  Future<void> _refreshPendingLegalDocuments() async {
    final Set<LegalDocumentType> pendingTypes = _pendingLegalDocuments
        .map((LegalDocument document) => document.documentType)
        .toSet();
    if (pendingTypes.isEmpty) {
      return;
    }
    try {
      final List<LegalDocument> latest = await coreClient
          .listLegalDocuments();
      if (_disposed) {
        return;
      }
      final List<LegalDocument> refreshed = latest
          .where(
            (LegalDocument document) =>
                pendingTypes.contains(document.documentType),
          )
          .toList(growable: false);
      if (refreshed.isNotEmpty) {
        _pendingLegalDocuments = List<LegalDocument>.unmodifiable(refreshed);
      }
      final LegalDocument? attempted = _legalRetryDocument;
      if (attempted != null) {
        for (final LegalDocument document in refreshed) {
          if (document.documentType == attempted.documentType) {
            _legalRetryDocument = document;
            break;
          }
        }
      }
    } catch (_) {
      // Keep the current pending documents; the conflict issue still retries.
    }
  }

  void _finish(PersonalAgent agent) {
    _personalAgent = agent;
    _provisioningPending = false;
    _provisioningIssue = null;
    _submitting = false;
    _stage = SignInStage.authenticated;
    _outcome = SignInOutcome(
      personalAgent: agent,
      reactivated: _pendingReactivated,
    );
    _notify();
  }

  void _failCredentials(SignInIssue issue) {
    _submitting = false;
    _stage = SignInStage.credentials;
    _credentialsIssue = issue;
    _notify();
  }

  void _failMfa(SignInIssue issue) {
    _submitting = false;
    _stage = SignInStage.mfaChallenge;
    _mfaIssue = issue;
    _notify();
  }

  void _failLegal(SignInIssue issue) {
    _submitting = false;
    _stage = SignInStage.legalReacceptance;
    _legalIssue = issue;
    _notify();
  }

  void _failReactivation(SignInIssue issue) {
    _submitting = false;
    _stage = SignInStage.reactivationNotice;
    _reactivationIssue = issue;
    _notify();
  }

  void _failProvisioning(SignInIssue issue) {
    _submitting = false;
    _stage = SignInStage.provisioningStatus;
    _provisioningPending = true;
    _provisioningIssue = issue;
    _notify();
  }

  SignInIssue _mapAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.invalidCredentials:
        return const SignInIssue(SignInIssueKind.invalidCredentials);
      case AuthGatewayErrorCode.invalidEmail:
        return const SignInIssue(SignInIssueKind.invalidEmail);
      case AuthGatewayErrorCode.tooManyRequests:
        return SignInIssue(
          SignInIssueKind.tooManyRequests,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.network:
        return const SignInIssue(SignInIssueKind.network);
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.recentLoginRequired:
        return const SignInIssue(SignInIssueKind.identityUnavailable);
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.expiredActionCode:
      case AuthGatewayErrorCode.unknown:
        return const SignInIssue(SignInIssueKind.generic);
    }
  }

  SignInIssue _mapContinuationAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.tooManyRequests:
        return SignInIssue(
          SignInIssueKind.tooManyRequests,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.network:
        return const SignInIssue(SignInIssueKind.network);
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.recentLoginRequired:
        return const SignInIssue(SignInIssueKind.identityUnavailable);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.expiredActionCode:
      case AuthGatewayErrorCode.unknown:
        return const SignInIssue(SignInIssueKind.generic);
    }
  }

  SignInIssue _mapInitialCoreException(CoreApiException error) {
    if (error.isNotFound) {
      return const SignInIssue(SignInIssueKind.emailNotFound);
    }
    if (error.isThrottled) {
      return SignInIssue(
        SignInIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnauthorized) {
      return const SignInIssue(SignInIssueKind.identityUnavailable);
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignInIssue(SignInIssueKind.serviceUnavailable);
    }
    return const SignInIssue(SignInIssueKind.generic);
  }

  SignInIssue _mapMfaCoreException(CoreApiException error) {
    if (error.statusCode == 400 || error.isUnauthorized) {
      return const SignInIssue(SignInIssueKind.invalidVerificationCode);
    }
    if (error.isThrottled) {
      return SignInIssue(
        SignInIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignInIssue(SignInIssueKind.serviceUnavailable);
    }
    return const SignInIssue(SignInIssueKind.generic);
  }

  SignInIssue _mapLegalCoreException(CoreApiException error) {
    if (error.isConflict) {
      return const SignInIssue(SignInIssueKind.legalAcceptanceConflict);
    }
    if (error.isThrottled) {
      return SignInIssue(
        SignInIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignInIssue(SignInIssueKind.serviceUnavailable);
    }
    if (error.isUnauthorized) {
      return const SignInIssue(SignInIssueKind.identityUnavailable);
    }
    return const SignInIssue(SignInIssueKind.legalAcceptanceFailed);
  }

  SignInIssue _mapReactivationCoreException(CoreApiException error) {
    if (error.isThrottled) {
      return SignInIssue(
        SignInIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignInIssue(SignInIssueKind.serviceUnavailable);
    }
    if (error.isUnauthorized) {
      return const SignInIssue(SignInIssueKind.identityUnavailable);
    }
    return const SignInIssue(SignInIssueKind.reactivationFailed);
  }

  SignInIssue _mapProvisioningCoreException(CoreApiException error) {
    if (error.isThrottled) {
      return SignInIssue(
        SignInIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignInIssue(SignInIssueKind.serviceUnavailable);
    }
    if (error.isUnauthorized) {
      return const SignInIssue(SignInIssueKind.identityUnavailable);
    }
    return const SignInIssue(SignInIssueKind.provisioningFailed);
  }

  void _onConnectivityChange(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_offline == offline) {
      return;
    }
    _offline = offline;
    _notify();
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
    super.dispose();
  }
}
