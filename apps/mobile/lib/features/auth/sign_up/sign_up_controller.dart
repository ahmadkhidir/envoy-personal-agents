/// Screen 10 `/sign-up` state and account-creation flow
/// (`docs/Envoy/screens/10-sign-up.md`; `FEAT-012`, `FEAT-001`;
/// `C-002`, `C-007`, `C-010`; `docs/Envoy/user-flow/01-prepare-personal-agent.md`).
///
/// The controller owns the Screen 10 state machine: local validation, the
/// provider-neutral Authentication Service identity and verification flow
/// through [AuthGateway], current legal documents read through C-007, the C-002
/// account creation with the verified identity assertion, and idempotent C-010
/// personal agent provisioning with retry. Server-owned state is never
/// confirmed optimistically and retries never create a duplicate account or
/// personal agent.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../theme/theme.dart';

/// Device metadata sent with C-002 sign-up as `deviceLabel` and `platform`.
@immutable
class SignUpDeviceInfo {
  const SignUpDeviceInfo({required this.deviceLabel, required this.platform});

  final String deviceLabel;
  final Platform platform;
}

/// Default platform metadata for the mobile target window.
SignUpDeviceInfo defaultSignUpDeviceInfo() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return const SignUpDeviceInfo(
        deviceLabel: 'iOS device',
        platform: Platform.ios,
      );
    case TargetPlatform.android:
    case TargetPlatform.fuchsia:
    case TargetPlatform.linux:
    case TargetPlatform.macOS:
    case TargetPlatform.windows:
      return const SignUpDeviceInfo(
        deviceLabel: 'Android device',
        platform: Platform.android,
      );
  }
}

/// Which Screen 10 surface currently owns the body.
enum SignUpStage {
  /// The sign-up form collects identity, age, and legal confirmations and runs
  /// email verification.
  form,

  /// C-002 account creation is in flight.
  creatingAccount,

  /// The account exists and C-010 personal agent provisioning is pending,
  /// working, or waiting for retry.
  provisioning,

  /// The account and its single personal agent are ready.
  completed,
}

/// Local text validation issue for one sign-up field.
enum SignUpTextIssue { required, invalid, tooLong }

/// Owner-readable failure categories rendered with feature-local copy.
enum SignUpIssueKind {
  invalidEmail,
  weakPassword,
  credentialRejected,
  duplicateAccount,
  tooManyRequests,
  network,
  serviceUnavailable,
  unexpectedResponse,
  identityUnavailable,
  permissionDenied,
  verificationFailed,
  accountCreationFailed,
  provisioningFailed,
  generic,
}

/// One failure surfaced inline, with optional server retry-after seconds.
@immutable
class SignUpIssue {
  const SignUpIssue(this.kind, {this.retryAfterSeconds});

  final SignUpIssueKind kind;
  final int? retryAfterSeconds;
}

/// Text values collected by the sign-up form.
@immutable
class SignUpFormValues {
  const SignUpFormValues({
    required this.email,
    required this.credential,
    required this.displayName,
    required this.locale,
  });

  final String email;
  final String credential;
  final String displayName;
  final String locale;
}

/// Result of validating the sign-up form before any service call.
@immutable
class SignUpValidation {
  const SignUpValidation({
    this.emailIssue,
    this.credentialIssue,
    this.displayNameIssue,
    this.localeIssue,
    this.ageMissing = false,
    this.missingLegal = const <LegalDocumentType>{},
    this.legalDocumentsUnavailable = false,
  });

  final SignUpTextIssue? emailIssue;
  final SignUpTextIssue? credentialIssue;
  final SignUpTextIssue? displayNameIssue;
  final SignUpTextIssue? localeIssue;
  final bool ageMissing;
  final Set<LegalDocumentType> missingLegal;
  final bool legalDocumentsUnavailable;

  /// Whether anything blocks a C-002 submission.
  bool get hasErrors =>
      emailIssue != null ||
      credentialIssue != null ||
      displayNameIssue != null ||
      localeIssue != null ||
      ageMissing ||
      missingLegal.isNotEmpty ||
      legalDocumentsUnavailable;

