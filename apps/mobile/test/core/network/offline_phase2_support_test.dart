import 'dart:async';

import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/offline/offline.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_core_transport.dart';

void main() {
  group('Phase 2 display-only offline cache', () {
    test('stores and reparses Phase 2 read DTOs with cached DTOs separate from live state', () async {
      final InMemoryOfflineCacheStore store = InMemoryOfflineCacheStore();
      final DateTime now = DateTime.utc(2026, 12, 29, 10);
      final OfflineCache cache = OfflineCache(store: store, clock: () => now);

      final OwnerSession liveSession = OwnerSession.fromJson(
        ownerSessionJson(),
      );
      final SessionMessagePage livePage = SessionMessagePage.fromJson(
        <String, Object?>{
          'items': <Object?>[
            sessionMessageJson(),
            sessionMessageJson(
              id: 'sm_2',
              senderKind: 'personalAgent',
              body: 'Here is a plan.',
            ),
          ],
          'nextCursor': 'cursor-2',
        },
      );
      final List<ConfirmedMemory> liveMemories = <ConfirmedMemory>[
        ConfirmedMemory.fromJson(confirmedMemoryJson()),
      ];
      final List<PolicyRule> liveRules = <PolicyRule>[
        PolicyRule.fromJson(policyRuleJson()),
      ];
      final ApprovalRequestPage liveApprovals = ApprovalRequestPage.fromJson(
        approvalPageJson(),
      );

      await cache.saveReadView(
        key: 'phase2/owner-sessions',
        payload: <String, Object?>{
          'sessions': <Object?>[liveSession.toJson()],
        },
      );
      await cache.saveReadView(
        key: 'phase2/owner-session/os_1/messages',
        payload: livePage.toJson(),
      );
      await cache.saveReadView(
        key: 'phase2/memories',
        payload: <String, Object?>{
          'items': liveMemories
              .map((ConfirmedMemory value) => value.toJson())
              .toList(growable: false),
        },
      );
      await cache.saveReadView(
        key: 'phase2/policy-rules',
        payload: <String, Object?>{
          'items': liveRules
              .map((PolicyRule value) => value.toJson())
              .toList(growable: false),
        },
      );
      await cache.saveReadView(
        key: 'phase2/approvals',
        payload: liveApprovals.toJson(),
      );

      final OfflineCacheEntry? sessionsEntry = await cache.readReadView(
        'phase2/owner-sessions',
      );
      final OfflineCacheEntry? messagesEntry = await cache.readReadView(
        'phase2/owner-session/os_1/messages',
      );
      final OfflineCacheEntry? memoriesEntry = await cache.readReadView(
        'phase2/memories',
      );
      final OfflineCacheEntry? rulesEntry = await cache.readReadView(
        'phase2/policy-rules',
      );
      final OfflineCacheEntry? approvalsEntry = await cache.readReadView(
        'phase2/approvals',
      );
      expect(sessionsEntry?.cachedAt, now);
      expect(messagesEntry?.cachedAt, now);

      final List<Object?> rawSessions =
          sessionsEntry!.payload['sessions']! as List<Object?>;
      final OwnerSession cachedSession = OwnerSession.fromJson(
        rawSessions.single,
        contractId: 'C-025',
      );
      expect(cachedSession.id, liveSession.id);
      expect(cachedSession.title, liveSession.title);

      final SessionMessagePage cachedPage = SessionMessagePage.fromJson(
        messagesEntry!.payload,
        contractId: 'C-027',
      );
      expect(cachedPage.items, hasLength(2));
      expect(cachedPage.items.last.body, 'Here is a plan.');
      expect(cachedPage.nextCursor, 'cursor-2');
      expect(
        () => cachedPage.items.add(cachedPage.items.first),
        throwsUnsupportedError,
      );

      final List<ConfirmedMemory> cachedMemories = <ConfirmedMemory>[
        for (final Object? item
            in memoriesEntry!.payload['items']! as List<Object?>)
          ConfirmedMemory.fromJson(item, contractId: 'C-043'),
      ];
      expect(
        cachedMemories.single.detailText,
        'Prefers vegetarian restaurants.',
      );

      final List<PolicyRule> cachedRules = <PolicyRule>[
        for (final Object? item
            in rulesEntry!.payload['items']! as List<Object?>)
          PolicyRule.fromJson(item, contractId: 'C-035'),
      ];
      expect(cachedRules.single.effect, PolicyEffect.allow);

      final ApprovalRequestPage cachedApprovals = ApprovalRequestPage.fromJson(
        approvalsEntry!.payload,
        contractId: 'C-045',
      );
      expect(cachedApprovals.pendingCount, 1);
      expect(cachedApprovals.items.single.sourceAvailable, isTrue);

      await cache.clear();
      expect(await cache.readReadView('phase2/memories'), isNull);
    });

    test(
      'still rejects credentials and secrets in Phase 2 cache payloads',
      () async {
        final OfflineCache cache = OfflineCache(
          store: InMemoryOfflineCacheStore(),
        );
        await expectLater(
          cache.saveReadView(
            key: 'phase2/messages',
            payload: <String, Object?>{
              'items': <Object?>[
                <String, Object?>{
                  'body': 'Plan dinner.',
                  'refreshToken': 'secret',
                },
              ],
            },
          ),
          throwsArgumentError,
        );
        expect(await cache.readReadView('phase2/messages'), isNull);
      },
    );
  });

  group('Phase 2 offline policy and reconnect reconciliation', () {
    const OfflinePolicy policy = OfflinePolicy();
    const List<OfflineActionKind> phase2ServerOwned = <OfflineActionKind>[
      OfflineActionKind.ownerSessionMutation,
      OfflineActionKind.ownerSessionTurn,
      OfflineActionKind.policyRuleMutation,
      OfflineActionKind.responseDesignMutation,
      OfflineActionKind.ownerProfileMutation,
      OfflineActionKind.memoryMutation,
      OfflineActionKind.approvalDecision,
    ];

    test('Phase 2 writes require connectivity and reconciled server state', () {
      for (final OfflineActionKind kind in phase2ServerOwned) {
        expect(policy.isServerOwned(kind), isTrue, reason: kind.name);
        final OfflineWriteDecision offline = policy.check(
          kind: kind,
          connection: ConnectionStatus.offline,
          reconciliation: OfflineReconciliationState.ready,
        );
        expect(offline.isAllowed, isFalse, reason: kind.name);
        expect(offline.blockReason, OfflineBlockReason.offline);
        expect(offline.reason, isNotEmpty);

        final OfflineWriteDecision reconciling = policy.check(
          kind: kind,
          connection: ConnectionStatus.online,
          reconciliation: OfflineReconciliationState.reconciling,
        );
        expect(reconciling.isAllowed, isFalse);
        expect(
          reconciling.blockReason,
          OfflineBlockReason.awaitingReconciliation,
        );
        expect(reconciling.reason, isNotEmpty);

        expect(policy.allowsAutomaticRetry(kind), isFalse);
      }
      expect(policy.isServerOwned(OfflineActionKind.readCachedView), isFalse);
      expect(policy.isServerOwned(OfflineActionKind.ownerDraft), isFalse);
    });

    test('reconnect refreshes Phase 2 reads before enabling Phase 2 writes without auto-retry', () async {
      final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
        initial: ConnectionStatus.offline,
      );
      final Completer<void> refresh = Completer<void>();
      var refreshCalls = 0;
      final ReconnectReconciler reconciler = ReconnectReconciler(
        connectivity: monitor,
        refreshReadViews: () {
          refreshCalls++;
          return refresh.future;
        },
      );
      addTearDown(() async {
        await reconciler.dispose();
        await monitor.dispose();
      });

      await reconciler.start();
      expect(reconciler.state, OfflineReconciliationState.offline);
      expect(
        reconciler.checkAction(OfflineActionKind.memoryMutation).blockReason,
        OfflineBlockReason.offline,
      );
      expect(
        reconciler.checkAction(OfflineActionKind.readCachedView).isAllowed,
        isTrue,
      );

      monitor.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      expect(refreshCalls, 1);
      expect(reconciler.state, OfflineReconciliationState.reconciling);
      for (final OfflineActionKind kind in phase2ServerOwned) {
        expect(
          reconciler.checkAction(kind).blockReason,
          OfflineBlockReason.awaitingReconciliation,
          reason: kind.name,
        );
      }

      refresh.complete();
      await Future<void>.delayed(Duration.zero);
      expect(reconciler.state, OfflineReconciliationState.ready);
      for (final OfflineActionKind kind in phase2ServerOwned) {
        expect(
          reconciler.checkAction(kind).isAllowed,
          isTrue,
          reason: kind.name,
        );
      }
      // Reconnect refreshes reads only; no Phase 2 write is retried.
      await Future<void>.delayed(Duration.zero);
      expect(refreshCalls, 1);
    });

    test('failed Phase 2 read refresh keeps Phase 2 writes blocked', () async {
      final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
        initial: ConnectionStatus.online,
      );
      final ReconnectReconciler reconciler = ReconnectReconciler(
        connectivity: monitor,
        refreshReadViews: () async {
          throw StateError('refresh failed');
        },
      );
      addTearDown(() async {
        await reconciler.dispose();
        await monitor.dispose();
      });

      await reconciler.start();
      expect(reconciler.state, OfflineReconciliationState.failed);
      final OfflineWriteDecision decision = reconciler.checkAction(
        OfflineActionKind.approvalDecision,
      );
      expect(decision.isAllowed, isFalse);
      expect(decision.blockReason, OfflineBlockReason.reconciliationFailed);
    });
  });
}
