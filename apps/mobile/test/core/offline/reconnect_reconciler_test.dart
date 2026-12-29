import 'dart:async';

import 'package:envoy/core/offline/offline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'reconnect reconciles reads before enabling server-owned writes',
    () async {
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
        reconciler.checkAction(OfflineActionKind.accountMutation).blockReason,
        OfflineBlockReason.offline,
      );

      final List<OfflineReconciliationState> states =
          <OfflineReconciliationState>[];
      reconciler.states.listen(states.add);

      monitor.setStatus(ConnectionStatus.online);
      await Future<void>.delayed(Duration.zero);
      expect(reconciler.state, OfflineReconciliationState.reconciling);
      expect(
        reconciler.checkAction(OfflineActionKind.approvalDecision).blockReason,
        OfflineBlockReason.awaitingReconciliation,
      );
      expect(
        reconciler.checkAction(OfflineActionKind.readCachedView).isAllowed,
        isTrue,
      );
      expect(refreshCalls, 1);

      refresh.complete();
      await Future<void>.delayed(Duration.zero);
      expect(reconciler.state, OfflineReconciliationState.ready);
      expect(reconciler.isReconciled, isTrue);
      expect(
        reconciler.checkAction(OfflineActionKind.approvalDecision).isAllowed,
        isTrue,
      );
      expect(states, <OfflineReconciliationState>[
        OfflineReconciliationState.reconciling,
        OfflineReconciliationState.ready,
      ]);
    },
  );

  test(
    'a failed refresh blocks writes until a later reconciliation succeeds',
    () async {
      final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
        initial: ConnectionStatus.online,
      );
      var refreshCalls = 0;
      var shouldFail = true;
      final ReconnectReconciler reconciler = ReconnectReconciler(
        connectivity: monitor,
        refreshReadViews: () async {
          refreshCalls++;
          if (shouldFail) {
            throw StateError('offline refresh failed');
          }
        },
      );
      addTearDown(() async {
        await reconciler.dispose();
        await monitor.dispose();
      });

      await reconciler.start();
      expect(reconciler.state, OfflineReconciliationState.failed);
      expect(
        reconciler.checkAction(OfflineActionKind.purchase).blockReason,
        OfflineBlockReason.reconciliationFailed,
      );
      expect(refreshCalls, 1);

      // No automatic retry while connectivity did not change.
      await Future<void>.delayed(Duration.zero);
      expect(refreshCalls, 1);

      shouldFail = false;
      await reconciler.reconcileNow();
      expect(refreshCalls, 2);
      expect(reconciler.state, OfflineReconciliationState.ready);
      expect(
        reconciler.checkAction(OfflineActionKind.purchase).isAllowed,
        isTrue,
      );
    },
  );

  test('going offline during a refresh ends offline, never ready', () async {
    final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
      initial: ConnectionStatus.offline,
    );
    final Completer<void> refresh = Completer<void>();
    final ReconnectReconciler reconciler = ReconnectReconciler(
      connectivity: monitor,
      refreshReadViews: () => refresh.future,
    );
    addTearDown(() async {
      await reconciler.dispose();
      await monitor.dispose();
    });

    await reconciler.start();
    monitor.setStatus(ConnectionStatus.online);
    await Future<void>.delayed(Duration.zero);
    expect(reconciler.state, OfflineReconciliationState.reconciling);

    monitor.setStatus(ConnectionStatus.offline);
    await Future<void>.delayed(Duration.zero);
    expect(reconciler.state, OfflineReconciliationState.offline);

    refresh.complete();
    await Future<void>.delayed(Duration.zero);
    expect(reconciler.state, OfflineReconciliationState.offline);
    expect(reconciler.isReconciled, isFalse);
    expect(
      reconciler.checkAction(OfflineActionKind.send).blockReason,
      OfflineBlockReason.offline,
    );
  });

  test('concurrent reconcile calls share one refresh', () async {
    final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
      initial: ConnectionStatus.online,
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

    final Future<void> first = reconciler.reconcileNow();
    final Future<void> second = reconciler.reconcileNow();
    expect(refreshCalls, 1);
    expect(reconciler.state, OfflineReconciliationState.reconciling);
    refresh.complete();
    await Future.wait<void>(<Future<void>>[first, second]);
    expect(refreshCalls, 1);
    expect(reconciler.state, OfflineReconciliationState.ready);
  });

  test('dispose cancels connectivity updates', () async {
    final ManualConnectivityMonitor monitor = ManualConnectivityMonitor(
      initial: ConnectionStatus.offline,
    );
    var refreshCalls = 0;
    final ReconnectReconciler reconciler = ReconnectReconciler(
      connectivity: monitor,
      refreshReadViews: () async {
        refreshCalls++;
      },
    );

    await reconciler.start();
    await reconciler.dispose();
    monitor.setStatus(ConnectionStatus.online);
    await Future<void>.delayed(Duration.zero);
    expect(refreshCalls, 0);
    await monitor.dispose();
  });
}
