/// Screen 17 `/recover-access` state and recovery flow
/// (`docs/Envoy/screens/17-recover-access.md`; `FEAT-014`; `C-005`;
/// `docs/Envoy/user-flow/07-recover-account-access.md` Flow 7).
///
/// The controller owns the Screen 17 recovery form: local email validation,
/// the non-enumerating password-reset request through the provider-neutral
/// [AuthGateway], resend and throttle cooldowns, and the C-005 completion
/// handoff that verifies a fresh identity assertion so the Core Service revokes
/// existing AccountSession and DeviceRegistration records before Sign In.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/auth/auth.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/network/network.dart';
import '../../../core/offline/offline.dart';
import '../../../theme/theme.dart';

/// Which Screen 17 surface owns the recovery card.
enum RecoverAccessStage {
  /// The recovery form collects the account email.
  form,

  /// A recovery email was accepted and the non-enumerating confirmation shows.
  sent,

  /// C-005 revoked prior Core sessions and devices; Sign In opens next.
  completed,
}

/// Local text validation issue for the recovery email field.
enum RecoverAccessTextIssue { required, invalid }

/// Owner-readable recovery failure categories rendered with feature-local copy.
enum RecoverAccessIssueKind {
  throttled,
  network,
  serviceUnavailable,
  unexpectedResponse,
  identityUnavailable,
  completionFailed,
  generic,
}

/// One recovery failure surfaced inline, with optional retry-after seconds.
@immutable
class RecoverAccessIssue {
  const RecoverAccessIssue(this.kind, {this.retryAfterSeconds});

  final RecoverAccessIssueKind kind;
  final int? retryAfterSeconds;
}

/// State machine for Screen 17 `/recover-access`.
class RecoverAccessController extends ChangeNotifier {
  RecoverAccessController({
    required this.authGateway,
    required this.coreClient,
    ConnectivityMonitor? connectivityMonitor,
    this.resendCooldownSeconds = 30,
    Duration? cooldownTick,
  }) : // One-second countdown derived from the motion token scale so no raw
       // duration literal lives outside lib/theme.
       _cooldownTick = cooldownTick ?? EnvoyMotion.mobile.standard * 5 {
    if (connectivityMonitor != null) {
      _offline = connectivityMonitor.current == ConnectionStatus.offline;
      _connectivitySubscription = connectivityMonitor.changes.listen(
        _onConnectivityChange,
      );
    }
  }

  final AuthGateway authGateway;
  final CoreServiceClient coreClient;
  final int resendCooldownSeconds;
  final Duration _cooldownTick;
  StreamSubscription<ConnectionStatus>? _connectivitySubscription;

  bool _disposed = false;
  bool _offline = false;
  RecoverAccessStage _stage = RecoverAccessStage.form;
  bool _sending = false;
  bool _resending = false;
  bool _completing = false;

  RecoverAccessTextIssue? _emailIssue;
  RecoverAccessIssue? _sendIssue;
  RecoverAccessIssue? _resendIssue;
  RecoverAccessIssue? _completionIssue;
  String? _submittedEmail;

  int _cooldownRemaining = 0;
  Timer? _cooldownTimer;
  int _completionCooldownRemaining = 0;
  Timer? _completionCooldownTimer;

  RecoverAccessStage get stage => _stage;
  bool get isOffline => _offline;
  bool get sending => _sending;
  bool get resending => _resending;
  bool get completing => _completing;

  /// True while any recovery request or completion handoff is in flight.
  bool get submitting => _sending || _resending || _completing;

  /// True once C-005 completed and the screen returns to Sign In.
  bool get completed => _stage == RecoverAccessStage.completed;

  RecoverAccessTextIssue? get emailIssue => _emailIssue;
  RecoverAccessIssue? get sendIssue => _sendIssue;
  RecoverAccessIssue? get resendIssue => _resendIssue;
  RecoverAccessIssue? get completionIssue => _completionIssue;

  /// Email address whose recovery message was accepted; never reveals whether
  /// an account exists for it (`FEAT-014` no-enumeration rule).
  String? get submittedEmail => _submittedEmail;

  /// Remaining shared send/resend cooldown in seconds.
  int get cooldownRemainingSeconds => _cooldownRemaining;

  /// True when the recovery form is throttled and Send stays disabled.
  bool get isSendThrottled =>
      _stage == RecoverAccessStage.form && _cooldownRemaining > 0;

  /// True when the sent view's Resend action is in cooldown.
  bool get isResendThrottled =>
      _stage == RecoverAccessStage.sent && _cooldownRemaining > 0;

  /// Remaining C-005 retry-after cooldown in seconds.
  int get completionCooldownRemainingSeconds => _completionCooldownRemaining;

  /// Whether the recovery form may request a recovery email right now.
  bool get canSend =>
      !_disposed &&
      _stage == RecoverAccessStage.form &&
      !submitting &&
      !_offline &&
      _cooldownRemaining == 0;