  /// Clears text-field issues when the visitor edits a field.
  SignUpValidation withoutTextIssues() {
    if (emailIssue == null &&
        credentialIssue == null &&
        displayNameIssue == null &&
        localeIssue == null) {
      return this;
    }
    return SignUpValidation(
      ageMissing: ageMissing,
      missingLegal: missingLegal,
      legalDocumentsUnavailable: legalDocumentsUnavailable,
    );
  }

  /// Clears the age-confirmation issue once the visitor answers.
  SignUpValidation withoutAgeMissing() {
    if (!ageMissing) {
      return this;
    }
    return SignUpValidation(
      emailIssue: emailIssue,
      credentialIssue: credentialIssue,
      displayNameIssue: displayNameIssue,
      localeIssue: localeIssue,
      missingLegal: missingLegal,
      legalDocumentsUnavailable: legalDocumentsUnavailable,
    );
  }

  /// Clears one legal-confirmation issue when that document is accepted.
  SignUpValidation withoutLegalMissing(LegalDocumentType type) {
    if (!missingLegal.contains(type)) {
      return this;
    }
    return SignUpValidation(
      emailIssue: emailIssue,
      credentialIssue: credentialIssue,
      displayNameIssue: displayNameIssue,
      localeIssue: localeIssue,
      ageMissing: ageMissing,
      missingLegal: Set<LegalDocumentType>.unmodifiable(
        missingLegal.where((LegalDocumentType value) => value != type),
      ),
      legalDocumentsUnavailable: legalDocumentsUnavailable,
    );
  }
}

/// Pure sign-up validation shared by the controller and logic tests.
abstract final class SignUpValidator {
  /// Required legal document types in C-002 submission order.
  static const List<LegalDocumentType> requiredLegalDocuments =
      LegalDocumentType.values;

  static final RegExp _localeTagPattern = RegExp(
    r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$',
  );

  /// Validates the entered text, age confirmation, and legal acceptances.
  static SignUpValidation validate({
    required SignUpFormValues values,
    required bool? ageConfirmed,
    required Set<LegalDocumentType> acceptedLegal,
    required bool legalDocumentsReady,
  }) {
    final String email = values.email.trim();
    final String credential = values.credential;
    final String displayName = values.displayName.trim();
    final String locale = values.locale.trim();

    final SignUpTextIssue? emailIssue = email.isEmpty
        ? SignUpTextIssue.required
        : !contractEmailPattern.hasMatch(email)
        ? SignUpTextIssue.invalid
        : null;
    final SignUpTextIssue? credentialIssue = credential.isEmpty
        ? SignUpTextIssue.required
        : null;
    final SignUpTextIssue? displayNameIssue = displayName.isEmpty
        ? SignUpTextIssue.required
        : displayName.length > 100
        ? SignUpTextIssue.tooLong
        : null;
    final SignUpTextIssue? localeIssue = locale.isEmpty
        ? SignUpTextIssue.required
        : locale.length > 20 || !_localeTagPattern.hasMatch(locale)
        ? SignUpTextIssue.invalid
        : null;

    final Set<LegalDocumentType> missingLegal = legalDocumentsReady
        ? Set<LegalDocumentType>.unmodifiable(
            requiredLegalDocuments.where(
              (LegalDocumentType type) => !acceptedLegal.contains(type),
            ),
          )
        : const <LegalDocumentType>{};

    return SignUpValidation(
      emailIssue: emailIssue,
      credentialIssue: credentialIssue,
      displayNameIssue: displayNameIssue,
      localeIssue: localeIssue,
      ageMissing: ageConfirmed == null,
      missingLegal: missingLegal,
      legalDocumentsUnavailable: !legalDocumentsReady,
    );
  }
}

/// Outcome passed to the screen after account creation and C-010 provisioning.
@immutable
class SignUpOutcome {
  const SignUpOutcome({required this.account, required this.personalAgent});

  final AccountView account;
  final PersonalAgent personalAgent;
}

