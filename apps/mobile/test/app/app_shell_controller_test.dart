import 'package:envoy/app/app_routes.dart';
import 'package:envoy/app/app_shell_controller.dart';
import 'package:envoy/app/app_shell_status.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  test('unauthenticated gate requires sign-in and remembers the requested '
      'route until consumed', () async {
    final harness = ShellHarness();
    addTearDown(harness.dispose);

    final AppGateDecision bootDecision = harness.controller.gateFor(
      AppRoutes.approvals,
    );
    expect(bootDecision.isLoading, isTrue);

    await harness.initialize();
    expect(harness.controller.gate.isLoading, isFalse);
    expect(harness.controller.gate.requiresSignIn, isTrue);
    expect(harness.controller.isAuthenticated, isFalse);
    expect(
      harness.controller.gate.returnToRoute,
      AppRoutes.approvals,
      reason: 'a requested route survives the loading gate',
    );

    final AppGateDecision second = harness.controller.gateFor(
      AppRoutes.settings,
    );
    expect(second.requiresSignIn, isTrue);
    expect(second.returnToRoute, AppRoutes.approvals);

    await harness.authenticate();
    expect(harness.controller.gate.isAuthenticated, isTrue);
    expect(harness.controller.consumeReturnToRoute(), AppRoutes.approvals);
    expect(harness.controller.consumeReturnToRoute(), isNull);
  });

  test('authenticated shell loads C-008, C-010, C-045, and C-050 state '
      'through the Core client only', () async {
    final harness = ShellHarness()
      ..unreadCount = 4
      ..notificationItems = 1
      ..pendingApprovalsCount = 2;
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();

    expect(harness.controller.isAuthenticated, isTrue);
    expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
    expect(harness.controller.agentStatus, PersonalAgentStatus.active);
    expect(harness.controller.personalAgent?.id, 'pa_1');
    expect(harness.controller.legalStatuses, hasLength(3));
    expect(harness.controller.pendingLegalDocuments, isEmpty);
    expect(harness.controller.unreadNotificationsCount, 4);
    expect(harness.controller.pendingApprovalsCount, 2);
    expect(harness.controller.legalReacceptanceRequired, isFalse);
    expect(harness.controller.accountActionsAllowed, isTrue);
    expect(harness.controller.agentWorkAllowed, isTrue);
    expect(harness.controller.agentWorkRefusalReason, isNull);

    final Set<String> paths = harness.transport.requests
        .map((request) => request.uri.path)
        .toSet();
    expect(
      paths,
      containsAll(<String>[
        '/account/legal-acceptances',
        '/account/personal-agent',
        '/notifications',
        '/approvals',
      ]),
    );
    for (final request in harness.transport.requests) {
      expect(request.headers['X-Correlation-Id'], 'corr-shell-test');
    }
  });

  test('pending approvals count refreshes from C-045 on reconnect, resume, '
      'and feature updates, and clears on sign-out', () async {
    final harness = ShellHarness()..pendingApprovalsCount = 3;
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();
    expect(harness.controller.pendingApprovalsCount, 3);
    expect(harness.approvalsRequests, 1);

    harness.controller.updatePendingApprovalsCount(2);
    expect(harness.controller.pendingApprovalsCount, 2);

    harness.connectivity.setStatus(ConnectionStatus.offline);
    await harness.controller.refreshStatus();
    harness.pendingApprovalsCount = 4;
    harness.connectivity.setStatus(ConnectionStatus.online);
    await harness.controller.refreshStatus();
    expect(harness.controller.pendingApprovalsCount, 4);
    expect(harness.approvalsRequests, 2);

    harness.pendingApprovalsCount = 5;
    await harness.controller.refreshOnResume();
    expect(harness.controller.pendingApprovalsCount, 5);
    expect(harness.approvalsRequests, 3);

    await harness.auth.signOut();
    expect(harness.controller.pendingApprovalsCount, 0);
    expect(harness.controller.gate.requiresSignIn, isTrue);
  });

  test('a missing C-045 endpoint keeps shell status usable', () async {
    final harness = ShellHarness()..approvalsStatus = 404;
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();

    expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
    expect(harness.controller.pendingApprovalsCount, 0);
    expect(harness.controller.agentWorkAllowed, isTrue);
  });

  test('pending legal re-acceptance pauses account and agent actions and '
      'names the accepted version', () async {
    final harness = ShellHarness()
      ..legalStatuses = <Map<String, Object?>>[
        legalStatusJson(
          documentType: 'terms',
          requiresAcceptance: true,
          acceptedVersion: '1.0',
        ),
        legalStatusJson(documentType: 'privacy'),
        legalStatusJson(documentType: 'aiDisclosure'),
      ];
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();

    expect(harness.controller.legalReacceptanceRequired, isTrue);
    expect(harness.controller.pendingLegalDocuments, hasLength(1));
    final LegalAcceptanceStatus pending =
        harness.controller.pendingLegalDocuments.single;
    expect(pending.currentDocument.documentType, LegalDocumentType.terms);
    expect(pending.accepted?.documentVersion, '1.0');
    expect(harness.controller.accountActionsAllowed, isFalse);
    expect(harness.controller.agentWorkAllowed, isFalse);
    expect(
      harness.controller.agentWorkRefusalReason,
      contains('legal documents'),
    );
  });

  test('paused and suspended personal agents refuse new agent work with the '
      'named state', () async {
    for (final String status in <String>['paused', 'suspended']) {
      final harness = ShellHarness()..agentStatus = status;
      addTearDown(harness.dispose);

      await harness.initialize();
      await harness.authenticate();

      expect(harness.controller.agentStatus?.wire, status);
      expect(harness.controller.agentWorkAllowed, isFalse);
      expect(
        harness.controller.agentWorkRefusalReason,
        contains(status),
        reason: status,
      );
      expect(harness.controller.accountActionsAllowed, isTrue);
    }
  });

  test('a missing personal agent refuses new work while provisioning is '
      'pending', () async {
    final harness = ShellHarness()..agentNotFound = true;
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();

    expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
    expect(harness.controller.personalAgent, isNull);
    expect(harness.controller.agentWorkAllowed, isFalse);
    expect(
      harness.controller.agentWorkRefusalReason,
      contains('still being set up'),
    );
  });

  test(
    'a 5xx status refresh shows an inline retry and recovers on retry',
    () async {
      final harness = ShellHarness()..legalStatus = 500;
      addTearDown(harness.dispose);

      await harness.initialize();
      await harness.authenticate();
      expect(harness.controller.loadStatus, AppShellLoadStatus.error);
      expect(harness.controller.statusMessage, isNotNull);
      expect(harness.controller.agentWorkAllowed, isFalse);
      expect(
        harness.controller.agentWorkRefusalReason,
        contains("couldn't be confirmed"),
      );

      harness.legalStatus = 200;
      await harness.controller.refreshStatus();
      expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
      expect(harness.controller.statusMessage, isNull);
      expect(harness.controller.agentWorkAllowed, isTrue);
    },
  );

  test('offline connectivity keeps cached session status readable, blocks '
      'writes, and refreshes on reconnect', () async {
    final harness = ShellHarness()..unreadCount = 2;
    addTearDown(harness.dispose);

    await harness.initialize();
    await harness.authenticate();
    expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
    final int requestsBeforeOffline = harness.requestCount;

    harness.connectivity.setStatus(ConnectionStatus.offline);
    expect(harness.controller.loadStatus, AppShellLoadStatus.offline);
    expect(harness.controller.isOffline, isTrue);
    expect(harness.controller.personalAgent, isNotNull);
    expect(harness.controller.unreadNotificationsCount, 2);
    expect(harness.controller.agentWorkAllowed, isFalse);
    expect(harness.controller.agentWorkRefusalReason, contains('offline'));
    expect(harness.controller.accountActionsAllowed, isFalse);

    await harness.controller.refreshStatus();
    expect(harness.requestCount, requestsBeforeOffline);

    harness.unreadCount = 3;
    harness.connectivity.setStatus(ConnectionStatus.online);
    await harness.controller.refreshStatus();
    expect(harness.controller.loadStatus, AppShellLoadStatus.ready);
    expect(harness.controller.unreadNotificationsCount, 3);
    expect(harness.controller.agentWorkAllowed, isTrue);
  });

  test(
    'a 401 response ends the session and returns the gate to sign-in',
    () async {
      final harness = ShellHarness()
        ..overrideLegalResponse = errorResponse(
          401,
          code: 'session_required',
          message: 'Sign in again to continue.',
        );
      addTearDown(harness.dispose);

      await harness.initialize();
      await harness.authenticate();

      expect(harness.controller.isAuthenticated, isFalse);
      expect(harness.controller.gate.requiresSignIn, isTrue);
      expect(harness.controller.loadStatus, AppShellLoadStatus.idle);
      expect(harness.controller.personalAgent, isNull);
      expect(harness.controller.unreadNotificationsCount, 0);
    },
  );

  test(
    'provider sign-out revokes the Core session and clears shell state',
    () async {
      final harness = ShellHarness()..unreadCount = 5;
      addTearDown(harness.dispose);

      await harness.initialize();
      await harness.authenticate();
      expect(harness.controller.gate.isAuthenticated, isTrue);

      await harness.auth.signOut();
      expect(harness.controller.isAuthenticated, isFalse);
      expect(harness.controller.gate.requiresSignIn, isTrue);
      expect(harness.controller.personalAgent, isNull);
      expect(harness.controller.legalStatuses, isEmpty);
      expect(harness.controller.unreadNotificationsCount, 0);
      expect(harness.controller.pendingApprovalsCount, 0);
    },
  );

  test(
    'badge slot updates reject negative counts and notify on changes',
    () async {
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.initialize();

      var notifications = 0;
      harness.container.listen(appShellControllerProvider, (_, _) {
        notifications++;
      });

      harness.controller.updatePendingApprovalsCount(3);
      harness.controller.updatePendingApprovalsCount(3);
      harness.controller.updateUnreadNotificationsCount(7);
      expect(harness.controller.pendingApprovalsCount, 3);
      expect(harness.controller.unreadNotificationsCount, 7);
      expect(notifications, 2);

      expect(
        () => harness.controller.updatePendingApprovalsCount(-1),
        throwsArgumentError,
      );
      expect(
        () => harness.controller.updateUnreadNotificationsCount(-1),
        throwsArgumentError,
      );
    },
  );
}
