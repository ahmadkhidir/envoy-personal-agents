import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/onboarding/onboarding.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'onboarding_test_harness.dart';

void main() {
  group('OnboardingController checklist state (C-009, Screen 11)', () {
    test(
      'loads the checklist and personal agent with correlation and auth, maps '
      'step completion, and exposes declared route targets',
      () async {
        final OnboardingHarness harness = OnboardingHarness(
          steps: onboardingStepsJson(ownerProfile: true, memory: true),
          onboardingCompletedAt: '2026-12-29T09:30:00.000Z',
        );
        addTearDown(harness.dispose);

        await harness.controller.initialize();

        expect(harness.transport.requests, hasLength(2));
        final CoreHttpRequest checklistRequest = harness
            .requestsFor(CoreHttpMethod.get, '/account/onboarding')
            .single;
        expect(checklistRequest.headers['Authorization'], 'Bearer access-1');
        expect(
          checklistRequest.headers['X-Correlation-Id'],
          'corr-onboarding-test',
        );
        final CoreHttpRequest agentRequest = harness
            .requestsFor(CoreHttpMethod.get, '/account/personal-agent')
            .single;
        expect(agentRequest.headers['Authorization'], 'Bearer access-1');
        expect(
          agentRequest.headers['X-Correlation-Id'],
          'corr-onboarding-test',
        );

        final OnboardingController controller = harness.controller;
        expect(controller.hasChecklistData, isTrue);
        expect(controller.isLoadingChecklist, isFalse);
        expect(controller.checklistError, isNull);
        expect(controller.isEmptyChecklist, isFalse);
        expect(controller.completedStepCount, 2);
        expect(controller.totalStepCount, 5);
        expect(controller.allStepsComplete, isFalse);
        expect(
          controller.onboardingCompletedAt,
          DateTime.utc(2026, 12, 29, 9, 30),
        );
        expect(
          controller.isStepComplete(OnboardingStepKey.ownerProfile),
          isTrue,
        );
        expect(controller.isStepComplete(OnboardingStepKey.memory), isTrue);
        expect(
          controller.isStepComplete(OnboardingStepKey.agentControls),
          isFalse,
        );
        expect(controller.isStepUnreadable(OnboardingStepKey.memory), isFalse);
        expect(controller.personalAgent, isNotNull);
        expect(controller.personalAgent!.status, PersonalAgentStatus.active);

        expect(controller.startSetupRoute, '/agent-controls');
        expect(
          controller.destinationForStep(OnboardingStepKey.ownerProfile),
          '/profile',
        );
        expect(
          controller.destinationForStep(OnboardingStepKey.agentControls),
          '/agent-controls',
        );
        expect(
          controller.destinationForStep(OnboardingStepKey.memory),
          '/memory',
        );
        expect(
          controller.destinationForStep(OnboardingStepKey.friendConnections),
          '/friends',
        );
        expect(
          controller.destinationForStep(OnboardingStepKey.paymentMethods),
          '/payments',
        );
      },
    );

    test('reports the empty checklist state and retries loading failures with '
        'typed messages', () async {
      final OnboardingHarness harness = OnboardingHarness(steps: const []);
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      final OnboardingController controller = harness.controller;
      expect(controller.isEmptyChecklist, isTrue);
      expect(controller.hasChecklistData, isFalse);
      expect(controller.hasLoadedChecklist, isTrue);
      expect(controller.checklistError, isNull);

      harness.checklistResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await controller.loadChecklist();
      expect(
        controller.checklistError,
        'The service is having trouble right now. Try again in a moment.',
      );
      expect(controller.isEmptyChecklist, isFalse);
      expect(controller.canRetryChecklist, isTrue);

      harness.checklistResponse = errorResponse(
        403,
        code: 'forbidden',
        message: 'You cannot view onboarding right now.',
      );
      await controller.loadChecklist();
      expect(
        controller.checklistError,
        'You cannot view onboarding right now.',
      );

      harness.checklistThrowsTransport = true;
      await controller.loadChecklist();
      expect(
        controller.checklistError,
        "Couldn't connect to Envoy. Check your connection and try again.",
      );
      harness.checklistThrowsTransport = false;
      harness.checklistResponse = jsonResponse(200, <String, Object?>{
        'unexpected': true,
      });
      await controller.loadChecklist();
      expect(
        controller.checklistError,
        'Envoy returned an unexpected response. Try again.',
      );

      harness.checklistResponse = null;
      harness.checklistBody = onboardingStateJson(
        steps: onboardingStepsJson(agentControls: true),
      );
      await controller.loadChecklist();
      expect(controller.checklistError, isNull);
      expect(controller.hasChecklistData, isTrue);
      expect(
        controller.isStepComplete(OnboardingStepKey.agentControls),
        isTrue,
      );
      expect(controller.isLoadingChecklist, isFalse);
    });

    test(
      'isolates an unreadable step, retries it without hiding other steps, and '
      'recovers when the step becomes readable',
      () async {
        final OnboardingHarness harness = OnboardingHarness(
          steps: <Map<String, Object?>>[
            <String, Object?>{'step': 'ownerProfile', 'complete': true},
            <String, Object?>{'step': 'memory', 'complete': false},
          ],
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        final OnboardingController controller = harness.controller;
        expect(
          controller.isStepUnreadable(OnboardingStepKey.agentControls),
          isTrue,
        );
        expect(
          controller.stepError(OnboardingStepKey.agentControls),
          contains('Agent Controls'),
        );
        expect(
          controller.isStepUnreadable(OnboardingStepKey.ownerProfile),
          isFalse,
        );
        expect(
          controller.isStepComplete(OnboardingStepKey.ownerProfile),
          isTrue,
        );
        expect(controller.allStepsComplete, isFalse);
        expect(
          controller.canRetryStep(OnboardingStepKey.agentControls),
          isTrue,
        );

        harness.checklistResponse = errorResponse(
          500,
          code: 'server_error',
          message: 'Down.',
        );
        await controller.retryStep(OnboardingStepKey.agentControls);
        expect(
          controller.stepError(OnboardingStepKey.agentControls),
          contains('Agent Controls'),
        );
        expect(
          controller.stepError(OnboardingStepKey.agentControls),
          contains('service is having trouble'),
        );
        expect(controller.checklistError, isNull);
        expect(
          controller.isStepComplete(OnboardingStepKey.ownerProfile),
          isTrue,
        );
        expect(
          controller.canRetryStep(OnboardingStepKey.agentControls),
          isTrue,
        );
        expect(
          controller.isRetryingStep(OnboardingStepKey.agentControls),
          isFalse,
        );

        harness.checklistResponse = null;
        harness.checklistBody = onboardingStateJson(
          steps: onboardingAllCompleteStepsJson(),
        );
        await controller.retryStep(OnboardingStepKey.agentControls);
        expect(
          controller.isStepUnreadable(OnboardingStepKey.agentControls),
          isFalse,
        );
        expect(controller.stepError(OnboardingStepKey.agentControls), isNull);
        expect(controller.allStepsComplete, isTrue);
      },
    );
  });

  group('OnboardingController completion (C-009, FEAT-012)', () {
    test(
      'records onboarding completion once while submitting and returns Owner '
      'Sessions as the next route',
      () async {
        final OnboardingHarness harness = OnboardingHarness(
          steps: onboardingAllCompleteStepsJson(),
        );
        addTearDown(harness.dispose);
        await harness.controller.initialize();

        final Completer<CoreHttpResponse> completer =
            Completer<CoreHttpResponse>();
        harness.completeHandler = (CoreHttpRequest request) => completer.future;

        final Future<void> first = harness.controller.completeOnboarding();
        await pumpEventQueue();
        expect(harness.controller.isCompleting, isTrue);
        expect(harness.controller.canComplete, isFalse);
        expect(
          harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
          hasLength(1),
        );

        await harness.controller.completeOnboarding();
        expect(
          harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
          hasLength(1),
        );

        completer.complete(
          jsonResponse(
            200,
            accountJson(onboardingCompletedAt: '2026-12-29T10:00:00.000Z'),
          ),
        );
        await first;

        final OnboardingController controller = harness.controller;
        expect(controller.isCompleting, isFalse);
        expect(controller.canComplete, isTrue);
        expect(controller.completionError, isNull);
        expect(controller.completion, isNotNull);
        expect(controller.completion!.nextRoute, '/sessions');
        expect(
          controller.completion!.account.onboardingCompletedAt,
          DateTime.utc(2026, 12, 29, 10),
        );
        expect(
          controller.onboardingCompletedAt,
          DateTime.utc(2026, 12, 29, 10),
        );

        final CoreHttpRequest request = harness
            .requestsFor(CoreHttpMethod.post, '/account/onboarding')
            .single;
        expect(request.headers['Authorization'], 'Bearer access-1');
        expect(request.headers['X-Correlation-Id'], 'corr-onboarding-test');
        expect(request.body, isNull);
      },
    );

    test('maps server, throttle, permission, transport, and protocol failures '
        'without recording completion, and retries successfully', () async {
      final OnboardingHarness harness = OnboardingHarness();
      addTearDown(harness.dispose);
      await harness.controller.initialize();
      final OnboardingController controller = harness.controller;

      harness.completeResponse = errorResponse(
        500,
        code: 'server_error',
        message: 'Down.',
      );
      await controller.completeOnboarding();
      expect(controller.completion, isNull);
      expect(
        controller.completionError,
        'The service is having trouble right now. Try again in a moment.',
      );
      expect(controller.completionErrorRetryable, isTrue);
      expect(controller.canComplete, isTrue);

      harness.completeResponse = errorResponse(
        429,
        code: 'throttled',
        message: 'Slow down.',
        retryAfterSeconds: 7,
      );
      await controller.completeOnboarding();
      expect(
        controller.completionError,
        'Too many attempts. Try again in 7 seconds.',
      );
      expect(controller.completionErrorRetryable, isTrue);

      harness.completeResponse = errorResponse(
        403,
        code: 'agent_unavailable',
        message: 'Your personal agent is not ready yet. Try again shortly.',
      );
      await controller.completeOnboarding();
      expect(
        controller.completionError,
        'Your personal agent is not ready yet. Try again shortly.',
      );
      expect(controller.completionErrorRetryable, isFalse);

      harness.completeResponse = errorResponse(
        403,
        code: 'legal_gate_required',
        message: '',
      );
      await controller.completeOnboarding();
      expect(
        controller.completionError,
        "You don't have permission to finish onboarding right now.",
      );
      expect(controller.completionErrorRetryable, isFalse);

      harness.completeResponse = null;
      harness.completeThrowsTransport = true;
      await controller.completeOnboarding();
      expect(
        controller.completionError,
        "Couldn't connect to Envoy. Check your connection and try again.",
      );
      expect(controller.completionErrorRetryable, isTrue);
      harness.completeThrowsTransport = false;

      harness.completeResponse = jsonResponse(200, <String, Object?>{
        'unexpected': true,
      });
      await controller.completeOnboarding();
      expect(
        controller.completionError,
        'Envoy returned an unexpected response. Try again.',
      );
      expect(controller.completionErrorRetryable, isTrue);

      harness.completeResponse = null;
      await controller.completeOnboarding();
      expect(controller.completionError, isNull);
      expect(controller.completionErrorRetryable, isFalse);
      expect(controller.completion, isNotNull);
      expect(controller.completion!.nextRoute, '/sessions');
    });

    test(
      'ends the session message on 401 completion without recording completion',
      () async {
        final OnboardingHarness harness = OnboardingHarness();
        addTearDown(harness.dispose);
        await harness.controller.initialize();
        harness.completeResponse = errorResponse(
          401,
          code: 'unauthorized',
          message: 'Session expired.',
        );

        await harness.controller.completeOnboarding();

        expect(
          harness.controller.completionError,
          'Your session ended. Sign in again to finish onboarding.',
        );
        expect(harness.controller.completionErrorRetryable, isFalse);
        expect(harness.controller.completion, isNull);
        expect(harness.sessions.isAuthenticated, isFalse);
      },
    );
  });

  group('OnboardingController personal agent and offline seams (C-010)', () {
    test(
      'reports a missing personal agent, retries provisioning through C-010, '
      'and surfaces agent read failures',
      () async {
        final OnboardingHarness harness = OnboardingHarness();
        addTearDown(harness.dispose);
        harness.agentResponse = errorResponse(
          404,
          code: 'not_found',
          message: 'Not provisioned.',
        );
        await harness.controller.initialize();
        final OnboardingController controller = harness.controller;

        expect(controller.personalAgent, isNull);
        expect(controller.isPersonalAgentMissing, isTrue);
        expect(controller.personalAgentError, isNull);
        expect(controller.canRetryPersonalAgent, isTrue);

        harness.provisionResponse = errorResponse(
          500,
          code: 'server_error',
          message: 'Down.',
        );
        await controller.provisionPersonalAgent();
        expect(
          controller.personalAgentError,
          'The service is having trouble right now. Try again in a moment.',
        );
        expect(controller.isPersonalAgentMissing, isTrue);
        expect(controller.isProvisioningAgent, isFalse);
        expect(controller.canRetryPersonalAgent, isTrue);
        final CoreHttpRequest provisionRequest = harness
            .requestsFor(CoreHttpMethod.post, '/account/personal-agent')
            .single;
        expect(provisionRequest.headers['Authorization'], 'Bearer access-1');
        expect(
          provisionRequest.headers['X-Correlation-Id'],
          'corr-onboarding-test',
        );

        harness.provisionResponse = null;
        harness.provisionBody = personalAgentJson(status: 'active');
        await controller.provisionPersonalAgent();
        expect(controller.isPersonalAgentMissing, isFalse);
        expect(controller.personalAgentError, isNull);
        expect(controller.personalAgent!.status, PersonalAgentStatus.active);

        harness.agentResponse = errorResponse(
          500,
          code: 'server_error',
          message: 'Down.',
        );
        await controller.loadPersonalAgent();
        expect(
          controller.personalAgentError,
          'The service is having trouble right now. Try again in a moment.',
        );
        expect(controller.canRetryPersonalAgent, isTrue);

        harness.agentResponse = null;
        harness.agentBody = personalAgentJson(status: 'paused');
        await controller.loadPersonalAgent();
        expect(controller.personalAgentError, isNull);
        expect(controller.personalAgent!.status, PersonalAgentStatus.paused);
      },
    );

    test('stays offline with no requests, refreshes reads on reconnect without '
        'retrying completion, and disables writes while offline', () async {
      final OnboardingHarness harness = OnboardingHarness(
        connection: ConnectionStatus.offline,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();
      final OnboardingController controller = harness.controller;

      expect(controller.isOffline, isTrue);
      expect(harness.transport.requests, isEmpty);
      expect(controller.canStartSetup, isFalse);
      expect(controller.canOpenSetupStep, isFalse);
      expect(controller.canComplete, isFalse);
      expect(controller.canRetryChecklist, isFalse);
      expect(controller.canRetryStep(OnboardingStepKey.ownerProfile), isFalse);

      await controller.loadChecklist();
      await controller.loadPersonalAgent();
      await controller.completeOnboarding();
      await controller.provisionPersonalAgent();
      expect(harness.transport.requests, isEmpty);
      expect(controller.completion, isNull);

      harness.connectivity.setStatus(ConnectionStatus.online);
      await pumpEventQueue();
      expect(harness.transport.requests, hasLength(2));
      expect(controller.isOffline, isFalse);
      expect(controller.hasChecklistData, isTrue);
      expect(controller.personalAgent, isNotNull);
      expect(controller.canComplete, isTrue);
      expect(
        harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
        isEmpty,
      );

      harness.connectivity.setStatus(ConnectionStatus.offline);
      expect(controller.isOffline, isTrue);
      expect(controller.hasChecklistData, isTrue);
      expect(controller.personalAgent, isNotNull);
      expect(controller.canOpenSetupStep, isFalse);
      expect(controller.canComplete, isFalse);
      expect(controller.canRetryChecklist, isFalse);

      final int requestCount = harness.transport.requests.length;
      await controller.completeOnboarding();
      expect(harness.transport.requests, hasLength(requestCount));

      harness.connectivity.setStatus(ConnectionStatus.online);
      await pumpEventQueue();
      expect(harness.transport.requests, hasLength(requestCount + 2));
      expect(
        harness.requestsFor(CoreHttpMethod.post, '/account/onboarding'),
        isEmpty,
      );
      expect(controller.hasChecklistData, isTrue);
    });
  });
}