/// State machine for Screen 10 `/sign-up`.
class SignUpController extends ChangeNotifier {
  SignUpController({
    required this.authGateway,
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    SignUpDeviceInfo? deviceInfo,
    this.resendCooldownSeconds = 30,
    Duration? cooldownTick,
  }) : _deviceInfo = deviceInfo ?? defaultSignUpDeviceInfo(),
       // One-second countdown derived from the motion token scale so no raw
       // duration literal lives outside lib/theme.
       _cooldownTick = cooldownTick ?? EnvoyMotion.mobile.standard * 5 {
    if (connectivityMonitor != null) {
      _offline = connectivityMonitor.current == ConnectionStatus.offline;
      _connectivitySubscription = connectivityMonitor.changes.listen(
        _onConnectivityChange,
      );
    }
    _identitySubscription = authGateway.identityChanges.listen(
      _onIdentityChanged,
    );
  }

  final AuthGateway authGateway;
  final CoreServiceClient coreClient;
  final SignUpDeviceInfo _deviceInfo;
  final int resendCooldownSeconds;
  final Duration _cooldownTick;
  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  StreamSubscription<AuthIdentity?>? _identitySubscription;

  bool _disposed = false;
  bool _offline = false;
  SignUpStage _stage = SignUpStage.form;

  SignUpValidation? _validation;
  bool? _ageChoice;
  final Set<LegalDocumentType> _acceptedLegal = <LegalDocumentType>{};
  final Map<LegalDocumentType, LegalDocument> _legalDocuments =
      <LegalDocumentType, LegalDocument>{};
  bool _legalDocsLoading = false;
  bool _legalDocsError = false;
  bool _legalDocsOffline = false;
  bool _legalDocsReady = false;

  bool _identityCreated = false;
  String? _identityEmail;
  bool _emailVerified = false;
  bool _sendingVerification = false;
  bool _initialVerificationSent = false;
  bool _verificationSent = false;
  bool _verificationCheckedUnverified = false;
  bool _checkingVerification = false;
  bool _resendingVerification = false;
  int _resendRemaining = 0;
  Timer? _resendTimer;
  SignUpIssue? _credentialIssue;
  SignUpIssue? _verificationIssue;
  SignUpIssue? _resendIssue;

  bool _creatingAccount = false;
  bool _accountCreated = false;
  AccountView? _account;
  bool _provisioningPending = false;
  bool _provisioningAgent = false;
  SignUpIssue? _accountIssue;
  SignUpIssue? _provisioningIssue;
  PersonalAgent? _personalAgent;
  SignUpOutcome? _outcome;

  SignUpStage get stage => _stage;
  bool get isOffline => _offline;
  SignUpValidation? get validation => _validation;
  bool? get ageChoice => _ageChoice;

  /// Whether the visitor explicitly confirmed they are under 18.
  bool get isUnderage => _ageChoice == false;
  Set<LegalDocumentType> get acceptedLegal =>
      Set<LegalDocumentType>.unmodifiable(_acceptedLegal);

  /// Current published legal documents loaded through C-007.
  Map<LegalDocumentType, LegalDocument> get legalDocuments =>
      Map<LegalDocumentType, LegalDocument>.unmodifiable(_legalDocuments);
  LegalDocument? legalDocumentFor(LegalDocumentType type) =>
      _legalDocuments[type];
  bool get legalDocumentsReady => _legalDocsReady;
  bool get legalDocumentsLoading => _legalDocsLoading;
  bool get legalDocumentsError => _legalDocsError;
  bool get legalDocumentsOffline => _legalDocsOffline;

  bool get identityCreated => _identityCreated;
  String? get identityEmail => _identityEmail;
  bool get emailVerified => _emailVerified;
  bool get sendingVerification => _sendingVerification;
  bool get initialVerificationSent => _initialVerificationSent;
  bool get verificationSent => _verificationSent;
  bool get verificationCheckedUnverified => _verificationCheckedUnverified;
  bool get checkingVerification => _checkingVerification;
  bool get resendingVerification => _resendingVerification;
  int get resendRemainingSeconds => _resendRemaining;

  /// Whether the resend cooldown is still active.
  bool get isResendThrottled => _resendRemaining > 0;
  SignUpIssue? get credentialIssue => _credentialIssue;
  SignUpIssue? get verificationIssue => _verificationIssue;
  SignUpIssue? get resendIssue => _resendIssue;

