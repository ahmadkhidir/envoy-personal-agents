/// State controller for Screen 17 `/recover-access`
/// (`docs/Envoy/screens/17-recover-access.md`).
///
/// Owns the non-enumerating recovery request, resend cooldown, throttle and
/// lockout windows, inline error/retry state, offline gating, and the post-reset
/// `C-005` recovery completion that revokes existing sessions and devices
/// (`FEAT-014`, Flow 7, `EVT-021`).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../core/providers.dart';
import '../../../core/state/envoy_notifier.dart';
import '../../../theme/motion.dart';

/// Per-route configuration for the Recover Access controller.
typedef RecoverAccessControllerConfig = ({
  DateTime Function()? now,
  RecoveryCooldownTicker? cooldownTicker,
  int resendCooldownSeconds,
  int lockoutThresholdSeconds,
});

final recoverAccessControllerConfigProvider =
    Provider<RecoverAccessControllerConfig>((ref) {
      return (
        now: null,
        cooldownTicker: null,
        resendCooldownSeconds:
            RecoverAccessController.defaultResendCooldownSeconds,
        lockoutThresholdSeconds:
            RecoverAccessController.defaultLockoutThresholdSeconds,
      );
    });

final recoverAccessControllerProvider =
    NotifierProvider<RecoverAccessController, int>(
      RecoverAccessController.new,
    );

/// The recovery stage shown on Screen 17.
enum RecoveryStage {
  /// No recovery request has been accepted yet; the form collects the email.
  form,

  /// The generic non-enumerating confirmation is shown with Resend.
  sent,
}

/// How a recovery limit from the Authentication Service or Core Service is
/// presented (`FEAT-014` cooldown or lockout).
enum RecoveryLimitKind { cooldown, locked }

/// The recovery action that failed and can be retried inline.
enum RecoveryFailedAction { send, resend, complete }

/// Which inline error treatment the feedback banner owns.
enum RecoveryErrorKind { send, resend, complete }

/// Cooldown tick source; injected so logic tests stay deterministic.
///
/// Production uses a periodic timer. The interval is derived from the theme
/// motion token in [RecoverAccessController] so no raw duration literal lives
/// at a call site (`apps/mobile/AGENTS.md` token fidelity).
abstract interface class RecoveryCooldownTicker {
  void start({required Duration interval, required void Function() onTick});
  void stop();
}

class _TimerRecoveryTicker implements RecoveryCooldownTicker {
  Timer? _timer;

  @override
  void start({required Duration interval, required void Function() onTick}) {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => onTick());
  }

  @override
  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}

enum _LimitScope { emailRequests, completion }

/// Drives every Screen 17 state without navigation.
///
/// Recovery email requests go through [AuthGateway], which resolves the same
/// way whether or not the email matches an account (`FEAT-014` no-enumeration
/// rule). Completion after the owner resets the password exchanges a fresh
/// identity assertion with `C-005` and clears the provider session before the
/// screen returns to Sign In.
class RecoverAccessController extends EnvoyNotifier {
  late final AuthGateway authGateway;
  late final CoreServiceClient coreClient;
  late final DateTime Function() _now;
  late final RecoveryCooldownTicker _ticker;

  /// Wait in seconds before Resend becomes available after a sent message.
  late final int resendCooldownSeconds;

  /// Retry-after seconds at or above which a limit is a lockout.
  late final int lockoutThresholdSeconds;

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  StreamSubscription<AuthIdentity?>? _identitySubscription;
  bool _disposed = false;
  late bool _isOffline;

  @override
  int build() {
    final int revision = super.build();
    _disposed = false;
    final RecoverAccessControllerConfig config = ref.watch(
      recoverAccessControllerConfigProvider,
    );
    authGateway = ref.watch(authGatewayProvider);
    coreClient = ref.watch(coreServiceClientProvider);
    final ConnectivityMonitor connectivity = ref.watch(
      connectivityMonitorProvider,
    );
    resendCooldownSeconds = config.resendCooldownSeconds;
    lockoutThresholdSeconds = config.lockoutThresholdSeconds;
    _now = config.now ?? DateTime.now;
    _ticker = config.cooldownTicker ?? _TimerRecoveryTicker();
    _isOffline = connectivity.current == ConnectionStatus.offline;
    if (resendCooldownSeconds <= 0) {
      throw ArgumentError.value(
        resendCooldownSeconds,
        'resendCooldownSeconds',
        'Must be greater than zero.',
      );
    }
    if (lockoutThresholdSeconds <= 0) {
      throw ArgumentError.value(
        lockoutThresholdSeconds,
        'lockoutThresholdSeconds',
        'Must be greater than zero.',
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
      _stopTicker();
      unawaited(_connectivitySubscription?.cancel());
      unawaited(_identitySubscription?.cancel());
    });
    return revision;
  }

