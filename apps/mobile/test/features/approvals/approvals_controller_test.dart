import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:envoy/features/approvals/approvals.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/network/fake_core_transport.dart';
import 'approvals_test_harness.dart';

void main() {
  group('Screen 8 Approvals controller (FEAT-007, C-045, C-046)', () {
    test('loads C-045 with bearer auth and correlation id and exposes the '
        'server pending count', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(id: 'ar_old', summary: 'Older pending request.'),
          pendingApprovalView(id: 'ar_new', summary: 'Newer pending request.'),
          pendingApprovalView(
            id: 'ar_done',
            summary: 'Already approved request.',
            status: 'approved',
            decidedAt: '2026-12-29T09:20:00.000Z',
          ),
        ],
        pendingCount: 1,
      );

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.loadIssue, isNull);
      expect(harness.controller.pendingCount, 1);
      expect(harness.controller.allRequests, hasLength(3));
      expect(
        harness.controller.pendingRequests.map((v) => v.approvalRequest.id),
        <String>['ar_new', 'ar_old'],
      );
      expect(harness.controller.decidedRequests, hasLength(1));
      expect(harness.controller.selectedTab, ApprovalsTab.pending);
      expect(harness.controller.visibleRequests, hasLength(2));

      final CoreHttpRequest request = harness.transport.requests.single;
      expect(request.method, CoreHttpMethod.get);
      expect(request.uri.path, '/v1/approvals');
      expect(request.headers['X-Correlation-Id'], 'corr-approvals-test');
      expect(request.headers['Authorization'], 'Bearer access-approvals');
    });

    test('selects pending and decided tabs and orders decided requests by '
        'decision time', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      await harness.loadInitial(
        items: <Map<String, Object?>>[
          pendingApprovalView(id: 'ar_pending'),
          pendingApprovalView(
            id: 'ar_denied',
            summary: 'Denied request.',
            status: 'denied',
            decidedAt: '2026-12-29T09:05:00.000Z',
          ),
          pendingApprovalView(
            id: 'ar_approved',
            summary: 'Approved request.',
            status: 'approved',
            decidedAt: '2026-12-29T09:30:00.000Z',
          ),
        ],
        pendingCount: 1,
      );

      harness.controller.selectTab(ApprovalsTab.decided);
      expect(harness.controller.selectedTab, ApprovalsTab.decided);
      expect(
        harness.controller.visibleRequests.map(
          (ApprovalRequestView view) => view.approvalRequest.id,
        ),
        <String>['ar_approved', 'ar_denied'],
      );
      harness.controller.selectTab(ApprovalsTab.pending);
      expect(
        harness.controller.visibleRequests.map(
          (ApprovalRequestView view) => view.approvalRequest.id,
        ),
        <String>['ar_pending'],
      );
    });

    test('opening a request loads C-046 detail with overlay loading state '
        'and retries detail failure', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = pendingApprovalView();
      await harness.loadInitial(items: <Map<String, Object?>>[item]);
      final ApprovalRequestView listView =
          harness.controller.allRequests.single;

      final Completer<CoreHttpResponse> detail = Completer<CoreHttpResponse>();
      harness.transport.handler = (CoreHttpRequest request, int index) async {
        expect(request.method, CoreHttpMethod.get);
        expect(request.uri.path, '/v1/approvals/ar_1');
        return detail.future;
      };
      final Future<void> opening = harness.controller.openApproval(listView);
      await Future<void>.delayed(Duration.zero);
      expect(harness.controller.isOverlayOpen, isTrue);
      expect(harness.controller.isDetailLoading, isTrue);
      expect(harness.controller.canSubmitDecision, isFalse);

      detail.complete(
        approvalsJsonResponse(
          200,
          pendingApprovalView(
            connectedAction: connectedActionJson(
              status: 'failed',
              resultSummary: 'The ticket seller rejected the card.',
            ),
          ),
        ),
      );
      await opening;
      expect(harness.controller.isDetailLoading, isFalse);
      expect(harness.controller.detailIssue, isNull);
      expect(harness.controller.canSubmitDecision, isTrue);
      expect(
        harness.controller.overlayView!.connectedAction!.status,
        ConnectedActionStatus.failed,
      );
      expect(
        harness.controller.overlayView!.connectedAction!.resultSummary,
        'The ticket seller rejected the card.',
      );

      harness.controller.closeOverlay();
      expect(harness.controller.isOverlayOpen, isFalse);

      harness.transport.handler = null;
      harness.transport.enqueueJson(500, body: errorJson());
      await harness.controller.openApproval(listView);
      expect(
        harness.controller.detailIssue?.kind,
        ApprovalsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canSubmitDecision, isFalse);

      harness.transport.enqueueJson(
        200,
        body: pendingApprovalView(
          connectedAction: connectedActionJson(status: 'executed'),
        ),
      );
      await harness.controller.retryDetail();
      expect(harness.controller.detailIssue, isNull);
      expect(harness.controller.isDetailLoading, isFalse);
      expect(harness.controller.canSubmitDecision, isTrue);
    });

    test('approve submits C-046 PATCH body, closes overlay, updates list and '
        'pending count, and preserves the latest connected action', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = pendingApprovalView();
      await harness.loadInitial(items: <Map<String, Object?>>[item]);
      harness.transport.enqueueJson(200, body: item);
      await harness.controller.openApproval(
        harness.controller.allRequests.single,
      );

      harness.transport.enqueueJson(
        200,
        body: decisionResultFor(
          decision: 'approve',
          connectedAction: connectedActionJson(
            status: 'executed',
            resultSummary: 'Tickets purchased.',
          ),
        ),
      );
      final ApprovalActionResult result = await harness.controller
          .submitDecision(ApprovalDecision.approve);

      expect(result.isSuccess, isTrue);
      expect(harness.controller.isOverlayOpen, isFalse);
      expect(harness.controller.pendingCount, 0);
      expect(
        harness.controller.allRequests.single.approvalRequest.status,
        ApprovalRequestStatus.approved,
      );
      expect(
        harness.controller.allRequests.single.connectedAction!.status,
        ConnectedActionStatus.executed,
      );
      final CoreHttpRequest patch = harness.transport.requests.last;
      expect(patch.method, CoreHttpMethod.patch);
      expect(patch.uri.path, '/v1/approvals/ar_1');
      expect(jsonBodyOf(patch), <String, Object?>{'decision': 'approve'});
      final ApprovalsFeedback? feedback = harness.controller.takeFeedback();
      expect(feedback?.kind, ApprovalsFeedbackKind.approved);
    });

    test('deny records denied and queues no-action-taken feedback', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = pendingApprovalView();
      await harness.loadInitial(items: <Map<String, Object?>>[item]);
      harness.transport.enqueueJson(200, body: item);
      await harness.controller.openApproval(
        harness.controller.allRequests.single,
      );

      harness.transport.enqueueJson(
        200,
        body: decisionResultFor(decision: 'deny'),
      );
      final ApprovalActionResult result = await harness.controller
          .submitDecision(ApprovalDecision.deny);

      expect(result.isSuccess, isTrue);
      expect(harness.controller.pendingCount, 0);
      expect(
        harness.controller.decidedRequests.single.approvalRequest.status,
        ApprovalRequestStatus.denied,
      );
      expect(
        harness.controller.decidedRequests.single.approvalRequest.decidedAt,
        isNotNull,
      );
      final CoreHttpRequest patch = harness.transport.requests.last;
      expect(jsonBodyOf(patch), <String, Object?>{'decision': 'deny'});
      expect(
        harness.controller.takeFeedback()?.kind,
        ApprovalsFeedbackKind.denied,
      );
    });

    test('decision failure keeps the request pending with inline retry and '
        'retry succeeds', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = pendingApprovalView();
      await harness.loadInitial(items: <Map<String, Object?>>[item]);
      harness.transport.enqueueJson(200, body: item);
      await harness.controller.openApproval(
        harness.controller.allRequests.single,
      );

      harness.transport.enqueueJson(500, body: errorJson());
      final ApprovalActionResult failed = await harness.controller
          .submitDecision(ApprovalDecision.approve);

      expect(failed.isSuccess, isFalse);
      expect(failed.issue?.kind, ApprovalsIssueKind.serviceUnavailable);
      expect(harness.controller.isOverlayOpen, isTrue);
      expect(
        harness.controller.overlayView!.approvalRequest.status,
        ApprovalRequestStatus.pending,
      );
      expect(harness.controller.pendingCount, 1);
      expect(
        harness.controller.decisionIssue?.kind,
        ApprovalsIssueKind.serviceUnavailable,
      );
      expect(harness.controller.canRetryDecision, isTrue);

      harness.transport.enqueueJson(
        200,
        body: decisionResultFor(decision: 'approve'),
      );
      final ApprovalActionResult retried = await harness.controller
          .retryDecision();
      expect(retried.isSuccess, isTrue);
      expect(harness.controller.isOverlayOpen, isFalse);
      expect(harness.controller.pendingCount, 0);
      final List<CoreHttpRequest> patches = harness.transport.requests
          .where(
            (CoreHttpRequest request) => request.method == CoreHttpMethod.patch,
          )
          .toList();
      expect(patches, hasLength(2));
      expect(jsonBodyOf(patches.first), <String, Object?>{
        'decision': 'approve',
      });
      expect(jsonBodyOf(patches.last), <String, Object?>{
        'decision': 'approve',
      });
    });

    test('already-decided conflict maps cleanly and reconciles the decided '
        'request', () async {
      final ApprovalsTestHarness harness = ApprovalsTestHarness();
      addTearDown(harness.dispose);
      final Map<String, Object?> item = pendingApprovalView();
      await harness.loadInitial(items: <Map<String, Object?>>[item]);
      harness.transport.enqueueJson(200, body: item);
      await harness.controller.openApproval(
        harness.controller.allRequests.single,
      );

      harness.transport.enqueueJson(
        409,
        body: errorJson(message: 'Approval request already decided.'),
      );
      harness.transport.enqueueJson(
        200,
        body: pendingApprovalView(
          status: 'approved',
          decidedAt: '2026-12-29T09:15:00.000Z',
        ),
      );
      final ApprovalActionResult conflict = await harness.controller
          .submitDecision(ApprovalDecision.approve);

      expect(conflict.isSuccess, isFalse);
      expect(conflict.issue?.kind, ApprovalsIssueKind.alreadyDecided);
      expect(
        harness.controller.decisionIssue?.kind,
        ApprovalsIssueKind.alreadyDecided,
      );
      expect(
        harness.controller.overlayView!.approvalRequest.status,
        ApprovalRequestStatus.approved,
      );
      expect(harness.controller.pendingCount, 0);
      expect(harness.controller.canSubmitDecision, isFalse);
      expect(harness.controller.canRetryDecision, isFalse);
      expect(harness.controller.isOverlayOpen, isTrue);
      expect(harness.controller.isDeciding, isFalse);
    });

    test('offline loads cached requests read-only, blocks decisions, and '
        'reconciles on reconnect', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final ApprovalsTestHarness online = ApprovalsTestHarness(
        cacheStore: store,
      );
      await online.loadInitial(
        items: <Map<String, Object?>>[pendingApprovalView()],
      );
      await online.dispose();

      final ApprovalsTestHarness harness = ApprovalsTestHarness(
        connection: ConnectionStatus.offline,
        cacheStore: store,
      );
      addTearDown(harness.dispose);
      await harness.controller.initialize();

      expect(harness.controller.hasLoaded, isTrue);
      expect(harness.controller.isOffline, isTrue);
      expect(harness.controller.pendingCount, 1);
      expect(harness.controller.allRequests, hasLength(1));
      expect(harness.controller.approvalDecisionWrite.isAllowed, isFalse);
      expect(
        harness.controller.approvalDecisionWrite.blockReason,
        OfflineBlockReason.offline,
      );

      await harness.controller.openApproval(
        harness.controller.allRequests.single,
      );
      expect(harness.transport.requests, isEmpty);
      expect(harness.controller.isDetailLoading, isFalse);
      expect(harness.controller.overlayView, isNotNull);
      expect(harness.controller.canSubmitDecision, isFalse);

      final ApprovalActionResult blocked = await harness.controller
          .submitDecision(ApprovalDecision.deny);
      expect(blocked.isSuccess, isFalse);
      expect(blocked.issue?.kind, ApprovalsIssueKind.offline);
      expect(harness.transport.requests, isEmpty);

      harness.transport.enqueueJson(
        200,
        body: approvalPageJson(
          items: <Object?>[pendingApprovalView()],
          pendingCount: 1,
        ),
      );
      harness.connectivity.setStatus(ConnectionStatus.online);
      await harness.controller.refresh();
      expect(harness.controller.approvalDecisionWrite.isAllowed, isTrue);
      expect(harness.controller.canSubmitDecision, isTrue);
    });

    test(
      'list load error exposes retry and a successful refresh recovers',
      () async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness();
        addTearDown(harness.dispose);
        harness.transport.enqueueJson(500, body: errorJson());
        await harness.controller.initialize();
        expect(harness.controller.hasLoaded, isFalse);
        expect(
          harness.controller.loadIssue?.kind,
          ApprovalsIssueKind.serviceUnavailable,
        );

        harness.transport.enqueueJson(
          200,
          body: approvalPageJson(
            items: <Object?>[pendingApprovalView()],
            pendingCount: 1,
          ),
        );
        await harness.controller.refresh();
        expect(harness.controller.hasLoaded, isTrue);
        expect(harness.controller.loadIssue, isNull);
        expect(harness.controller.pendingCount, 1);
      },
    );

    test(
      'reconnect refreshes listed requests before enabling a decision',
      () async {
        final ApprovalsTestHarness harness = ApprovalsTestHarness(
          connection: ConnectionStatus.online,
        );
        addTearDown(harness.dispose);
        await harness.loadInitial(
          items: <Map<String, Object?>>[pendingApprovalView()],
        );
        expect(harness.controller.approvalDecisionWrite.isAllowed, isTrue);
        harness.connectivity.setStatus(ConnectionStatus.offline);
        expect(harness.controller.approvalDecisionWrite.isAllowed, isFalse);
        expect(
          harness.controller.approvalDecisionWrite.blockReason,
          OfflineBlockReason.offline,
        );

        harness.transport.enqueueJson(
          200,
          body: approvalPageJson(
            items: <Object?>[
              pendingApprovalView(
                status: 'approved',
                decidedAt: '2026-12-29T09:20:00.000Z',
              ),
            ],
            pendingCount: 0,
          ),
        );
        harness.connectivity.setStatus(ConnectionStatus.online);
        await harness.controller.refresh();
        expect(harness.controller.pendingCount, 0);
        expect(
          harness.controller.allRequests.single.approvalRequest.status,
          ApprovalRequestStatus.approved,
        );
      },
    );
  });
}