  bool get creatingAccount => _creatingAccount;
  bool get accountCreated => _accountCreated;
  bool get provisioningPending => _provisioningPending;
  bool get provisioningAgent => _provisioningAgent;
  SignUpIssue? get accountIssue => _accountIssue;
  SignUpIssue? get provisioningIssue => _provisioningIssue;
  PersonalAgent? get personalAgent => _personalAgent;
  SignUpOutcome? get outcome => _outcome;

  /// True while any request or timer-backed action is in flight.
  bool get submitting =>
      _creatingAccount ||
      _provisioningAgent ||
      _sendingVerification ||
      _resendingVerification ||
      _checkingVerification;

  /// Whether form fields accept edits (offline keeps the local draft editable).
  bool get fieldsEnabled =>
      _stage == SignUpStage.form &&
      !_creatingAccount &&
      !_sendingVerification &&
      !_resendingVerification &&
      !_checkingVerification;

  /// Provisioning status stays hidden until account creation starts.
  bool get provisioningStatusVisible =>
      _stage == SignUpStage.creatingAccount ||
      _stage == SignUpStage.provisioning ||
      _stage == SignUpStage.completed;

  bool get canSelectAge => _stage == SignUpStage.form && !_creatingAccount;

  bool get canToggleLegal =>
      _stage == SignUpStage.form &&
      !_creatingAccount &&
      !_offline &&
      _legalDocsReady;

  bool get canOpenLegalDocument =>
      _stage == SignUpStage.form && !_creatingAccount;

  /// Whether the Create account action may run right now.
  bool get canSubmit {
    if (_disposed || _stage != SignUpStage.form || _offline || isUnderage) {
      return false;
    }
    if (_creatingAccount ||
        _sendingVerification ||
        _resendingVerification ||
        _checkingVerification) {
      return false;
    }
    if (_identityCreated && !_emailVerified) {
      return false;
    }
    return true;
  }

  bool get canCheckVerification =>
      _stage == SignUpStage.form &&
      _identityCreated &&
      !_emailVerified &&
      !_offline &&
      !_sendingVerification &&
      !_resendingVerification &&
      !_checkingVerification;

  bool get canResendVerification =>
      canCheckVerification && _initialVerificationSent && _resendRemaining == 0;

  bool get canRetrySendVerification =>
      _stage == SignUpStage.form &&
      _identityCreated &&
      !_emailVerified &&
      !_initialVerificationSent &&
      !_offline &&
      !_sendingVerification &&
      !_resendingVerification &&
      !_checkingVerification;

  bool get canRetryVerification => _initialVerificationSent
      ? canCheckVerification
      : canRetrySendVerification;

  bool get canRetryProvisioning =>
      _stage == SignUpStage.provisioning &&
      _provisioningPending &&
      !_provisioningAgent &&
      !_offline;

  /// Loads the current published C-007 legal documents for acceptance.
  Future<void> loadLegalDocuments() async {
    if (_disposed || _legalDocsLoading || _legalDocsReady) {
      return;
    }
    if (_offline) {
      _legalDocsOffline = true;
      _legalDocsError = false;
      _notify();
      return;
    }
    _legalDocsLoading = true;
    _legalDocsError = false;
    _legalDocsOffline = false;
    _notify();
    try {
      final List<LegalDocument> documents = await coreClient
          .listLegalDocuments();
      if (_disposed) {
        return;
      }
      final Map<LegalDocumentType, LegalDocument> loaded =
          <LegalDocumentType, LegalDocument>{};
      for (final LegalDocument document in documents) {
        loaded[document.documentType] = document;
      }
      if (!LegalDocumentType.values.every(loaded.containsKey)) {
        _legalDocsError = true;
        return;
      }
      // A newer published version needs a fresh acceptance.
      for (final LegalDocumentType type in LegalDocumentType.values) {
        final LegalDocument? previous = _legalDocuments[type];
        final LegalDocument next = loaded[type]!;
        if (previous != null &&
            previous.version != next.version &&
            _acceptedLegal.contains(type)) {
          _acceptedLegal.remove(type);
        }
      }
      _legalDocuments
        ..clear()
        ..addAll(loaded);
      _legalDocsReady = true;
      _legalDocsError = false;
      _legalDocsOffline = false;
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _legalDocsOffline = true;
      _legalDocsError = true;
    } on CoreApiException {
      if (_disposed) {
        return;
      }
      _legalDocsError = true;
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _legalDocsError = true;
    } catch (_) {
      if (_disposed) {
        return;
      }
      _legalDocsError = true;
    } finally {
      if (!_disposed) {
        _legalDocsLoading = false;
        _notify();
      }
    }
  }