  /// Whether the sent view may resend and invalidate the previous link now.
  bool get canResend =>
      !_disposed &&
      _stage == RecoverAccessStage.sent &&
      _submittedEmail != null &&
      !submitting &&
      !_offline &&
      _cooldownRemaining == 0;

  /// Whether the C-005 completion handoff may run right now.
  bool get canCompleteRecovery =>
      !_disposed &&
      _stage == RecoverAccessStage.sent &&
      _submittedEmail != null &&
      !submitting &&
      !_offline &&
      _completionCooldownRemaining == 0;

  /// Validates and requests a password reset message through [authGateway].
  ///
  /// The response is identical whether or not an account exists; the
  /// Authentication Service owns that non-enumeration guarantee (`FEAT-014`).
  Future<void> sendRecoveryEmail(String rawEmail) async {
    if (_disposed ||
        _stage != RecoverAccessStage.form ||
        _sending ||
        _resending ||
        _completing) {
      return;
    }
    final String email = rawEmail.trim();
    if (email.isEmpty) {
      _emailIssue = RecoverAccessTextIssue.required;
      _sendIssue = null;
      _notify();
      return;
    }
    if (!contractEmailPattern.hasMatch(email)) {
      _emailIssue = RecoverAccessTextIssue.invalid;
      _sendIssue = null;
      _notify();
      return;
    }
    if (_offline || _cooldownRemaining > 0) {
      return;
    }
    _emailIssue = null;
    _sendIssue = null;
    _sending = true;
    _notify();
    try {
      await authGateway.sendPasswordResetMessage(email);
      if (_disposed) {
        return;
      }
      _sending = false;
      _submittedEmail = email;
      _stage = RecoverAccessStage.sent;
      _resendIssue = null;
      _completionIssue = null;
      _startCooldown(resendCooldownSeconds);
      _notify();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _sending = false;
      _handleSendAuthException(error);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _sending = false;
      _sendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.generic);
      _notify();
    }
  }

  /// Resends the recovery message for the accepted address through
  /// [authGateway]; the provider invalidates the previous reset link.
  Future<void> resendRecoveryEmail() async {
    if (_disposed || !canResend) {
      return;
    }
    final String email = _submittedEmail!;
    _resending = true;
    _resendIssue = null;
    _notify();
    try {
      await authGateway.sendPasswordResetMessage(email);
      if (_disposed) {
        return;
      }
      _resending = false;
      _resendIssue = null;
      _startCooldown(resendCooldownSeconds);
      _notify();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _resending = false;
      _handleResendAuthException(error);
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _resending = false;
      _resendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.generic);
      _notify();
    }
  }

  /// Completes account recovery through C-005 with a fresh identity assertion
  /// so the Core Service revokes every existing AccountSession and
  /// DeviceRegistration before returning to Sign In (`FEAT-014`).
  Future<void> completeRecovery() async {
    if (_disposed || !canCompleteRecovery) {
      return;
    }
    _completing = true;
    _completionIssue = null;
    _notify();
    try {
      final String assertion = await authGateway.retrieveIdentityAssertion(
        forceRefresh: true,
        stage: AuthContinuationStage.recovery,
      );
      if (_disposed) {
        return;
      }
      await coreClient.completeAccountRecovery(
        AccountRecoveryRequest(identityAssertion: assertion),
      );
      if (_disposed) {
        return;
      }
      try {
        await authGateway.signOut();
      } catch (_) {
        // C-005 already revoked Core sessions; clearing the provider session
        // is best effort on the way back to Sign In.
      }
      if (_disposed) {
        return;
      }
      _completing = false;
      _completionIssue = null;
      _stage = RecoverAccessStage.completed;
      _notify();
    } on AuthGatewayException catch (error) {
      if (_disposed) {
        return;
      }
      _completing = false;
      final RecoverAccessIssue issue = _mapCompletionAuthException(error);
      _completionIssue = issue;
      if (issue.kind == RecoverAccessIssueKind.throttled) {
        _startCompletionCooldown(
          issue.retryAfterSeconds ?? resendCooldownSeconds,
        );
      }
      _notify();
    } on CoreApiException catch (error) {
      if (_disposed) {
        return;
      }
      _completing = false;
      final RecoverAccessIssue issue = _mapCompletionCoreException(error);
      _completionIssue = issue;
      if (issue.kind == RecoverAccessIssueKind.throttled) {
        _startCompletionCooldown(
          issue.retryAfterSeconds ?? resendCooldownSeconds,
        );
      }
      _notify();
    } on CoreTransportException {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completionIssue = const RecoverAccessIssue(
        RecoverAccessIssueKind.network,
      );
      _notify();
    } on CoreProtocolException {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completionIssue = const RecoverAccessIssue(
        RecoverAccessIssueKind.unexpectedResponse,
      );
      _notify();
    } catch (_) {
      if (_disposed) {
        return;
      }
      _completing = false;
      _completionIssue = const RecoverAccessIssue(
        RecoverAccessIssueKind.completionFailed,
      );
      _notify();
    }
  }

  /// Clears field validation and send-error feedback while the owner edits.
  void clearFeedback() {
    if (_disposed) {
      return;
    }
    bool changed = false;
    if (_emailIssue != null) {
      _emailIssue = null;
      changed = true;
    }
    if (_sendIssue != null) {
      _sendIssue = null;
      changed = true;
    }
    if (changed) {
      _notify();
    }
  }

  void _handleSendAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.invalidEmail:
        _emailIssue = RecoverAccessTextIssue.invalid;
        _sendIssue = null;
      case AuthGatewayErrorCode.tooManyRequests:
        _sendIssue = null;
        _startCooldown(error.retryAfterSeconds ?? resendCooldownSeconds);
      case AuthGatewayErrorCode.network:
        _sendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.network);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.expiredActionCode:
      case AuthGatewayErrorCode.unknown:
        _sendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.generic);
    }
  }

  void _handleResendAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.tooManyRequests:
        _resendIssue = null;
        _startCooldown(error.retryAfterSeconds ?? resendCooldownSeconds);
      case AuthGatewayErrorCode.network:
        _resendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.network);
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.expiredActionCode:
      case AuthGatewayErrorCode.unknown:
        _resendIssue = const RecoverAccessIssue(RecoverAccessIssueKind.generic);
    }
  }

  RecoverAccessIssue _mapCompletionAuthException(AuthGatewayException error) {
    switch (error.code) {
      case AuthGatewayErrorCode.tooManyRequests:
        return RecoverAccessIssue(
          RecoverAccessIssueKind.throttled,
          retryAfterSeconds: error.retryAfterSeconds,
        );
      case AuthGatewayErrorCode.network:
        return const RecoverAccessIssue(RecoverAccessIssueKind.network);
      case AuthGatewayErrorCode.noCurrentIdentity:
      case AuthGatewayErrorCode.recentLoginRequired:
      case AuthGatewayErrorCode.expiredActionCode:
        return const RecoverAccessIssue(
          RecoverAccessIssueKind.identityUnavailable,
        );
      case AuthGatewayErrorCode.invalidCredentials:
      case AuthGatewayErrorCode.emailAlreadyInUse:
      case AuthGatewayErrorCode.weakPassword:
      case AuthGatewayErrorCode.invalidEmail:
      case AuthGatewayErrorCode.operationNotAllowed:
      case AuthGatewayErrorCode.unknown:
        return const RecoverAccessIssue(
          RecoverAccessIssueKind.completionFailed,
        );
    }
  }

  RecoverAccessIssue _mapCompletionCoreException(CoreApiException error) {
    if (error.isThrottled) {
      return RecoverAccessIssue(
        RecoverAccessIssueKind.throttled,
        retryAfterSeconds: error.retryAfterSeconds,
      );
    }
    if (error.isUnauthorized) {
      return const RecoverAccessIssue(
        RecoverAccessIssueKind.identityUnavailable,
      );
    }
    if (error.isConflict ||
        error.isNotFound ||
        error.isForbidden ||
        error.isUnprocessable) {
      return const RecoverAccessIssue(RecoverAccessIssueKind.completionFailed);
    }
    if (error.isServerError || error.statusCode == 408) {
      return const RecoverAccessIssue(
        RecoverAccessIssueKind.serviceUnavailable,
      );
    }
    return const RecoverAccessIssue(RecoverAccessIssueKind.generic);
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    if (seconds <= 0) {
      _cooldownRemaining = 0;
      return;
    }
    _cooldownRemaining = seconds;
    _cooldownTimer = Timer.periodic(_cooldownTick, (Timer timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_cooldownRemaining <= 1) {
        _cooldownRemaining = 0;
        timer.cancel();
        _cooldownTimer = null;
      } else {
        _cooldownRemaining -= 1;
      }
      _notify();
    });
  }

  void _startCompletionCooldown(int seconds) {
    _completionCooldownTimer?.cancel();
    _completionCooldownTimer = null;
    if (seconds <= 0) {
      _completionCooldownRemaining = 0;
      return;
    }
    _completionCooldownRemaining = seconds;
    _completionCooldownTimer = Timer.periodic(_cooldownTick, (Timer timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_completionCooldownRemaining <= 1) {
        _completionCooldownRemaining = 0;
        timer.cancel();
        _completionCooldownTimer = null;
        if (_completionIssue?.kind == RecoverAccessIssueKind.throttled) {
          _completionIssue = null;
        }
      } else {
        _completionCooldownRemaining -= 1;
      }
      _notify();
    });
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
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _completionCooldownTimer?.cancel();
    _completionCooldownTimer = null;
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}
