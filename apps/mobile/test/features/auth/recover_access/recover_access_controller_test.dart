import 'dart:async';

import 'package:envoy/core/auth/auth.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/auth/recover_access/recover_access.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/network/fake_core_transport.dart';
import 'recover_access_test_harness.dart';

void main() {
  group('Screen 17 recover access controller (FEAT-014, C-005, Flow 7)', () {
    test('validates the recovery email before calling the Authentication '
        'Service and clears feedback on edit', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
      addTearDown(harness.dispose);

      await harness.controller.sendRecoveryEmail('   ');
      expect(harness.controller.emailIssue, RecoverAccessTextIssue.required);
      expect(harness.controller.sendIssue, isNull);
      expect(harness.auth.resetAttempts, 0);
      expect(harness.transport.requests, isEmpty);

      await harness.controller.sendRecoveryEmail('not-an-email');
      expect(harness.controller.emailIssue, RecoverAccessTextIssue.invalid);
      expect(harness.auth.resetAttempts, 0);

      harness.controller.clearFeedback();
      expect(harness.controller.emailIssue, isNull);
    });

    test('requests recovery through AuthGateway and shows the same accepted '
        'state whether or not an account exists (FEAT-014)', () async {
      final RecoverAccessTestHarness known = RecoverAccessTestHarness();
      final RecoverAccessTestHarness unknown = RecoverAccessTestHarness();
      addTearDown(known.dispose);
      addTearDown(unknown.dispose);

      await known.controller.sendRecoveryEmail(' maya@example.com ');
      await unknown.controller.sendRecoveryEmail('nobody@example.com');

      for (final RecoverAccessTestHarness harness in <RecoverAccessTestHarness>[
        known,
        unknown,
      ]) {
        expect(harness.controller.stage, RecoverAccessStage.sent);
        expect(harness.controller.completed, isFalse);
        expect(harness.controller.sendIssue, isNull);
        expect(harness.controller.completing, isFalse);
        expect(harness.controller.cooldownRemainingSeconds, 30);
        expect(harness.controller.isResendThrottled, isTrue);
        expect(harness.controller.canResend, isFalse);
        expect(harness.transport.requests, isEmpty);
      }
      expect(known.controller.submittedEmail, 'maya@example.com');
      expect(unknown.controller.submittedEmail, 'nobody@example.com');
      expect(known.auth.passwordResetEmails, <String>['maya@example.com']);
      expect(unknown.auth.passwordResetEmails, <String>['nobody@example.com']);
    });

    test('submitting disables the send action and prevents duplicate requests '
        'while the reset request is in flight', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
      addTearDown(harness.dispose);
      final Completer<void> gate = Completer<void>();
      harness.auth.resetGate = gate;

      final Future<void> first = harness.controller.sendRecoveryEmail(
        'maya@example.com',
      );
      expect(harness.controller.sending, isTrue);
      expect(harness.controller.submitting, isTrue);
      expect(harness.controller.canSend, isFalse);

      await harness.controller.sendRecoveryEmail('maya@example.com');
      expect(harness.auth.resetAttempts, 1);
      expect(harness.controller.sending, isTrue);

      gate.complete();
      await first;
      expect(harness.controller.stage, RecoverAccessStage.sent);
      expect(harness.controller.sending, isFalse);
      expect(harness.controller.submitting, isFalse);
      expect(harness.controller.canResend, isFalse);
      expect(harness.auth.resetAttempts, 1);
    });

    testWidgets(
      'successful send starts resend cooldown, resend invalidates the '
      'previous link, and resend throttle waits for the server retry-after',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          resendCooldownSeconds: 2,
        );
        addTearDown(harness.dispose);

        await harness.controller.sendRecoveryEmail('maya@example.com');
        expect(harness.controller.cooldownRemainingSeconds, 2);
        expect(harness.controller.isResendThrottled, isTrue);
        expect(harness.controller.canResend, isFalse);

        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.resetAttempts, 1);

        await tester.pump(const Duration(seconds: 1));
        expect(harness.controller.cooldownRemainingSeconds, 1);
        expect(harness.controller.canResend, isFalse);
        await tester.pump(const Duration(seconds: 1));
        expect(harness.controller.cooldownRemainingSeconds, 0);
        expect(harness.controller.isResendThrottled, isFalse);
        expect(harness.controller.canResend, isTrue);

        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.resetAttempts, 2);
        expect(harness.controller.resendIssue, isNull);
        expect(harness.controller.cooldownRemainingSeconds, 2);

        await tester.pump(const Duration(seconds: 2));
        expect(harness.controller.canResend, isTrue);
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 7,
        );
        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.resetAttempts, 3);
        expect(harness.controller.resendIssue, isNull);
        expect(harness.controller.cooldownRemainingSeconds, 7);
        expect(harness.controller.isResendThrottled, isTrue);
        expect(harness.controller.canResend, isFalse);

        await tester.pump(const Duration(seconds: 7));
        expect(harness.controller.cooldownRemainingSeconds, 0);
        expect(harness.controller.isResendThrottled, isFalse);
        expect(harness.controller.canResend, isTrue);

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.network,
        );
        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.resetAttempts, 4);
        expect(
          harness.controller.resendIssue?.kind,
          RecoverAccessIssueKind.network,
        );
        expect(harness.controller.stage, RecoverAccessStage.sent);

        harness.auth.passwordResetError = null;
        await harness.controller.resendRecoveryEmail();
        expect(harness.auth.resetAttempts, 5);
        expect(harness.controller.resendIssue, isNull);
        expect(harness.controller.cooldownRemainingSeconds, 2);
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets(
      'send throttle shows cooldown, disables send until expiry, then '
      'allows a new request',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          resendCooldownSeconds: 3,
        );
        addTearDown(harness.dispose);
        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
          retryAfterSeconds: 5,
        );

        await harness.controller.sendRecoveryEmail('maya@example.com');
        expect(harness.controller.stage, RecoverAccessStage.form);
        expect(harness.controller.isSendThrottled, isTrue);
        expect(harness.controller.sendIssue, isNull);
        expect(harness.controller.cooldownRemainingSeconds, 5);
        expect(harness.controller.canSend, isFalse);

        await harness.controller.sendRecoveryEmail('maya@example.com');
        expect(harness.auth.resetAttempts, 1);

        await tester.pump(const Duration(seconds: 5));
        expect(harness.controller.cooldownRemainingSeconds, 0);
        expect(harness.controller.isSendThrottled, isFalse);
        expect(harness.controller.canSend, isTrue);

        harness.auth.passwordResetError = AuthGatewayException(
          AuthGatewayErrorCode.tooManyRequests,
        );
        await harness.controller.sendRecoveryEmail('maya@example.com');
        expect(harness.controller.cooldownRemainingSeconds, 3);
        expect(harness.controller.canSend, isFalse);
        await tester.pump(const Duration(seconds: 3));
        expect(harness.controller.canSend, isTrue);
      },
    );

    test(
      'send failures stay inline with retry and no credential changes',
      () async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);

        for (final AuthGatewayException error in <AuthGatewayException>[
          AuthGatewayException(AuthGatewayErrorCode.network),
          AuthGatewayException(AuthGatewayErrorCode.invalidEmail),
          AuthGatewayException(AuthGatewayErrorCode.unknown),
        ]) {
          harness.auth.passwordResetError = error;
          await harness.controller.sendRecoveryEmail('maya@example.com');
          expect(harness.controller.stage, RecoverAccessStage.form);
          expect(harness.controller.sending, isFalse);
          if (error.code == AuthGatewayErrorCode.invalidEmail) {
            expect(
              harness.controller.emailIssue,
              RecoverAccessTextIssue.invalid,
            );
          } else {
            expect(harness.controller.sendIssue, isNotNull);
          }
          expect(harness.transport.requests, isEmpty);
        }

        harness.auth.passwordResetError = null;
        harness.controller.clearFeedback();
        await harness.controller.sendRecoveryEmail('maya@example.com');
        expect(harness.controller.stage, RecoverAccessStage.sent);
        expect(harness.controller.sendIssue, isNull);
      },
    );

    test('completeRecovery obtains a fresh recovery assertion, calls C-005, '
        'revokes existing Core sessions and devices, and returns completed '
        '(FEAT-014)', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
        initialSession: recoveryTestSession(),
      );
      addTearDown(harness.dispose);
      final List<CoreSessionChange> changes = <CoreSessionChange>[];
      final StreamSubscription<CoreSessionChange> subscription = harness
          .sessionManager
          .changes
          .listen(changes.add);
      addTearDown(subscription.cancel);
      expect(harness.sessionManager.isAuthenticated, isTrue);

      await harness.controller.sendRecoveryEmail('maya@example.com');
      harness.transport.enqueue(noContentResponse(204));
      await harness.controller.completeRecovery();

      expect(harness.controller.stage, RecoverAccessStage.completed);
      expect(harness.controller.completed, isTrue);
      expect(harness.controller.completing, isFalse);
      expect(harness.controller.completionIssue, isNull);
      expect(harness.auth.assertionStages, <AuthContinuationStage>[
        AuthContinuationStage.recovery,
      ]);
      expect(harness.auth.assertionForceRefresh, <bool>[true]);
      expect(harness.auth.signOutCount, 1);
      expect(harness.sessionManager.isAuthenticated, isFalse);
      expect(changes.last.kind, CoreSessionChangeKind.revoked);
      expect(changes.last.reason, CoreSessionEndReason.recoveryCompleted);

      expect(harness.transport.requests, hasLength(1));
      final CoreHttpRequest request = harness.transport.requests.single;
      expect(request.method, CoreHttpMethod.post);
      expect(request.uri.path, '/v1/auth/recovery/complete');
      expect(request.headers['X-Correlation-Id'], 'corr-recover-test');
      expect(jsonBodyOf(request), <String, Object?>{
        'identityAssertion': 'assertion:recovery:1',
      });
    });

    test('completion refuses without a fresh identity assertion and revokes '
        'nothing', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
        identity: null,
        initialSession: recoveryTestSession(),
      );
      addTearDown(harness.dispose);

      await harness.controller.sendRecoveryEmail('maya@example.com');
      await harness.controller.completeRecovery();

      expect(harness.controller.stage, RecoverAccessStage.sent);
      expect(
        harness.controller.completionIssue?.kind,
        RecoverAccessIssueKind.identityUnavailable,
      );
      expect(harness.auth.assertionStages, isEmpty);
      expect(harness.transport.requests, isEmpty);
      expect(harness.auth.signOutCount, 0);
      expect(harness.sessionManager.isAuthenticated, isTrue);
    });

    test(
      'C-005 failure keeps the reset confirmed, leaves the Core session, and '
      'retries to completion',
      () async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
          initialSession: recoveryTestSession(),
        );
        addTearDown(harness.dispose);
        await harness.controller.sendRecoveryEmail('maya@example.com');

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.completeRecovery();
        expect(harness.controller.stage, RecoverAccessStage.sent);
        expect(
          harness.controller.completionIssue?.kind,
          RecoverAccessIssueKind.serviceUnavailable,
        );
        expect(harness.controller.completing, isFalse);
        expect(harness.controller.canCompleteRecovery, isTrue);
        expect(harness.auth.signOutCount, 0);
        expect(harness.sessionManager.isAuthenticated, isTrue);

        harness.transport.enqueue(noContentResponse(204));
        await harness.controller.completeRecovery();
        expect(harness.controller.stage, RecoverAccessStage.completed);
        expect(harness.controller.completionIssue, isNull);
        expect(harness.sessionManager.isAuthenticated, isFalse);
        expect(harness.transport.requests, hasLength(2));
      },
    );

    test('C-005 network, protocol, conflict, unauthorized, and assertion '
        'failures map to inline categories without revoking locally', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
        initialSession: recoveryTestSession(),
      );
      addTearDown(harness.dispose);
      await harness.controller.sendRecoveryEmail('maya@example.com');

      harness.transport.handler = (CoreHttpRequest request, int index) async {
        throw const CoreTransportException(message: 'offline');
      };
      await harness.controller.completeRecovery();
      expect(
        harness.controller.completionIssue?.kind,
        RecoverAccessIssueKind.network,
      );
      expect(harness.sessionManager.isAuthenticated, isTrue);

      harness.transport.handler = (CoreHttpRequest request, int index) async {
        return CoreHttpResponse(
          statusCode: 500,
          headers: const <String, String>{'content-type': 'application/json'},
          body: 'not-json',
        );
      };
      await harness.controller.completeRecovery();
      expect(
        harness.controller.completionIssue?.kind,
        RecoverAccessIssueKind.unexpectedResponse,
      );

      harness.transport.handler = null;
      for (final ({int status, RecoverAccessIssueKind kind}) failure
          in <({int status, RecoverAccessIssueKind kind})>[
            (status: 401, kind: RecoverAccessIssueKind.identityUnavailable),
            (status: 409, kind: RecoverAccessIssueKind.completionFailed),
            (status: 404, kind: RecoverAccessIssueKind.completionFailed),
          ]) {
        harness.transport.enqueueJson(
          failure.status,
          body: coreErrorBody(failure.status),
        );
        await harness.controller.completeRecovery();
        expect(
          harness.controller.completionIssue?.kind,
          failure.kind,
          reason: 'status ${failure.status}',
        );
        expect(harness.sessionManager.isAuthenticated, isTrue);
      }

      harness.auth.assertionError = AuthGatewayException(
        AuthGatewayErrorCode.network,
      );
      await harness.controller.completeRecovery();
      expect(
        harness.controller.completionIssue?.kind,
        RecoverAccessIssueKind.network,
      );

      harness.auth.assertionError = AuthGatewayException(
        AuthGatewayErrorCode.noCurrentIdentity,
      );
      await harness.controller.completeRecovery();
      expect(
        harness.controller.completionIssue?.kind,
        RecoverAccessIssueKind.identityUnavailable,
      );
      expect(harness.auth.signOutCount, 0);
      expect(harness.sessionManager.isAuthenticated, isTrue);
    });

    testWidgets(
      'C-005 throttle shows remaining retry-after and disables completion '
      'until it expires',
      (WidgetTester tester) async {
        final RecoverAccessTestHarness harness = RecoverAccessTestHarness();
        addTearDown(harness.dispose);
        await harness.controller.sendRecoveryEmail('maya@example.com');
        harness.transport.enqueueJson(
          429,
          body: coreErrorBody(429, retryAfterSeconds: 4),
        );

        await harness.controller.completeRecovery();
        expect(
          harness.controller.completionIssue?.kind,
          RecoverAccessIssueKind.throttled,
        );
        expect(harness.controller.completionIssue?.retryAfterSeconds, 4);
        expect(harness.controller.completionCooldownRemainingSeconds, 4);
        expect(harness.controller.canCompleteRecovery, isFalse);

        await harness.controller.completeRecovery();
        expect(harness.transport.requests, hasLength(1));

        await tester.pump(const Duration(seconds: 4));
        expect(harness.controller.completionCooldownRemainingSeconds, 0);
        expect(harness.controller.completionIssue, isNull);
        expect(harness.controller.canCompleteRecovery, isTrue);
      },
    );

    test('offline disables send, resend, and completion without losing the '
        'local email draft and recovers on reconnect', () async {
      final RecoverAccessTestHarness harness = RecoverAccessTestHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);

      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.canSend, isFalse);
      await harness.controller.sendRecoveryEmail('maya@example.com');
      expect(harness.auth.resetAttempts, 0);
      expect(harness.controller.emailIssue, isNull);

      harness.connectivity.setStatus(ConnectionStatus.online);
      expect(harness.controller.isOffline, isFalse);
      expect(harness.controller.canSend, isTrue);

      await harness.controller.sendRecoveryEmail('maya@example.com');
      expect(harness.controller.stage, RecoverAccessStage.sent);

      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.canResend, isFalse);
      expect(harness.controller.canCompleteRecovery, isFalse);
      await harness.controller.completeRecovery();
      expect(harness.transport.requests, isEmpty);

      harness.connectivity.setStatus(ConnectionStatus.online);
      expect(harness.controller.isOffline, isFalse);
      expect(harness.controller.canCompleteRecovery, isTrue);
    });
  });
}