  /// Sets the visitor age confirmation; under 18 keeps creation disabled.
  void setAgeChoice(bool? value) {
    if (_disposed || !canSelectAge) {
      return;
    }
    if (_ageChoice == value) {
      return;
    }
    _ageChoice = value;
    if (value != null && _validation?.ageMissing == true) {
      _validation = _validation!.withoutAgeMissing();
    }
    _notify();
  }

  /// Records one legal document acceptance; ignored while offline or unloaded.
  void setLegalAccepted(LegalDocumentType type, bool accepted) {
    if (_disposed || !canToggleLegal) {
      return;
    }
    final bool changed = accepted
        ? _acceptedLegal.add(type)
        : _acceptedLegal.remove(type);
    if (!changed) {
      return;
    }
    if (accepted && _validation?.missingLegal.contains(type) == true) {
      _validation = _validation!.withoutLegalMissing(type);
    }
    _notify();
  }

  /// Clears field validation messages and credential errors as the visitor
  /// edits their details.
  void clearTextFeedback() {
    if (_disposed) {
      return;
    }
    bool changed = false;
    final SignUpValidation? current = _validation;
    if (current != null) {
      final SignUpValidation cleared = current.withoutTextIssues();
      if (!identical(cleared, current)) {
        _validation = cleared;
        changed = true;
      }
    }
    if (_credentialIssue != null) {
      _credentialIssue = null;
      changed = true;
    }
    if (_accountIssue != null) {
      _accountIssue = null;
      changed = true;
    }
    if (changed) {
      _notify();
    }
  }

  /// Clears the inline Authentication Service credential error.
  void clearCredentialIssue() {
    if (_disposed || _credentialIssue == null) {
      return;
    }
    _credentialIssue = null;
    _notify();
  }

  /// Validates and advances the sign-up flow from the Create account action.
  ///
  /// First call creates the Authentication Service identity and sends the
  /// verification message; once the email is verified, the same action submits
  /// the C-002 account request with the verified identity assertion.
  Future<void> submit(SignUpFormValues rawValues) async {
    if (_disposed || _stage != SignUpStage.form || _offline) {
      return;
    }
    if (_creatingAccount ||
        _sendingVerification ||
        _resendingVerification ||
        _checkingVerification) {
      return;
    }
    final SignUpFormValues values = SignUpFormValues(
      email: rawValues.email.trim(),
      credential: rawValues.credential,
      displayName: rawValues.displayName.trim(),
      locale: rawValues.locale.trim(),
    );
    final SignUpValidation validation = SignUpValidator.validate(
      values: values,
      ageConfirmed: _ageChoice,
      acceptedLegal: _acceptedLegal,
      legalDocumentsReady: _legalDocsReady,
    );
    _validation = validation;
    if (isUnderage || validation.hasErrors) {
      _notify();
      return;
    }
    if (_identityCreated) {
      if (!_emailVerified) {
        _notify();
        return;
      }
      await _createAccount(values);
      return;
    }
    await _createIdentityAndSendVerification(values);
  }

  /// Retries the first verification email after a send failure.
  Future<void> retrySendVerification() async {
    if (_disposed || !canRetrySendVerification) {
      return;
    }
    _sendingVerification = true;
    _verificationIssue = null;
    _notify();
    await _sendInitialVerification();
  }

  /// Refreshes the provider identity to detect the opened verification link.
  Future<void> refreshVerification() async {
    if (_disposed || !canCheckVerification) {
      return;
    }
    _checkingVerification = true;
    _verificationIssue = null;
    _verificationCheckedUnverified = false;
    _notify();
    try {
      final AuthIdentity? identity = await authGateway.currentIdentity(
        refresh: true,
      );
      if (_disposed) {
        return;
      }
      _checkingVerification = false;
      if (identity != null && identity.emailVerified) {
        _markVerified();
      } else {
        _verificationCheckedUnverified = true;
        _notify();
      }
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _checkingVerification = false;
      _verificationIssue = _mapVerificationAuthException(error);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _checkingVerification = false;
      _verificationIssue = const SignUpIssue(
        SignUpIssueKind.verificationFailed,
      );
      _notify();
    }
  }

