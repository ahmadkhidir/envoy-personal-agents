import 'dart:async';

import 'package:envoy/app/app_routes.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'onboarding_test_harness.dart';

Future<void> _waitForRequest(OnboardingTestHarness harness) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    if (!harness.controller.isLoadingChecklist) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group(
    'Screen 11 onboarding controller (FEAT-012, FEAT-001, C-009, C-010)',
    () {
      test(
        'loads the C-009 checklist and maps each step completion state',
        () async {
          final OnboardingTestHarness harness = OnboardingTestHarness();
          addTearDown(harness.dispose);
          harness.transport.enqueueJson(
            200,
            body: onboardingStateJson(
              steps: <String, bool>{
                'ownerProfile': true,
                'agentControls': true,
              },
            ),
          );

          await harness.controller.loadChecklist();

          expect(harness.controller.loadIssue, isNull);
          expect(harness.controller.hasLoadedOnce, isTrue);
          expect(harness.controller.isEmptyChecklist, isFalse);
          expect(harness.controller.hasAnyStepState, isTrue);
          expect(harness.controller.steps, OnboardingStepKey.values);
          expect(harness.controller.completedCount, 2);
          expect(harness.controller.totalSteps, 5);
          expect(
            harness.controller.isStepComplete(OnboardingStepKey.ownerProfile),
            isTrue,
          );
          expect(
            harness.controller.isStepComplete(OnboardingStepKey.agentControls),
            isTrue,
          );
          expect(
            harness.controller.isStepComplete(OnboardingStepKey.memory),
            isFalse,
          );
          expect(harness.controller.isAllComplete, isFalse);
          expect(harness.controller.canStartSetup, isTrue);
          expect(harness.controller.canContinue, isTrue);

          expect(harness.transport.requests, hasLength(1));
          final CoreHttpRequest request = harness.transport.requests.single;
          expect(request.method, CoreHttpMethod.get);
          expect(request.uri.path, '/v1/account/onboarding');
          expect(request.headers['X-Correlation-Id'], 'corr-onboarding-test');
          expect(request.headers['Authorization'], 'Bearer access-onboarding');
        },
      );

      test('empty checklist state declares Start setup opening Agent Controls '
          'and each step maps to its declared AppRoutes target', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(200, body: onboardingEmptyStateJson());

        await harness.controller.loadChecklist();

        expect(harness.controller.loadIssue, isNull);
        expect(harness.controller.hasLoadedOnce, isTrue);
        expect(harness.controller.hasAnyStepState, isFalse);
        expect(harness.controller.isEmptyChecklist, isTrue);
        expect(harness.controller.completedCount, 0);
        expect(harness.controller.isAllComplete, isFalse);
        expect(
          harness.controller.startSetupDestination,
          AppRoutes.agentControls,
        );
        expect(
          harness.controller.destinationForStep(OnboardingStepKey.ownerProfile),
          AppRoutes.ownerProfile,
        );
        expect(
          harness.controller.destinationForStep(
            OnboardingStepKey.agentControls,
          ),
          AppRoutes.agentControls,
        );
        expect(
          harness.controller.destinationForStep(OnboardingStepKey.memory),
          AppRoutes.memory,
        );
        expect(
          harness.controller.destinationForStep(
            OnboardingStepKey.friendConnections,
          ),
          AppRoutes.friendConnections,
        );
        expect(
          harness.controller.destinationForStep(
            OnboardingStepKey.paymentMethods,
          ),
          AppRoutes.paymentMethods,
        );
      });

      test('a missing step state becomes a per-step error that retries without '
          'disturbing other steps', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: onboardingStateJson(
            steps: <String, bool>{'ownerProfile': true},
            omit: <String>{'memory'},
          ),
        );

        await harness.controller.loadChecklist();

        expect(harness.controller.hasAnyStepState, isTrue);
        expect(
          harness.controller.isStepError(OnboardingStepKey.memory),
          isTrue,
        );
        expect(
          harness.controller.isStepError(OnboardingStepKey.ownerProfile),
          isFalse,
        );
        expect(
          harness.controller.hasStepState(OnboardingStepKey.agentControls),
          isTrue,
        );
        expect(
          harness.controller.isStepComplete(OnboardingStepKey.ownerProfile),
          isTrue,
        );
        expect(
          harness.controller.canRetryStep(OnboardingStepKey.memory),
          isTrue,
        );
        expect(harness.controller.canNavigateSteps, isTrue);
        expect(harness.controller.isAllComplete, isFalse);

        harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
        await harness.controller.retryStep(OnboardingStepKey.memory);

        expect(
          harness.controller.isStepError(OnboardingStepKey.memory),
          isFalse,
        );
        expect(harness.controller.isAllComplete, isTrue);
        expect(harness.transport.requests, hasLength(2));
        expect(
          harness.transport.requests.last.uri.path,
          '/v1/account/onboarding',
        );
      });

      test('retrying one step is refused while another retry is in flight and '
          'non-errored steps cannot be retried', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(
          200,
          body: onboardingStateJson(omit: <String>{'memory'}),
        );
        await harness.controller.loadChecklist();

        expect(
          harness.controller.canRetryStep(OnboardingStepKey.ownerProfile),
          isFalse,
        );
        await harness.controller.retryStep(OnboardingStepKey.ownerProfile);
        expect(harness.transport.requests, hasLength(1));

        final Completer<void> gate = Completer<void>();
        harness.transport.handler = (CoreHttpRequest request, int index) async {
          await gate.future;
          return jsonResponse(200, onboardingAllCompleteJson());
        };
        final Future<void> retry = harness.controller.retryStep(
          OnboardingStepKey.memory,
        );
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.isLoadingChecklist, isTrue);
        expect(
          harness.controller.canRetryStep(OnboardingStepKey.memory),
          isFalse,
        );
        await harness.controller.retryStep(OnboardingStepKey.memory);
        expect(harness.transport.requests, hasLength(2));

        gate.complete();
        await retry;
        expect(harness.controller.isAllComplete, isTrue);
        expect(harness.transport.requests, hasLength(2));
      });

      test('checklist load failures stay inline, keep Continue available, and '
          'retry recovers', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);

        harness.transport.enqueue(
          CoreHttpResponse(statusCode: 500, body: 'not-json'),
        );
        await harness.controller.loadChecklist();
        expect(
          harness.controller.loadIssue?.kind,
          OnboardingIssueKind.unexpectedResponse,
        );
        expect(harness.controller.hasLoadedOnce, isFalse);
        expect(harness.controller.hasAnyStepState, isFalse);
        expect(harness.controller.isEmptyChecklist, isFalse);
        expect(harness.controller.canContinue, isTrue);

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          throw const CoreTransportException(message: 'offline');
        };
        await harness.controller.loadChecklist();
        expect(harness.controller.loadIssue?.kind, OnboardingIssueKind.network);
        expect(harness.controller.canContinue, isTrue);

        harness.transport.handler = null;
        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.loadChecklist();
        expect(
          harness.controller.loadIssue?.kind,
          OnboardingIssueKind.serviceUnavailable,
        );

        harness.transport.enqueueJson(403, body: coreErrorBody(403));
        await harness.controller.loadChecklist();
        expect(
          harness.controller.loadIssue?.kind,
          OnboardingIssueKind.permissionDenied,
        );

        harness.transport.enqueueJson(
          429,
          body: <String, Object?>{
            'code': 'too_many_requests',
            'message': 'Slow down.',
            'retryAfterSeconds': 12,
          },
        );
        await harness.controller.loadChecklist();
        expect(
          harness.controller.loadIssue?.kind,
          OnboardingIssueKind.throttled,
        );
        expect(harness.controller.loadIssue?.retryAfterSeconds, 12);

        harness.transport.handler = null;
        harness.transport.enqueueJson(
          200,
          body: onboardingStateJson(
            steps: <String, bool>{'ownerProfile': true},
          ),
        );
        await harness.controller.loadChecklist();
        expect(harness.controller.loadIssue, isNull);
        expect(harness.controller.hasLoadedOnce, isTrue);
        expect(harness.controller.completedCount, 1);
        expect(harness.controller.canContinue, isTrue);

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          return jsonResponse(401, coreErrorBody(401));
        };
        await harness.controller.loadChecklist();
        expect(
          harness.controller.loadIssue?.kind,
          OnboardingIssueKind.unauthorized,
        );
        expect(harness.controller.canContinue, isTrue);
      });

      test(
        'completion records C-009 onboarding, accepts the Account projection, '
        'and blocks duplicate submissions',
        () async {
          final OnboardingTestHarness harness = OnboardingTestHarness();
          addTearDown(harness.dispose);
          final Completer<void> gate = Completer<void>();
          harness.transport.handler =
              (CoreHttpRequest request, int index) async {
                await gate.future;
                return jsonResponse(200, onboardingCompletedAccountJson());
              };

          final Future<void> first = harness.controller.completeOnboarding();
          await Future<void>.delayed(Duration.zero);
          expect(harness.controller.isCompleting, isTrue);
          expect(harness.controller.canContinue, isFalse);
          expect(harness.controller.isCompleted, isFalse);

          await harness.controller.completeOnboarding();
          expect(harness.transport.requests, hasLength(1));

          gate.complete();
          await first;

          expect(harness.controller.isCompleting, isFalse);
          expect(harness.controller.isCompleted, isTrue);
          expect(harness.controller.completeIssue, isNull);
          expect(harness.controller.canContinue, isFalse);
          expect(
            harness.controller.onboardingCompletedAt,
            DateTime.utc(2026, 12, 30, 10),
          );
          expect(harness.controller.completedAccount?.id, 'acc_1');

          final CoreHttpRequest request = harness.transport.requests.single;
          expect(request.method, CoreHttpMethod.post);
          expect(request.uri.path, '/v1/account/onboarding');
          expect(request.headers['X-Correlation-Id'], 'corr-onboarding-test');

          await harness.controller.completeOnboarding();
          expect(harness.transport.requests, hasLength(1));
        },
      );

      test('completion failure stays inline and never confirms onboarding '
          'optimistically', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness();
        addTearDown(harness.dispose);

        harness.transport.enqueueJson(500, body: coreErrorBody(500));
        await harness.controller.completeOnboarding();
        expect(
          harness.controller.completeIssue?.kind,
          OnboardingIssueKind.serviceUnavailable,
        );
        expect(harness.controller.isCompleted, isFalse);
        expect(harness.controller.isCompleting, isFalse);
        expect(harness.controller.canContinue, isTrue);

        harness.transport.handler = (CoreHttpRequest request, int index) async {
          throw const CoreTransportException(message: 'offline');
        };
        await harness.controller.completeOnboarding();
        expect(
          harness.controller.completeIssue?.kind,
          OnboardingIssueKind.network,
        );
        expect(harness.controller.isCompleted, isFalse);

        harness.transport.handler = null;
        harness.transport.enqueueJson(403, body: coreErrorBody(403));
        await harness.controller.completeOnboarding();
        expect(
          harness.controller.completeIssue?.kind,
          OnboardingIssueKind.permissionDenied,
        );

        // A 200 Account projection without onboardingCompletedAt cannot confirm
        // the server-owned completion.
        harness.transport.enqueueJson(200, body: accountJson());
        await harness.controller.completeOnboarding();
        expect(
          harness.controller.completeIssue?.kind,
          OnboardingIssueKind.unexpectedResponse,
        );
        expect(harness.controller.isCompleted, isFalse);

        harness.transport.enqueueJson(
          200,
          body: onboardingCompletedAccountJson(),
        );
        await harness.controller.completeOnboarding();
        expect(harness.controller.completeIssue, isNull);
        expect(harness.controller.isCompleted, isTrue);
      });

      test(
        'completing without a checklist load still calls C-009 once',
        () async {
          final OnboardingTestHarness harness = OnboardingTestHarness();
          addTearDown(harness.dispose);
          harness.transport.enqueueJson(
            200,
            body: onboardingCompletedAccountJson(),
          );

          await harness.controller.completeOnboarding();

          expect(harness.controller.isCompleted, isTrue);
          expect(harness.transport.requests, hasLength(1));
          expect(harness.transport.requests.single.method, CoreHttpMethod.post);
        },
      );

      test(
        'offline disables setup navigation and completion while keeping the '
        'cached checklist, and reconnect refreshes before enabling writes',
        () async {
          final OnboardingTestHarness harness = OnboardingTestHarness();
          addTearDown(harness.dispose);
          harness.transport.enqueueJson(
            200,
            body: onboardingStateJson(
              steps: <String, bool>{'ownerProfile': true},
            ),
          );
          await harness.controller.loadChecklist();
          expect(harness.controller.canNavigateSteps, isTrue);
          expect(harness.controller.canStartSetup, isTrue);
          expect(harness.controller.canContinue, isTrue);
          expect(harness.controller.completedCount, 1);

          harness.connectivity.setStatus(ConnectionStatus.offline);
          expect(harness.controller.isOffline, isTrue);
          expect(harness.controller.canNavigateSteps, isFalse);
          expect(harness.controller.canStartSetup, isFalse);
          expect(harness.controller.canContinue, isFalse);
          expect(harness.controller.hasAnyStepState, isTrue);
          expect(harness.controller.completedCount, 1);

          await harness.controller.completeOnboarding();
          await harness.controller.loadChecklist();
          expect(harness.transport.requests, hasLength(1));

          harness.transport.enqueueJson(200, body: onboardingAllCompleteJson());
          harness.connectivity.setStatus(ConnectionStatus.online);
          await _waitForRequest(harness);
          expect(harness.transport.requests, hasLength(2));
          expect(harness.controller.isOffline, isFalse);
          expect(harness.controller.isAllComplete, isTrue);
          expect(harness.controller.canNavigateSteps, isTrue);
          expect(harness.controller.canContinue, isTrue);
        },
      );

      test('starting offline makes no request, then reconnecting loads the '
          'checklist', () async {
        final OnboardingTestHarness harness = OnboardingTestHarness(
          connection: ConnectionStatus.offline,
        );
        addTearDown(harness.dispose);

        expect(harness.controller.isOffline, isTrue);
        expect(harness.controller.canContinue, isFalse);
        await harness.controller.loadChecklist();
        expect(harness.transport.requests, isEmpty);

        harness.transport.enqueueJson(200, body: onboardingEmptyStateJson());
        harness.connectivity.setStatus(ConnectionStatus.online);
        await _waitForRequest(harness);
        expect(harness.transport.requests, hasLength(1));
        expect(harness.controller.hasLoadedOnce, isTrue);
        expect(harness.controller.isEmptyChecklist, isTrue);
        expect(harness.controller.canStartSetup, isTrue);
        expect(harness.controller.canContinue, isTrue);
      });
    },
  );
}
