/// Offline rules: cached views stay readable, owner-typed text stays a local
/// draft, and every server-owned mutation requires connectivity and reconciled
/// server state with no optimistic confirmation (`apps/mobile/AGENTS.md`
/// offline and reconciliation invariant; `docs/Envoy/architecture.md`
/// § Data Flow Patterns).
library;

import 'connectivity.dart';

/// Server-owned write or local action evaluated by [OfflinePolicy].
enum OfflineActionKind {
  /// Reading a cached server view; display-only and always allowed.
  readCachedView,

  /// Owner-typed text kept as a local draft; allowed without connectivity.
  ownerDraft,

  approvalDecision,
  confirmation,
  send,
  consent,
  legalAcceptance,
  connectedAction,
  purchase,
  accountMutation,
  safetyMutation,
  recovery,
  notificationStateChange,
  deviceRegistration,
  ordinaryServerMutation,

  /// Owner session create, rename, or delete (C-025, C-026).
  ownerSessionMutation,

  /// Owner session turn submission or current-session search write
  /// (C-027).
  ownerSessionTurn,

  /// Owner policy rule create, edit, or delete (C-035, C-037).
  policyRuleMutation,

  /// Owner response design save (C-038).
  responseDesignMutation,

  /// Owner profile save (C-018).
  ownerProfileMutation,

  /// Confirmed memory add, correct, or delete (C-043, C-044).
  memoryMutation,
}

/// Why a server-owned write cannot be submitted right now.
enum OfflineBlockReason {
  offline,
  awaitingReconciliation,
  reconciliationFailed,
}

/// Result of checking an action against the offline rules.
class OfflineWriteDecision {
  const OfflineWriteDecision._({
    required this.isAllowed,
    this.blockReason,
    this.reason,
  });

  const OfflineWriteDecision.allowed() : this._(isAllowed: true);

  const OfflineWriteDecision.blocked(
    OfflineBlockReason blockReason,
    String reason,
  ) : this._(isAllowed: false, blockReason: blockReason, reason: reason);

  final bool isAllowed;
  final OfflineBlockReason? blockReason;

  /// Owner-readable reason shown when the action is disabled.
  final String? reason;
}

/// Reconciliation state owned by `ReconnectReconciler`.
enum OfflineReconciliationState { offline, reconciling, ready, failed }

/// Pure offline policy used by controllers and the reconnect reconciler.
class OfflinePolicy {
  const OfflinePolicy();

  /// Whether [kind] is a local read/draft or a server-owned state change.
  bool isServerOwned(OfflineActionKind kind) {
    return kind != OfflineActionKind.readCachedView &&
        kind != OfflineActionKind.ownerDraft;
  }

  /// Whether [kind] may be submitted with the given connection and
  /// reconciliation state. Server-owned writes are never optimistically
  /// confirmed, so they require [connection] online and reconciliation
  /// `ready`.
  OfflineWriteDecision check({
    required OfflineActionKind kind,
    required ConnectionStatus connection,
    required OfflineReconciliationState reconciliation,
  }) {
    if (!isServerOwned(kind)) {
      return const OfflineWriteDecision.allowed();
    }
    if (connection == ConnectionStatus.offline) {
      return const OfflineWriteDecision.blocked(
        OfflineBlockReason.offline,
        "You're offline. Reconnect to make this change.",
      );
    }
    switch (reconciliation) {
      case OfflineReconciliationState.ready:
        return const OfflineWriteDecision.allowed();
      case OfflineReconciliationState.failed:
        return const OfflineWriteDecision.blocked(
          OfflineBlockReason.reconciliationFailed,
          'Your latest data could not be refreshed. Try again before saving.',
        );
      case OfflineReconciliationState.offline:
      case OfflineReconciliationState.reconciling:
        return const OfflineWriteDecision.blocked(
          OfflineBlockReason.awaitingReconciliation,
          'Waiting for your latest data before this can be saved.',
        );
    }
  }

  /// Reconnect reconciliation refreshes reads only. Purchases, connected
  /// actions, and unknown outcomes are never retried automatically
  /// (`NFR-022`, `FEAT-008`).
  bool allowsAutomaticRetry(OfflineActionKind kind) => false;
}