  /// Retries whichever verification step failed (send, check, or resend).
  Future<void> retryVerification() async {
    if (!_initialVerificationSent) {
      await retrySendVerification();
      return;
    }
    if (_resendIssue != null) {
      await resendVerification();
      return;
    }
    await refreshVerification();
  }

  /// Resends the Authentication Service verification message; the previous
  /// link is invalidated by the provider.
  Future<void> resendVerification() async {
    if (_disposed || !canResendVerification) {
      return;
    }
    _resendingVerification = true;
    _resendIssue = null;
    _verificationIssue = null;
    _notify();
    try {
      await authGateway.resendEmailVerificationMessage();
      if (_disposed) {
        return;
      }
      _resendingVerification = false;
      _verificationSent = true;
      _verificationCheckedUnverified = false;
      _resendIssue = null;
      _startResendCooldown(resendCooldownSeconds);
      _notify();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _resendingVerification = false;
      if (error.code == AuthGatewayErrorCode.tooManyRequests) {
        _resendIssue = null;
        _startResendCooldown(error.retryAfterSeconds ?? resendCooldownSeconds);
      } else {
        _resendIssue = _mapResendAuthException(error);
      }
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _resendingVerification = false;
      _resendIssue = const SignUpIssue(SignUpIssueKind.verificationFailed);
      _notify();
    }
  }

  /// Retries idempotent C-010 personal agent provisioning without creating a
  /// duplicate account or personal agent (`FEAT-001`).
  Future<void> retryProvisioning() async {
    if (_disposed || !canRetryProvisioning) {
      return;
    }
    _provisioningAgent = true;
    _provisioningIssue = null;
    _notify();
    await _provisionAgent();
  }

  Future<void> _createIdentityAndSendVerification(
    SignUpFormValues values,
  ) async {
    _sendingVerification = true;
    _credentialIssue = null;
    _verificationIssue = null;
    _resendIssue = null;
    _notify();
    try {
      final AuthIdentity identity = await authGateway.signUpWithCredential(
        email: values.email,
        password: values.credential,
      );
      if (_disposed) {
        return;
      }
      _identityCreated = true;
      final String identityEmail = identity.email.trim();
      _identityEmail = identityEmail.isEmpty ? values.email : identityEmail;
      _emailVerified = identity.emailVerified;
      if (_emailVerified) {
        _sendingVerification = false;
        _markVerified(notify: false);
        _notify();
        return;
      }
      await _sendInitialVerification();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _sendingVerification = false;
      _credentialIssue = _mapSignUpAuthException(error);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _sendingVerification = false;
      _credentialIssue = const SignUpIssue(SignUpIssueKind.generic);
      _notify();
    }
  }

  Future<void> _sendInitialVerification() async {
    try {
      await authGateway.sendEmailVerificationMessage();
      if (_disposed) {
        return;
      }
      _sendingVerification = false;
      _initialVerificationSent = true;
      _verificationSent = true;
      _verificationIssue = null;
      _verificationCheckedUnverified = false;
      _startResendCooldown(resendCooldownSeconds);
      _notify();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _sendingVerification = false;
      _verificationIssue = _mapVerificationAuthException(error);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _sendingVerification = false;
      _verificationIssue = const SignUpIssue(
        SignUpIssueKind.verificationFailed,
      );
      _notify();
    }
  }