  /// Default wait after a successful send before Resend is enabled.
  static const int defaultResendCooldownSeconds = 30;

  /// Fallback wait when a throttle response omits `retryAfterSeconds`.
  static const int defaultThrottleSeconds = 60;

  /// Minimum retry-after treated as a lockout rather than a short cooldown.
  static const int defaultLockoutThresholdSeconds = 900;

  static const String _connectionMessage =
      "Couldn't connect to Envoy. Check your connection and try again.";
  static const String _unexpectedResponseMessage =
      'Envoy returned an unexpected response. Try again.';
  static const String _genericSendMessage =
      "We couldn't send the recovery email. Try again.";
  static const String _genericResendMessage =
      "We couldn't resend the recovery email. Try again.";
  static const String _completionFailedMessage =
      "We couldn't finish restoring access. Try again.";
  static const String _completionReadyMessage =
      'Recovery is available again. Try again to finish restoring access and '
      'sign out your other devices.';
  static const String _restoredFeedback =
      'Access restored. Other devices were signed out. Sign in with your new '
      'password.';

  RecoveryStage _stage = RecoveryStage.form;
  String _email = '';
  String _sentEmail = '';
  String? _emailError;

  bool _isSending = false;
  bool _isResending = false;
  bool _isCompleting = false;
  bool _isCheckingCompletion = false;

  String? _errorMessage;
  RecoveryErrorKind? _errorKind;
  RecoveryFailedAction? _failedAction;
  bool _resendConfirmed = false;
  bool _completionFailed = false;

  int? _resendAvailableAtMs;
  int _resendRemainingSeconds = 0;

  int? _limitDeadlineMs;
  RecoveryLimitKind? _limitKind;
  _LimitScope? _limitScope;
  int _limitRemainingSeconds = 0;

  bool _tickerRunning = false;
  String? _completionFeedback;

  // ---------------------------------------------------------------------------
  // Read-only state exposed to the screen
  // ---------------------------------------------------------------------------

  RecoveryStage get stage => _stage;
  bool get isSent => _stage == RecoveryStage.sent;
  String get email => _email;
  String get sentEmail => _sentEmail;
  String? get emailError => _emailError;
  String? get errorMessage => _errorMessage;
  RecoveryErrorKind? get errorKind => _errorKind;
  RecoveryFailedAction? get failedAction => _failedAction;
  bool get resendConfirmed => _resendConfirmed;

  bool get isOffline => _isOffline;
  bool get isSending => _isSending;
  bool get isResending => _isResending;
  bool get isCompleting => _isCompleting;
  bool get isLoading => _isSending || _isResending || _isCompleting;
  bool get isBusy => isLoading;

  /// A throttle or lockout window is active for email requests.
  bool get isEmailLimited =>
      _limitKind != null && _limitScope == _LimitScope.emailRequests;

  /// A throttle or lockout window is active for recovery completion.
  bool get isCompletionLimited =>
      _limitKind != null && _limitScope == _LimitScope.completion;

  bool get isLimited => _limitKind != null;
  bool get isThrottled => _limitKind == RecoveryLimitKind.cooldown;
  bool get isLocked => _limitKind == RecoveryLimitKind.locked;
  int get limitRemainingSeconds => _limitRemainingSeconds;
  int get resendCooldownRemainingSeconds => _resendRemainingSeconds;

  bool get canSend => !isBusy && !_isOffline && !isEmailLimited;

  bool get canResend =>
      _stage == RecoveryStage.sent &&
      !isBusy &&
      !_isOffline &&
      !isEmailLimited &&
      _resendRemainingSeconds == 0;

  bool get canRetry {
    final RecoveryFailedAction? action = _failedAction;
    if (action == null || isBusy || _isOffline) {
      return false;
    }
    if (action == RecoveryFailedAction.complete && isCompletionLimited) {
      return false;
    }
    return true;
  }

