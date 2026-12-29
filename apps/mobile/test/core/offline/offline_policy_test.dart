import 'package:envoy/core/offline/offline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const OfflinePolicy policy = OfflinePolicy();

  test('cached read views and owner drafts stay available in every state', () {
    for (final OfflineReconciliationState reconciliation
        in OfflineReconciliationState.values) {
      for (final ConnectionStatus connection in ConnectionStatus.values) {
        expect(
          policy
              .check(
                kind: OfflineActionKind.readCachedView,
                connection: connection,
                reconciliation: reconciliation,
              )
              .isAllowed,
          isTrue,
        );
        expect(
          policy
              .check(
                kind: OfflineActionKind.ownerDraft,
                connection: connection,
                reconciliation: reconciliation,
              )
              .isAllowed,
          isTrue,
        );
      }
    }
  });

  test('server-owned writes are blocked offline with a stated reason', () {
    final Iterable<OfflineActionKind> serverOwned = OfflineActionKind.values
        .where(policy.isServerOwned);
    expect(serverOwned, isNotEmpty);
    for (final OfflineActionKind kind in serverOwned) {
      final OfflineWriteDecision decision = policy.check(
        kind: kind,
        connection: ConnectionStatus.offline,
        reconciliation: OfflineReconciliationState.ready,
      );
      expect(decision.isAllowed, isFalse, reason: kind.name);
      expect(decision.blockReason, OfflineBlockReason.offline);
      expect(decision.reason, isNotEmpty);
    }
    expect(policy.isServerOwned(OfflineActionKind.approvalDecision), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.legalAcceptance), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.consent), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.purchase), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.connectedAction), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.safetyMutation), isTrue);
    expect(policy.isServerOwned(OfflineActionKind.recovery), isTrue);
    expect(
      policy.isServerOwned(OfflineActionKind.notificationStateChange),
      isTrue,
    );
  });

  test(
    'server-owned writes wait for reconnect reconciliation before enabling',
    () {
      for (final OfflineActionKind kind in OfflineActionKind.values.where(
        policy.isServerOwned,
      )) {
        final OfflineWriteDecision reconciling = policy.check(
          kind: kind,
          connection: ConnectionStatus.online,
          reconciliation: OfflineReconciliationState.reconciling,
        );
        expect(reconciling.isAllowed, isFalse, reason: kind.name);
        expect(
          reconciling.blockReason,
          OfflineBlockReason.awaitingReconciliation,
        );
        expect(reconciling.reason, isNotEmpty);

        final OfflineWriteDecision notStarted = policy.check(
          kind: kind,
          connection: ConnectionStatus.online,
          reconciliation: OfflineReconciliationState.offline,
        );
        expect(notStarted.isAllowed, isFalse);
        expect(
          notStarted.blockReason,
          OfflineBlockReason.awaitingReconciliation,
        );

        final OfflineWriteDecision failed = policy.check(
          kind: kind,
          connection: ConnectionStatus.online,
          reconciliation: OfflineReconciliationState.failed,
        );
        expect(failed.isAllowed, isFalse);
        expect(failed.blockReason, OfflineBlockReason.reconciliationFailed);
        expect(failed.reason, isNotEmpty);

        final OfflineWriteDecision ready = policy.check(
          kind: kind,
          connection: ConnectionStatus.online,
          reconciliation: OfflineReconciliationState.ready,
        );
        expect(ready.isAllowed, isTrue, reason: kind.name);
        expect(ready.reason, isNull);
      }
    },
  );

  test('no server-owned action is auto-retried on reconnect', () {
    for (final OfflineActionKind kind in OfflineActionKind.values) {
      expect(policy.allowsAutomaticRetry(kind), isFalse, reason: kind.name);
    }
  });
}