  Future<void> _createAccount(SignUpFormValues values) async {
    _creatingAccount = true;
    _stage = SignUpStage.creatingAccount;
    _accountIssue = null;
    _validation = null;
    _credentialIssue = null;
    _notify();
    try {
      final String assertion = await authGateway.retrieveIdentityAssertion(
        stage: AuthContinuationStage.signUp,
      );
      if (_disposed) {
        return;
      }
      final List<LegalAcceptanceSubmission> acceptances =
          <LegalAcceptanceSubmission>[
            for (final LegalDocumentType type
                in SignUpValidator.requiredLegalDocuments)
              LegalAcceptanceSubmission(
                documentType: type,
                documentVersion: _legalDocuments[type]!.version,
              ),
          ];
      final SignUpResult result = await coreClient.createAccount(
        AccountSignUpRequest(
          identityAssertion: assertion,
          displayName: values.displayName,
          locale: values.locale,
          ageConfirmed: _ageChoice == true,
          legalAcceptances: acceptances,
          deviceLabel: _deviceInfo.deviceLabel,
          platform: _deviceInfo.platform,
        ),
      );
      if (_disposed) {
        return;
      }
      _account = result.account;
      _accountCreated = true;
      _creatingAccount = false;
      final PersonalAgent? agent = result.personalAgent;
      if (agent != null) {
        _finishProvisioning(agent);
        return;
      }
      _stage = SignUpStage.provisioning;
      _provisioningPending = true;
      _provisioningAgent = true;
      _provisioningIssue = null;
      _notify();
      await _provisionAgent();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _creatingAccount = false;
      _stage = SignUpStage.form;
      _accountIssue = _mapAssertionAuthException(error);
      _notify();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _creatingAccount = false;
      _stage = SignUpStage.form;
      _accountIssue = _mapAccountCoreException(error);
      _notify();
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _creatingAccount = false;
      _stage = SignUpStage.form;
      _accountIssue = const SignUpIssue(SignUpIssueKind.network);
      _notify();
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _creatingAccount = false;
      _stage = SignUpStage.form;
      _accountIssue = const SignUpIssue(SignUpIssueKind.unexpectedResponse);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _creatingAccount = false;
      _stage = SignUpStage.form;
      _accountIssue = const SignUpIssue(SignUpIssueKind.accountCreationFailed);
      _notify();
    }
  }

  Future<void> _provisionAgent() async {
    try {
      final PersonalAgent agent = await _ensurePersonalAgent();
      if (_disposed) {
        return;
      }
      _finishProvisioning(agent);
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _failProvisioning(_mapProvisioningCoreException(error));
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _failProvisioning(const SignUpIssue(SignUpIssueKind.network));
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _failProvisioning(const SignUpIssue(SignUpIssueKind.unexpectedResponse));
    } catch (_) {
      if (_disposed) {
        return;
      }
      _failProvisioning(const SignUpIssue(SignUpIssueKind.provisioningFailed));
    }
  }

  /// Reads the owner's single personal agent (C-010 GET); only when it does not
  /// exist yet calls idempotent C-010 POST so retries never duplicate it.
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

  void _finishProvisioning(PersonalAgent agent) {
    _personalAgent = agent;
    _provisioningPending = false;
    _provisioningAgent = false;
    _provisioningIssue = null;
    _creatingAccount = false;
    _stage = SignUpStage.completed;
    _outcome = SignUpOutcome(account: _account!, personalAgent: agent);
    _notify();
  }

  void _failProvisioning(SignUpIssue issue) {
    _provisioningAgent = false;
    _provisioningPending = true;
    _stage = SignUpStage.provisioning;
    _provisioningIssue = issue;
    _notify();
  }

  void _markVerified({bool notify = true}) {
    _emailVerified = true;
    _verificationIssue = null;
    _resendIssue = null;
    _verificationCheckedUnverified = false;
    _stopResendCooldown();
    if (notify) {
      _notify();
    }
  }