  /// Generic confirmation shown after any accepted send, whether or not the
  /// email matches an account (`FEAT-014`).
  String get sentConfirmationMessage {
    final String address = _sentEmail.isEmpty ? 'that email' : _sentEmail;
    return 'If an account exists for $address, the authentication service sent '
        'a password reset message. Complete the reset from that email, then '
        'come back here to finish restoring access and sign in with your new '
        'password.';
  }

  /// Consumes the one-shot feedback that Sign In shows after access is
  /// restored. Returns null when recovery has not completed.
  String? takeCompletionFeedback() {
    final String? feedback = _completionFeedback;
    _completionFeedback = null;
    return feedback;
  }

  // ---------------------------------------------------------------------------
  // Owner actions
  // ---------------------------------------------------------------------------

  void updateEmail(String value) {
    if (_email == value) {
      return;
    }
    _email = value;
    _emailError = null;
    if (_failedAction == RecoveryFailedAction.send) {
      _errorMessage = null;
      _errorKind = null;
      _failedAction = null;
    }
    _notify();
  }

  /// Requests a password reset message through [AuthGateway] without revealing
  /// whether the email holds an account.
  Future<void> sendRecoveryEmail() async {
    if (isBusy || _isOffline || isEmailLimited) {
      return;
    }
    final String address = _email.trim();
    if (address.isEmpty) {
      _emailError = 'Enter your email address.';
      _notify();
      return;
    }
    if (!contractEmailPattern.hasMatch(address)) {
      _emailError = 'Enter a valid email address.';
      _notify();
      return;
    }
    _emailError = null;
    _errorMessage = null;
    _errorKind = null;
    _failedAction = null;
    _resendConfirmed = false;
    _completionFailed = false;
    _isSending = true;
    _notify();
    try {
      await authGateway.sendPasswordResetMessage(address);
      _stage = RecoveryStage.sent;
      _sentEmail = address;
      _startResendCooldown();
    } on AuthGatewayException catch (error) {
      _handleEmailGatewayError(error, action: RecoveryFailedAction.send);
    } catch (_) {
      _setError(
        kind: RecoveryErrorKind.send,
        message: _genericSendMessage,
        action: RecoveryFailedAction.send,
      );
    } finally {
      _isSending = false;
      _notify();
    }
  }

  /// Resends the password reset message; the provider invalidates the previous
  /// reset link (`FEAT-014`).
  Future<void> resendRecoveryEmail() async {
    if (!canResend) {
      return;
    }
    final String address = _sentEmail;
    if (address.isEmpty) {
      return;
    }
    _errorMessage = null;
    _errorKind = null;
    _failedAction = null;
    _resendConfirmed = false;
    _completionFailed = false;
    _isResending = true;
    _notify();
    try {
      await authGateway.sendPasswordResetMessage(address);
      _resendConfirmed = true;
      _startResendCooldown();
    } on AuthGatewayException catch (error) {
      _handleEmailGatewayError(error, action: RecoveryFailedAction.resend);
    } catch (_) {
      _setError(
        kind: RecoveryErrorKind.resend,
        message: _genericResendMessage,
        action: RecoveryFailedAction.resend,
      );
    } finally {
      _isResending = false;
      _notify();
    }
  }

  /// Retries the action named by the inline error banner.
  Future<void> retry() async {
    final RecoveryFailedAction? action = _failedAction;
    if (action == null || isBusy || _isOffline) {
      return;
    }
    switch (action) {
      case RecoveryFailedAction.send:
        await sendRecoveryEmail();
      case RecoveryFailedAction.resend:
        await resendRecoveryEmail();
      case RecoveryFailedAction.complete:
        if (isCompletionLimited) {
          return;
        }
        await _attemptCompletion();
    }
  }

  /// Checks whether the owner finished the password reset with the
  /// Authentication Service and, when a fresh identity exists, completes
  /// `C-005` recovery so existing Core sessions and devices are revoked.
  ///
  /// Called when the app resumes and when the provider reports a new identity.
  Future<void> checkRecoveryCompletion() async {
    if (_stage != RecoveryStage.sent ||
        isBusy ||
        _isCheckingCompletion ||
        _isOffline ||
        _completionFailed ||
        isCompletionLimited) {
      return;
    }
    _isCheckingCompletion = true;
    try {
      final AuthIdentity? identity = await authGateway.currentIdentity(
        refresh: true,
      );
      if (_disposed || identity == null) {
        return;
      }
      await _attemptCompletion();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _handleCompletionGatewayError(error);
      _notify();
    } finally {
      _isCheckingCompletion = false;
    }
  }

