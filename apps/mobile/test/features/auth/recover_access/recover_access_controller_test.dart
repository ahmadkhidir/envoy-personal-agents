import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/network/fake_core_transport.dart';
import 'recover_access_test_harness.dart';

class _DelayedResetGateway extends FakeAuthGateway {
  final Completer<void> sendCompleter = Completer<void>();

  @override
  Future<void> sendPasswordResetMessage(String email) {
    passwordResetEmails.add(email);
    return sendCompleter.future;
  }
}

class _TrackingAuthGateway extends FakeAuthGateway {
  final List<bool> currentIdentityRefresh = <bool>[];

  @override
  Future<AuthIdentity?> currentIdentity({bool refresh = false}) {
    currentIdentityRefresh.add(refresh);
    return super.currentIdentity(refresh: refresh);
  }
}

const AuthIdentity _verifiedMaya = AuthIdentity(
  email: 'maya@example.com',
  emailVerified: true,
  displayName: 'Maya',
);

CoreSession _activeSession(DateTime now) {
  return CoreSession(
    accessToken: 'access-1',
    refreshToken: 'refresh-1',
    expiresAt: now.add(const Duration(hours: 1)),
  );
}

void main() {
  group('RecoverAccessController email request (Screen 17, FEAT-014)', () {
    test('validates the recovery email before calling AuthGateway', () async {
      final RecoverAccessHarness harness = RecoverAccessHarness();
      addTearDown(harness.dispose);

      await harness.controller.sendRecoveryEmail();
      expect(harness.auth.passwordResetEmails, isEmpty);
      expect(harness.controller.emailError, 'Enter your email address.');

      harness.enterEmail('not-an-email');
      await harness.controller.sendRecoveryEmail();
      expect(harness.auth.passwordResetEmails, isEmpty);
      expect(harness.controller.emailError, 'Enter a valid email address.');

      harness.auth.passwordResetError = AuthGatewayException(
        AuthGatewayErrorCode.invalidEmail,
      );
      harness.enterEmail('maya@example.com');
      await harness.controller.sendRecoveryEmail();
      expect(harness.auth.passwordResetEmails, <String>['maya@example.com']);
      expect(harness.controller.emailError, isNotNull);
      expect(harness.controller.isSent, isFalse);
      expect(harness.controller.errorMessage, isNull);
    });

    test(
      'shows the same generic confirmation whether or not an account exists',
      () async {
        final RecoverAccessHarness known = RecoverAccessHarness();
        addTearDown(known.dispose);
        final RecoverAccessHarness unknown = RecoverAccessHarness();
        addTearDown(unknown.dispose);

        known.enterEmail('maya@example.com');
        await known.controller.sendRecoveryEmail();
        unknown.enterEmail('nobody@example.com');
        await unknown.controller.sendRecoveryEmail();

        expect(known.controller.isSent, isTrue);
        expect(unknown.controller.isSent, isTrue);
        expect(known.auth.passwordResetEmails, <String>['maya@example.com']);
        expect(unknown.auth.passwordResetEmails, <String>[
          'nobody@example.com',
        ]);
        expect(
          known.controller.sentConfirmationMessage,
          contains('If an account exists for maya@example.com'),
        );
        expect(
          unknown.controller.sentConfirmationMessage,
          contains('If an account exists for nobody@example.com'),
        );
        expect(
          known.controller.sentConfirmationMessage.replaceFirst(
            'maya@example.com',
            '<email>',
          ),
          unknown.controller.sentConfirmationMessage.replaceFirst(
            'nobody@example.com',
            '<email>',
          ),
        );
        expect(
          known.controller.resendCooldownRemainingSeconds,
          unknown.controller.resendCooldownRemainingSeconds,
        );
        expect(known.controller.sentConfirmationMessage, contains('sign in'));
      },
    );

    test(
      'holds Resend behind a cooldown and resends through AuthGateway',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');

        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.stage, RecoveryStage.sent);
        expect(harness.controller.resendCooldownRemainingSeconds, 30);
        expect(harness.controller.canResend, isFalse);
        expect(harness.ticker.running, isTrue);

        harness.advance(10);
        expect(harness.controller.resendCooldownRemainingSeconds, 20);
        expect(harness.controller.canResend, isFalse);
        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.passwordResetEmails, <String>['maya@example.com']);

        harness.advance(20);
        expect(harness.controller.resendCooldownRemainingSeconds, 0);
        expect(harness.controller.canResend, isTrue);
        expect(harness.ticker.running, isFalse);

        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.passwordResetEmails, <String>[
          'maya@example.com',
          'maya@example.com',
        ]);
        expect(harness.controller.resendConfirmed, isTrue);
        expect(harness.controller.resendCooldownRemainingSeconds, 30);
        expect(harness.controller.canResend, isFalse);
      },
    );

    test(
      'shows send and resend errors inline and retries the same action',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isSent, isFalse);
        expect(harness.controller.errorKind, RecoveryErrorKind.send);
        expect(harness.controller.failedAction, RecoveryFailedAction.send);
        expect(harness.controller.errorMessage, contains('Could not reach'));
        expect(harness.controller.canRetry, isTrue);
        expect(harness.controller.emailError, isNull);

        harness.auth.passwordResetError = null;
        await harness.controller.retry();
        expect(harness.controller.isSent, isTrue);
        expect(harness.controller.errorMessage, isNull);
        expect(harness.controller.canRetry, isFalse);
        expect(harness.auth.passwordResetEmails, <String>[
          'maya@example.com',
          'maya@example.com',
        ]);

        harness.advance(30);
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await harness.controller.resendRecoveryEmail();
        expect(harness.controller.isSent, isTrue);
        expect(harness.controller.errorKind, RecoveryErrorKind.resend);
        expect(harness.controller.failedAction, RecoveryFailedAction.resend);
        expect(harness.controller.errorMessage, contains('Could not reach'));
        expect(harness.controller.resendConfirmed, isFalse);
        expect(harness.controller.canRetry, isTrue);

        harness.auth.passwordResetError = null;
        await harness.controller.retry();
        expect(harness.controller.errorMessage, isNull);
        expect(harness.controller.resendConfirmed, isTrue);
        expect(harness.auth.passwordResetEmails, hasLength(4));
      },
    );

    test(
      'throttles Send with a live cooldown and re-enables it on expiry',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 45,
        );

        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isSent, isFalse);
        expect(harness.controller.isThrottled, isTrue);
        expect(harness.controller.isLocked, isFalse);
        expect(harness.controller.isEmailLimited, isTrue);
        expect(harness.controller.limitRemainingSeconds, 45);
        expect(harness.controller.canSend, isFalse);
        expect(harness.controller.errorMessage, isNull);
        expect(harness.ticker.running, isTrue);

        harness.advance(20);
        expect(harness.controller.limitRemainingSeconds, 25);
        expect(harness.controller.canSend, isFalse);

        harness.advance(25);
        expect(harness.controller.isLimited, isFalse);
        expect(harness.controller.canSend, isTrue);
        expect(harness.ticker.running, isFalse);

        harness.auth.passwordResetError = null;
        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isSent, isTrue);
      },
    );

    test(
      'falls back to the default throttle wait when retry-after is absent',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
        );

        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isThrottled, isTrue);
        expect(harness.controller.isLocked, isFalse);
        expect(
          harness.controller.limitRemainingSeconds,
          RecoverAccessController.defaultThrottleSeconds,
        );
        expect(harness.controller.canSend, isFalse);
      },
    );

    test(
      'locks Send with a long retry-after until the lockout expires',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 1200,
        );

        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isLocked, isTrue);
        expect(harness.controller.isThrottled, isFalse);
        expect(harness.controller.isEmailLimited, isTrue);
        expect(harness.controller.limitRemainingSeconds, 1200);
        expect(harness.controller.canSend, isFalse);

        harness.advance(1199);
        expect(harness.controller.isLocked, isTrue);
        expect(harness.controller.limitRemainingSeconds, 1);
        expect(harness.controller.canSend, isFalse);

        harness.advance(1);
        expect(harness.controller.isLimited, isFalse);
        expect(harness.controller.canSend, isTrue);
      },
    );

    test(
      'throttles and locks Resend independently from the routine cooldown',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');
        await harness.controller.sendRecoveryEmail();
        harness.advance(30);
        expect(harness.controller.canResend, isTrue);

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 20,
        );
        await harness.controller.resendRecoveryEmail();
        expect(harness.controller.isSent, isTrue);
        expect(harness.controller.isEmailLimited, isTrue);
        expect(harness.controller.isThrottled, isTrue);
        expect(harness.controller.limitRemainingSeconds, 20);
        expect(harness.controller.canResend, isFalse);
        expect(harness.controller.errorMessage, isNull);

        harness.advance(20);
        expect(harness.controller.isEmailLimited, isFalse);
        expect(harness.controller.canResend, isTrue);

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 1000,
        );
        await harness.controller.resendRecoveryEmail();
        expect(harness.controller.isLocked, isTrue);
        expect(harness.controller.canResend, isFalse);

        harness.advance(1000);
        expect(harness.controller.isLimited, isFalse);
        expect(harness.controller.canResend, isTrue);
      },
    );

    test('disables duplicate submits while a request is in flight', () async {
      final _DelayedResetGateway auth = _DelayedResetGateway();
      final RecoverAccessHarness harness = RecoverAccessHarness(auth: auth);
      addTearDown(harness.dispose);
      harness.enterEmail('maya@example.com');

      final Future<void> pending = harness.controller.sendRecoveryEmail();
      expect(harness.controller.isSending, isTrue);
      expect(harness.controller.canSend, isFalse);

      await harness.controller.sendRecoveryEmail();
      expect(auth.passwordResetEmails, <String>['maya@example.com']);

      auth.sendCompleter.complete();
      await pending;
      expect(harness.controller.isSending, isFalse);
      expect(harness.controller.isSent, isTrue);
    });

    test(
      'blocks recovery actions offline and keeps state when reconnecting',
      () async {
        final RecoverAccessHarness harness = RecoverAccessHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');

        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.canSend, isFalse);
        await harness.controller.sendRecoveryEmail();
        expect(harness.auth.passwordResetEmails, isEmpty);

        harness.connectivity.setStatus(ConnectionStatus.online);
        expect(harness.controller.isOffline, isFalse);
        expect(harness.controller.canSend, isTrue);
        await harness.controller.sendRecoveryEmail();
        expect(harness.controller.isSent, isTrue);

        harness.advance(30);
        expect(harness.controller.canResend, isTrue);
        harness.connectivity.setStatus(ConnectionStatus.offline);
        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.canResend, isFalse);
        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.passwordResetEmails, hasLength(1));
        expect(harness.controller.isSent, isTrue);
      },
    );
  });

  group(
    'RecoverAccessController C-005 completion (FEAT-014, Flow 7, EVT-021)',
    () {
      test(
        'waits for a fresh identity after the reset before completing',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          await harness.controller.checkRecoveryCompletion();
          expect(harness.transport.requests, isEmpty);
          expect(harness.auth.assertionStages, isEmpty);
          expect(harness.controller.errorMessage, isNull);
          expect(harness.controller.takeCompletionFeedback(), isNull);
          expect(harness.auth.signOutCount, 0);
        },
      );

      test(
        'revokes sessions through C-005 with a fresh recovery assertion',
        () async {
          final _TrackingAuthGateway auth = _TrackingAuthGateway();
          final RecoverAccessHarness harness = RecoverAccessHarness(auth: auth);
          addTearDown(harness.dispose);
          final List<CoreSessionChange> changes = <CoreSessionChange>[];
          harness.sessions.changes.listen(changes.add);
          harness.sessions.establish(_activeSession(harness.now));

          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();
          harness.transport.enqueue(recoveryNoContentResponse());
          auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(auth.currentIdentityRefresh, contains(true));
          expect(auth.assertionStages, <AuthContinuationStage>[
            AuthContinuationStage.recovery,
          ]);
          expect(auth.assertionForceRefresh, <bool>[true]);
          expect(harness.transport.requests, hasLength(1));
          final CoreHttpRequest request = harness.transport.requests.single;
          expect(request.method, CoreHttpMethod.post);
          expect(request.uri.path, '/v1/auth/recovery/complete');
          expect(request.headers['X-Correlation-Id'], 'corr-recover-test');
          expect(jsonBodyOf(request), <String, Object?>{
            'identityAssertion': 'assertion:recovery:1',
          });
          expect(harness.sessions.isAuthenticated, isFalse);
          expect(
            changes.map((CoreSessionChange change) => change.kind),
            contains(CoreSessionChangeKind.revoked),
          );
          expect(changes.last.reason, CoreSessionEndReason.recoveryCompleted);
          expect(auth.signOutCount, 1);
          expect(harness.controller.isCompleting, isFalse);

          final String? feedback = harness.controller.takeCompletionFeedback();
          expect(feedback, contains('Access restored'));
          expect(feedback, contains('Other devices were signed out'));
          expect(feedback, contains('new password'));
          expect(harness.controller.takeCompletionFeedback(), isNull);
        },
      );

      test(
        'shows a C-005 failure inline, does not sign out, and retries',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          harness.transport.enqueueJson(
            500,
            body: errorJson(code: 'server_error', message: 'Down.'),
          );
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(harness.controller.errorKind, RecoveryErrorKind.complete);
          expect(
            harness.controller.failedAction,
            RecoveryFailedAction.complete,
          );
          expect(harness.controller.errorMessage, contains('having trouble'));
          expect(harness.controller.canRetry, isTrue);
          expect(harness.controller.takeCompletionFeedback(), isNull);
          expect(harness.auth.signOutCount, 0);
          expect(harness.transport.requests, hasLength(1));

          // A failed completion is retried by the owner, never auto-repeated.
          await harness.controller.checkRecoveryCompletion();
          expect(harness.transport.requests, hasLength(1));

          harness.transport.enqueue(recoveryNoContentResponse());
          await harness.controller.retry();
          expect(harness.controller.errorMessage, isNull);
          expect(harness.controller.takeCompletionFeedback(), isNotNull);
          expect(harness.auth.signOutCount, 1);
          expect(harness.transport.requests, hasLength(2));
        },
      );

      test(
        'maps C-005 contract failures to retry or a non-retryable path back',
        () async {
          final List<
            ({int status, String code, bool retryable, String contains})
          >
          cases =
              <({int status, String code, bool retryable, String contains})>[
                (
                  status: 401,
                  code: 'invalid_assertion',
                  retryable: true,
                  contains: "couldn't verify your reset session",
                ),
                (
                  status: 404,
                  code: 'account_not_found',
                  retryable: false,
                  contains: "couldn't find an Envoy account",
                ),
                (
                  status: 409,
                  code: 'account_state_conflict',
                  retryable: false,
                  contains: "can't finish recovery right now",
                ),
                (
                  status: 400,
                  code: 'invalid_request',
                  retryable: false,
                  contains: 'Bad recovery request.',
                ),
              ];

          for (final ({
                int status,
                String code,
                bool retryable,
                String contains,
              })
              entry
              in cases) {
            final RecoverAccessHarness harness = RecoverAccessHarness();
            addTearDown(harness.dispose);
            harness.enterEmail('maya@example.com');
            await harness.controller.sendRecoveryEmail();

            harness.transport.enqueueJson(
              entry.status,
              body: errorJson(
                code: entry.code,
                message: 'Bad recovery request.',
              ),
            );
            harness.auth.setIdentity(_verifiedMaya);
            await harness.settle();

            expect(
              harness.controller.errorMessage,
              contains(entry.contains),
              reason: 'status ${entry.status}',
            );
            expect(
              harness.controller.canRetry,
              entry.retryable,
              reason: 'status ${entry.status}',
            );
            expect(
              harness.controller.failedAction,
              entry.retryable ? RecoveryFailedAction.complete : isNull,
              reason: 'status ${entry.status}',
            );
            expect(harness.auth.signOutCount, 0);
            expect(harness.controller.takeCompletionFeedback(), isNull);

            harness.advance(30);
            expect(
              harness.controller.canResend,
              isTrue,
              reason: 'status ${entry.status} keeps the resend path reachable',
            );
          }
        },
      );

      test(
        'shows cooldown when C-005 is throttled, then re-enables retry',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          harness.transport.enqueueJson(
            429,
            body: errorJson(
              code: 'too_many_requests',
              message: 'Slow down.',
              retryAfterSeconds: 20,
            ),
          );
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(harness.controller.isCompletionLimited, isTrue);
          expect(harness.controller.isThrottled, isTrue);
          expect(harness.controller.limitRemainingSeconds, 20);
          expect(harness.controller.errorMessage, isNull);
          expect(harness.controller.canRetry, isFalse);

          harness.advance(20);
          expect(harness.controller.isLimited, isFalse);
          expect(harness.controller.errorKind, RecoveryErrorKind.complete);
          expect(
            harness.controller.errorMessage,
            contains('Recovery is available again'),
          );
          expect(harness.controller.canRetry, isTrue);

          harness.transport.enqueue(recoveryNoContentResponse());
          await harness.controller.retry();
          expect(harness.controller.takeCompletionFeedback(), isNotNull);
          expect(harness.transport.requests, hasLength(2));
        },
      );

      test('locks C-005 completion for a lockout retry-after', () async {
        final RecoverAccessHarness harness = RecoverAccessHarness();
        addTearDown(harness.dispose);
        harness.enterEmail('maya@example.com');
        await harness.controller.sendRecoveryEmail();

        harness.transport.enqueueJson(
          429,
          body: errorJson(
            code: 'recovery_locked',
            message: 'Locked.',
            retryAfterSeconds: 30,
          ),
        );
        harness.auth.setIdentity(_verifiedMaya);
        await harness.settle();

        expect(harness.controller.isCompletionLimited, isTrue);
        expect(harness.controller.isLocked, isTrue);
        expect(harness.controller.isThrottled, isFalse);
        expect(harness.controller.limitRemainingSeconds, 30);
        expect(harness.controller.canRetry, isFalse);

        harness.advance(30);
        expect(harness.controller.isLimited, isFalse);
        expect(harness.controller.canRetry, isTrue);
      });

      test(
        'expired reset link keeps the credential unchanged and offers resend',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          harness.auth.assertionError = AuthGatewayException(
            AuthGatewayErrorCode.expiredActionCode,
          );
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(harness.controller.errorKind, RecoveryErrorKind.complete);
          expect(harness.controller.errorMessage, contains('expired'));
          expect(harness.controller.failedAction, isNull);
          expect(harness.controller.canRetry, isFalse);
          expect(harness.transport.requests, isEmpty);
          expect(harness.auth.signOutCount, 0);
          expect(harness.controller.takeCompletionFeedback(), isNull);

          harness.advance(30);
          expect(harness.controller.canResend, isTrue);

          // Resending issues a new link, so a later completed reset can finish.
          harness.auth.assertionError = null;
          harness.auth.setIdentity(null);
          await harness.controller.resendRecoveryEmail();
          expect(harness.controller.resendConfirmed, isTrue);
          harness.advance(30);
          harness.transport.enqueue(recoveryNoContentResponse());
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();
          expect(harness.controller.takeCompletionFeedback(), isNotNull);
          expect(harness.auth.signOutCount, 1);
        },
      );

      test(
        'throttled assertion retrieval becomes a completion cooldown',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          harness.auth.assertionError = AuthGatewayException(
            AuthGatewayErrorCode.tooManyRequests,
            retryAfterSeconds: 10,
          );
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(harness.controller.isCompletionLimited, isTrue);
          expect(harness.controller.isThrottled, isTrue);
          expect(harness.controller.limitRemainingSeconds, 10);
          expect(harness.controller.errorMessage, isNull);
          expect(harness.controller.canRetry, isFalse);

          harness.advance(10);
          expect(harness.controller.isLimited, isFalse);
          expect(harness.controller.errorMessage, isNotNull);
          expect(harness.controller.canRetry, isTrue);
        },
      );

      test(
        'ignores completion checks offline and resumes when back online',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.enterEmail('maya@example.com');
          await harness.controller.sendRecoveryEmail();

          harness.connectivity.setStatus(ConnectionStatus.offline);
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();
          expect(harness.transport.requests, isEmpty);
          expect(harness.auth.assertionStages, isEmpty);
          expect(harness.controller.takeCompletionFeedback(), isNull);

          harness.connectivity.setStatus(ConnectionStatus.online);
          harness.transport.enqueue(recoveryNoContentResponse());
          await harness.controller.checkRecoveryCompletion();
          expect(harness.transport.requests, hasLength(1));
          expect(harness.controller.takeCompletionFeedback(), isNotNull);
          expect(harness.auth.signOutCount, 1);
        },
      );

      test(
        'completion is unavailable before any recovery request is sent',
        () async {
          final RecoverAccessHarness harness = RecoverAccessHarness();
          addTearDown(harness.dispose);
          harness.auth.setIdentity(_verifiedMaya);
          await harness.settle();

          expect(harness.transport.requests, isEmpty);
          expect(harness.controller.isSent, isFalse);
          expect(harness.controller.takeCompletionFeedback(), isNull);
        },
      );
    },
  );
}