  void _startResendCooldown(int seconds) {
    _resendTimer?.cancel();
    _resendTimer = null;
    if (seconds <= 0) {
      _resendRemaining = 0;
      return;
    }
    _resendRemaining = seconds;
    _resendTimer = Timer.periodic(_cooldownTick, (Timer timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_resendRemaining <= 1) {
        _resendRemaining = 0;
        timer.cancel();
        _resendTimer = null;
      } else {
        _resendRemaining -= 1;
      }
      _notify();
    });
  }

  void _stopResendCooldown() {
    _resendTimer?.cancel();
    _resendTimer = null;
    _resendRemaining = 0;
  }

  void _onIdentityChanged(AuthIdentity? identity) {
    if (_disposed || identity == null || !_identityCreated || _emailVerified) {
      return;
    }
    if (!identity.emailVerified) {
      return;
    }
    final String email = identity.email.trim();
    final String? expected = _identityEmail;
    if (email.isNotEmpty &&
        expected != null &&
        email.toLowerCase() != expected.toLowerCase()) {
      return;
    }
    _checkingVerification = false;
    _markVerified();
  }

  void _onConnectivityChange(ConnectionStatus status) {
    if (_disposed) {
      return;
    }
    final bool offline = status == ConnectionStatus.offline;
    if (_offline == offline) {
      return;
    }
    _offline = offline;
    _notify();
    if (!offline && !_legalDocsReady && !_legalDocsLoading) {
      unawaited(loadLegalDocuments());
    }
  }

  SignUpIssue _mapSignUpAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.invalidEmail:
        return const SignUpIssue(SignUpIssueKind.invalidEmail);
      case AuthGatewayErrorCode.weakPassword:
        return const SignUpIssue(SignUpIssueKind.weakPassword);
      case AuthGatewayErrorCode.emailAlreadyInUse:
        return const SignUpIssue(SignUpIssueKind.duplicateAccount);
      case AuthGatewayErrorCode.tooManyRequests:
        return SignUpIssue(
          SignUpIssueKind.tooManyRequests,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.network:
        return const SignUpIssue(SignUpIssueKind.network);
      case AuthGatewayErrorCode.invalidCredentials:
        return const SignUpIssue(SignUpIssueKind.credentialRejected);
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.expiredActionCode:
      case AuthGatewayErrorCode.unknown:
        return const SignUpIssue(SignUpIssueKind.generic);
    }
  }

  SignUpIssue _mapVerificationAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.tooManyRequests:
        return SignUpIssue(
          SignUpIssueKind.tooManyRequests,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.network:
        return const SignUpIssue(SignUpIssueKind.network);
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.expiredActionCode:
        return const SignUpIssue(SignUpIssueKind.identityUnavailable);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.unknown:
        return const SignUpIssue(SignUpIssueKind.verificationFailed);
    }
  }

  SignUpIssue _mapResendAuthException(AuthGatewayException error) {
    if (error.code == AuthGatewayErrorCode.network) {
      return const SignUpIssue(SignUpIssueKind.network);
    }
    return const SignUpIssue(SignUpIssueKind.verificationFailed);
  }

  SignUpIssue _mapAssertionAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.network:
        return const SignUpIssue(SignUpIssueKind.network);
      case AuthGatewayErrorCode.tooManyRequests:
        return SignUpIssue(
          SignUpIssueKind.tooManyRequests,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.expiredActionCode:
        return const SignUpIssue(SignUpIssueKind.identityUnavailable);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.unknown:
        return const SignUpIssue(SignUpIssueKind.accountCreationFailed);
    }
  }

  SignUpIssue _mapAccountCoreException(CoreApiException error) {
    if (error.isConflict) {
      return const SignUpIssue(SignUpIssueKind.duplicateAccount);
    }
    if (error.isThrottled) {
      return SignUpIssue(
        SignUpIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnauthorized) {
      return const SignUpIssue(SignUpIssueKind.identityUnavailable);
    }
    if (error.isForbidden) {
      return const SignUpIssue(SignUpIssueKind.permissionDenied);
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignUpIssue(SignUpIssueKind.serviceUnavailable);
    }
    return const SignUpIssue(SignUpIssueKind.accountCreationFailed);
  }

  SignUpIssue _mapProvisioningCoreException(CoreApiException error) {
    if (error.isThrottled) {
      return SignUpIssue(
        SignUpIssueKind.tooManyRequests,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnauthorized) {
      return const SignUpIssue(SignUpIssueKind.identityUnavailable);
    }
    if (error.isForbidden) {
      return const SignUpIssue(SignUpIssueKind.permissionDenied);
    }
    if (error.isServerError || error.statusCode == 408) {
      return const SignUpIssue(SignUpIssueKind.serviceUnavailable);
    }
    return const SignUpIssue(SignUpIssueKind.provisioningFailed);
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _resendTimer?.cancel();
    _resendTimer = null;
    _connectivitySubscription?.cancel();
    _identitySubscription?.cancel();
    super.dispose();
  }
}