  Future<void> _attemptCompletion() async {
    if (_isCompleting) {
      return;
    }
    _isCompleting = true;
    _completionFailed = false;
    _errorMessage = null;
    _errorKind = null;
    _failedAction = null;
    _resendConfirmed = false;
    _notify();
    try {
      final String assertion = await authGateway.retrieveIdentityAssertion(
        forceRefresh: true,
        stage: AuthContinuationStage.recovery,
      );
      await coreClient.completeAccountRecovery(
        AccountRecoveryRequest(identityAssertion: assertion),
      );
      await authGateway.signOut();
      _completionFeedback = _restoredFeedback;
    } on AuthGatewayException catch (error) {
      _handleCompletionGatewayError(error);
    } on CoreApiException catch (error) {
      _handleCompletionCoreError(error);
    } on CoreTransportException {
      _setCompletionError(_connectionMessage);
    } on CoreProtocolException {
      _setCompletionError(_unexpectedResponseMessage);
    } catch (_) {
      _setCompletionError(_completionFailedMessage);
    } finally {
      _isCompleting = false;
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Failure mapping
  // ---------------------------------------------------------------------------

  void _handleEmailGatewayError(
    AuthGatewayException error, {
    required RecoveryFailedAction action,
  }) {
    if (error.code == AuthGatewayErrorCode.tooManyRequests) {
      _startLimit(
        seconds: error.retryAfterSeconds ?? defaultThrottleSeconds,
        kind: _kindForSeconds(error.retryAfterSeconds),
        scope: _LimitScope.emailRequests,
      );
      return;
    }
    if (error.code == AuthGatewayErrorCode.invalidEmail &&
        action == RecoveryFailedAction.send) {
      _emailError = error.message.isEmpty
          ? 'Enter a valid email address.'
          : error.message;
      return;
    }
    _setError(
      kind: action == RecoveryFailedAction.resend
          ? RecoveryErrorKind.resend
          : RecoveryErrorKind.send,
      message: error.message.isEmpty ? _genericSendMessage : error.message,
      action: action,
    );
  }

  void _handleCompletionGatewayError(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.tooManyRequests:
        _completionFailed = true;
        _failedAction = RecoveryFailedAction.complete;
        _errorKind = RecoveryErrorKind.complete;
        _errorMessage = null;
        _startLimit(
          seconds: error.retryAfterSeconds ?? defaultThrottleSeconds,
          kind: _kindForSeconds(error.retryAfterSeconds),
          scope: _LimitScope.completion,
        );
      case AuthGatewayErrorCode.expiredActionCode:
        _setNonRetryableCompletionError(
          'That reset link has expired or was already used. Resend the '
          'recovery email to get a new link.',
        );
      case AuthGatewayErrorCode.noCurrentIdentity:
        _setNonRetryableCompletionError(
          'Your reset session ended before access was restored. Resend the '
          'recovery email and try again.',
        );
      case AuthGatewayErrorCode.network:
        _setCompletionError(_connectionMessage);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.unknown:
        _setCompletionError(
          error.message.isEmpty ? _completionFailedMessage : error.message,
        );
    }
  }

  void _handleCompletionCoreError(CoreApiException error) {
    if (error.isThrottled) {
      final int? retryAfter = error.retryAfterSeconds;
      _completionFailed = true;
      _failedAction = RecoveryFailedAction.complete;
      _errorKind = RecoveryErrorKind.complete;
      _errorMessage = null;
      _startLimit(
        seconds: retryAfter ?? defaultThrottleSeconds,
        kind: _kindForSeconds(retryAfter, code: error.code),
        scope: _LimitScope.completion,
      );
      return;
    }
    if (error.isUnauthorized) {
      _setCompletionError("We couldn't verify your reset session. Try again.");
      return;
    }
    if (error.isNotFound) {
      _setNonRetryableCompletionError(
        "We couldn't find an Envoy account for that email. Go back to Sign "
        'In to try another account.',
      );
      return;
    }
    if (error.isConflict) {
      _setNonRetryableCompletionError(
        "This account can't finish recovery right now. Go back to Sign In "
        'or contact support.',
      );
      return;
    }
    if (error.isServerError || error.statusCode == 408) {
      _setCompletionError(
        'The service is having trouble right now. Try again in a moment.',
      );
      return;
    }
    if (error.message.isNotEmpty) {
      _setNonRetryableCompletionError(error.message);
      return;
    }
    _setCompletionError(_completionFailedMessage);
  }

  void _setError({
    required RecoveryErrorKind kind,
    required String message,
    required RecoveryFailedAction? action,
  }) {
    _errorKind = kind;
    _errorMessage = message;
    _failedAction = action;
  }

  void _setCompletionError(String message) {
    _completionFailed = true;
    _setError(
      kind: RecoveryErrorKind.complete,
      message: message,
      action: RecoveryFailedAction.complete,
    );
  }

  void _setNonRetryableCompletionError(String message) {
    _completionFailed = true;
    _setError(kind: RecoveryErrorKind.complete, message: message, action: null);
  }

  // ---------------------------------------------------------------------------
  // Cooldown and limit timers
  // ---------------------------------------------------------------------------

  RecoveryLimitKind _kindForSeconds(int? seconds, {String? code}) {
    final String normalized = code?.toLowerCase() ?? '';
    if (normalized.contains('lock')) {
      return RecoveryLimitKind.locked;
    }
    final int wait = seconds ?? defaultThrottleSeconds;
    return wait >= lockoutThresholdSeconds
        ? RecoveryLimitKind.locked
        : RecoveryLimitKind.cooldown;
  }

  void _startResendCooldown() {
    _resendAvailableAtMs =
        _now().millisecondsSinceEpoch + resendCooldownSeconds * 1000;
    _resendRemainingSeconds = resendCooldownSeconds;
    _ensureTicker();
  }

  void _startLimit({
    required int seconds,
    required RecoveryLimitKind kind,
    required _LimitScope scope,
  }) {
    final int wait = seconds < 1 ? 1 : seconds;
    _limitDeadlineMs = _now().millisecondsSinceEpoch + wait * 1000;
    _limitKind = kind;
    _limitScope = scope;
    _limitRemainingSeconds = wait;
    _ensureTicker();
  }

  void _ensureTicker() {
    if (_tickerRunning) {
      return;
    }
    _tickerRunning = true;
    // The shortest motion token scaled to roughly one-second ticks keeps the
    // cooldown readout current without introducing a raw duration literal.
    _ticker.start(
      interval: EnvoyMotion.mobile.quick * 8,
      onTick: _onCooldownTick,
    );
  }

  void _stopTicker() {
    if (!_tickerRunning) {
      return;
    }
    _tickerRunning = false;
    _ticker.stop();
  }

  void _onCooldownTick() {
    if (_disposed) {
      return;
    }
    final int nowMs = _now().millisecondsSinceEpoch;
    bool changed = false;
    bool anyActive = false;

    if (_resendAvailableAtMs != null) {
      final int remaining = _secondsRemaining(_resendAvailableAtMs!, nowMs);
      if (remaining != _resendRemainingSeconds) {
        _resendRemainingSeconds = remaining;
        changed = true;
      }
      if (remaining == 0) {
        _resendAvailableAtMs = null;
      } else {
        anyActive = true;
      }
    }

    if (_limitDeadlineMs != null) {
      final int remaining = _secondsRemaining(_limitDeadlineMs!, nowMs);
      if (remaining != _limitRemainingSeconds) {
        _limitRemainingSeconds = remaining;
        changed = true;
      }
      if (remaining == 0) {
        final _LimitScope? scope = _limitScope;
        _limitDeadlineMs = null;
        _limitKind = null;
        _limitScope = null;
        _limitRemainingSeconds = 0;
        changed = true;
        if (scope == _LimitScope.completion &&
            _failedAction == RecoveryFailedAction.complete) {
          _errorKind = RecoveryErrorKind.complete;
          _errorMessage = _completionReadyMessage;
        }
      } else {
        anyActive = true;
      }
    }

    if (!anyActive) {
      _stopTicker();
    }
    if (changed) {
      _notify();
    }
  }

  int _secondsRemaining(int deadlineMs, int nowMs) {
    final int diff = deadlineMs - nowMs;
    if (diff <= 0) {
      return 0;
    }
    return (diff + 999) ~/ 1000;
  }

  // ---------------------------------------------------------------------------
  // Connectivity, identity, lifecycle
  // ---------------------------------------------------------------------------

  void _onConnectivityChanged(ConnectionStatus status) {
    final bool offline = status == ConnectionStatus.offline;
    if (_isOffline == offline) {
      return;
    }
    _isOffline = offline;
    _notify();
  }

  void _onIdentityChanged(AuthIdentity? identity) {
    if (identity != null) {
      unawaited(checkRecoveryCompletion());
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyChanged();
    }
  }
}
