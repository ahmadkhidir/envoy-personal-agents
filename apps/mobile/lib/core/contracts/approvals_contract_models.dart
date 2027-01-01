/// Domain models and request payloads for Approval Request contracts:
/// C-045 (approval request list with pending count) and C-046 (approval detail
/// and owner decision) (`docs/Envoy/features/FEAT-007.md`).
library;

import 'contract_enums.dart';
import 'contract_validation.dart';

final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');

/// Transport-only projection joining a PersonalAgent to its owning Account
/// display name so the app can render "{name}'s personal agent (AI)"
/// (C-045, C-046).
class PersonalAgentActor {
  const PersonalAgentActor({
    required this.personalAgentId,
    required this.accountId,
    required this.ownerDisplayName,
  });

  factory PersonalAgentActor.fromJson(
    Object? json, {
    String path = 'personalAgentActor',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-045',
      path: path,
      allowedKeys: const <String>{
        'personalAgentId',
        'accountId',
        'ownerDisplayName',
      },
    );
    return PersonalAgentActor(
      personalAgentId: reader.requiredString('personalAgentId'),
      accountId: reader.requiredString('accountId'),
      ownerDisplayName: reader.requiredString(
        'ownerDisplayName',
        maxLength: 100,
      ),
    );
  }

  final String personalAgentId;
  final String accountId;
  final String ownerDisplayName;

  Map<String, Object?> toJson() => <String, Object?>{
    'personalAgentId': personalAgentId,
    'accountId': accountId,
    'ownerDisplayName': ownerDisplayName,
  };
}

/// One exact gated action awaiting or holding the owner's recorded approval
/// decision (`docs/Envoy/schema.md` ApprovalRequest; C-045, C-046).
class ApprovalRequest {
  const ApprovalRequest({
    required this.id,
    required this.accountId,
    required this.personalAgentId,
    required this.actionCategory,
    required this.actionType,
    required this.actionSummary,
    required this.counterpartyLabel,
    required this.status,
    required this.createdAt,
    this.ownerSessionId,
    this.friendThreadId,
    this.amountMinor,
    this.amountCurrency,
    this.approvalReason,
    this.decidedAt,
  });

  factory ApprovalRequest.fromJson(
    Object? json, {
    String path = 'approvalRequest',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-045';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final int? amountMinor = reader.optionalInt('amountMinor', minimum: 0);
    final String? amountCurrency = reader.optionalString(
      'amountCurrency',
      pattern: _currencyPattern,
      patternMessage: 'Must be a three-letter uppercase currency code.',
    );
    if ((amountMinor == null) != (amountCurrency == null)) {
      failContract(
        cid,
        '$path.amountCurrency',
        'Must be present exactly when amountMinor is present.',
      );
    }
    final ApprovalRequestStatus status = reader.requiredEnum(
      'status',
      ApprovalRequestStatus.byWire,
    );
    final DateTime? decidedAt = reader.optionalDateTime('decidedAt');
    // Schema condition: decidedAt is present exactly when status is approved
    // or denied.
    if (status == ApprovalRequestStatus.pending && decidedAt != null) {
      failContract(
        cid,
        '$path.decidedAt',
        'Must be absent while status is pending.',
      );
    }
    if (status != ApprovalRequestStatus.pending && decidedAt == null) {
      failContract(
        cid,
        '$path.decidedAt',
        'Required when status is approved or denied.',
      );
    }
    return ApprovalRequest(
      id: reader.requiredString('id'),
      accountId: reader.requiredString('accountId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      ownerSessionId: reader.optionalString('ownerSessionId'),
      friendThreadId: reader.optionalString('friendThreadId'),
      actionCategory: reader.requiredEnum(
        'actionCategory',
        PolicyActionCategory.byWire,
      ),
      actionType: reader.requiredEnum('actionType', ApprovalActionType.byWire),
      actionSummary: reader.requiredString('actionSummary', maxLength: 1000),
      counterpartyLabel: reader.requiredString(
        'counterpartyLabel',
        maxLength: 200,
      ),
      amountMinor: amountMinor,
      amountCurrency: amountCurrency,
      approvalReason: reader.optionalEnum(
        'approvalReason',
        ApprovalReason.byWire,
      ),
      status: status,
      decidedAt: decidedAt,
      createdAt: reader.requiredDateTime('createdAt'),
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'accountId',
    'personalAgentId',
    'ownerSessionId',
    'friendThreadId',
    'actionCategory',
    'actionType',
    'actionSummary',
    'counterpartyLabel',
    'amountMinor',
    'amountCurrency',
    'approvalReason',
    'status',
    'decidedAt',
    'createdAt',
  };

  final String id;
  final String accountId;
  final String personalAgentId;
  final String? ownerSessionId;
  final String? friendThreadId;
  final PolicyActionCategory actionCategory;
  final ApprovalActionType actionType;
  final String actionSummary;
  final String counterpartyLabel;
  final int? amountMinor;
  final String? amountCurrency;
  final ApprovalReason? approvalReason;
  final ApprovalRequestStatus status;
  final DateTime? decidedAt;
  final DateTime createdAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'ownerSessionId': ownerSessionId,
    'friendThreadId': friendThreadId,
    'actionCategory': actionCategory.wire,
    'actionType': actionType.wire,
    'actionSummary': actionSummary,
    'counterpartyLabel': counterpartyLabel,
    'amountMinor': amountMinor,
    'amountCurrency': amountCurrency,
    'approvalReason': approvalReason?.wire,
    'status': status.wire,
    'decidedAt': decidedAt == null ? null : formatContractDateTime(decidedAt!),
    'createdAt': formatContractDateTime(createdAt),
  });
}

/// One attempted or completed action in a connected account or a purchase,
/// with its execution outcome (`docs/Envoy/schema.md` ConnectedAction; C-045,
/// C-046). Unknown purchase outcomes are never retried automatically.
class ConnectedAction {
  const ConnectedAction({
    required this.id,
    required this.connectedAccountId,
    required this.personalAgentId,
    required this.actionType,
    required this.targetSummary,
    required this.idempotencyKey,
    required this.status,
    required this.createdAt,
    this.approvalRequestId,
    this.amountMinor,
    this.amountCurrency,
    this.resultSummary,
    this.completedAt,
  });

  factory ConnectedAction.fromJson(
    Object? json, {
    String path = 'connectedAction',
    String? contractId,
  }) {
    final String cid = contractId ?? 'C-046';
    final ContractReader reader = ContractReader(
      json,
      contractId: cid,
      path: path,
      allowedKeys: _keys,
    );
    final ConnectedActionType actionType = reader.requiredEnum(
      'actionType',
      ConnectedActionType.byWire,
    );
    final int? amountMinor = reader.optionalInt('amountMinor', minimum: 0);
    final String? amountCurrency = reader.optionalString(
      'amountCurrency',
      pattern: _currencyPattern,
      patternMessage: 'Must be a three-letter uppercase currency code.',
    );
    // Schema condition: amountMinor is present exactly when actionType is
    // purchase.
    if (actionType == ConnectedActionType.purchase && amountMinor == null) {
      failContract(
        cid,
        '$path.amountMinor',
        'Required when actionType is purchase.',
      );
    }
    if (actionType != ConnectedActionType.purchase && amountMinor != null) {
      failContract(
        cid,
        '$path.amountMinor',
        'Must be absent unless actionType is purchase.',
      );
    }
    if ((amountMinor == null) != (amountCurrency == null)) {
      failContract(
        cid,
        '$path.amountCurrency',
        'Must be present exactly when amountMinor is present.',
      );
    }
    final ConnectedActionStatus status = reader.requiredEnum(
      'status',
      ConnectedActionStatus.byWire,
    );
    final DateTime? completedAt = reader.optionalDateTime('completedAt');
    // Schema: completedAt is present when status is executed, failed, or
    // denied.
    final bool isTerminal =
        status == ConnectedActionStatus.executed ||
        status == ConnectedActionStatus.failed ||
        status == ConnectedActionStatus.denied;
    if (isTerminal && completedAt == null) {
      failContract(
        cid,
        '$path.completedAt',
        'Required when status is executed, failed, or denied.',
      );
    }
    return ConnectedAction(
      id: reader.requiredString('id'),
      connectedAccountId: reader.requiredString('connectedAccountId'),
      approvalRequestId: reader.optionalString('approvalRequestId'),
      personalAgentId: reader.requiredString('personalAgentId'),
      actionType: actionType,
      targetSummary: reader.requiredString('targetSummary', maxLength: 1000),
      amountMinor: amountMinor,
      amountCurrency: amountCurrency,
      idempotencyKey: reader.requiredString('idempotencyKey', maxLength: 128),
      status: status,
      resultSummary: reader.optionalString('resultSummary', maxLength: 2000),
      createdAt: reader.requiredDateTime('createdAt'),
      completedAt: completedAt,
    );
  }

  static const Set<String> _keys = <String>{
    'id',
    'connectedAccountId',
    'approvalRequestId',
    'personalAgentId',
    'actionType',
    'targetSummary',
    'amountMinor',
    'amountCurrency',
    'idempotencyKey',
    'status',
    'resultSummary',
    'createdAt',
    'completedAt',
  };

  final String id;
  final String connectedAccountId;
  final String? approvalRequestId;
  final String personalAgentId;
  final ConnectedActionType actionType;
  final String targetSummary;
  final int? amountMinor;
  final String? amountCurrency;
  final String idempotencyKey;
  final ConnectedActionStatus status;
  final String? resultSummary;
  final DateTime createdAt;
  final DateTime? completedAt;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'id': id,
    'connectedAccountId': connectedAccountId,
    'approvalRequestId': approvalRequestId,
    'personalAgentId': personalAgentId,
    'actionType': actionType.wire,
    'targetSummary': targetSummary,
    'amountMinor': amountMinor,
    'amountCurrency': amountCurrency,
    'idempotencyKey': idempotencyKey,
    'status': status.wire,
    'resultSummary': resultSummary,
    'createdAt': formatContractDateTime(createdAt),
    'completedAt': completedAt == null
        ? null
        : formatContractDateTime(completedAt!),
  });
}

/// Transport-only view of an ApprovalRequest with requester label, source
/// availability, and latest connected action (C-045, C-046).
class ApprovalRequestView {
  const ApprovalRequestView({
    required this.approvalRequest,
    required this.requester,
    required this.sourceAvailable,
    this.connectedAction,
  });

  factory ApprovalRequestView.fromJson(
    Object? json, {
    String path = 'approvalRequestView',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-046',
      path: path,
      allowedKeys: const <String>{
        'approvalRequest',
        'requester',
        'sourceAvailable',
        'connectedAction',
      },
    );
    return ApprovalRequestView(
      approvalRequest: reader.requiredObject(
        'approvalRequest',
        ApprovalRequest.fromJson,
      ),
      requester: reader.requiredObject(
        'requester',
        PersonalAgentActor.fromJson,
      ),
      sourceAvailable: reader.requiredBoolean('sourceAvailable'),
      connectedAction: reader.optionalObject(
        'connectedAction',
        ConnectedAction.fromJson,
      ),
    );
  }

  final ApprovalRequest approvalRequest;
  final PersonalAgentActor requester;
  final bool sourceAvailable;
  final ConnectedAction? connectedAction;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'approvalRequest': approvalRequest.toJson(),
    'requester': requester.toJson(),
    'sourceAvailable': sourceAvailable,
    'connectedAction': connectedAction?.toJson(),
  });
}

/// Transport-only result of recording an owner approval decision (C-046).
class ApprovalDecisionResult {
  const ApprovalDecisionResult({
    required this.approvalRequest,
    this.connectedAction,
  });

  factory ApprovalDecisionResult.fromJson(
    Object? json, {
    String path = 'approvalDecisionResult',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-046',
      path: path,
      allowedKeys: const <String>{'approvalRequest', 'connectedAction'},
    );
    return ApprovalDecisionResult(
      approvalRequest: reader.requiredObject(
        'approvalRequest',
        ApprovalRequest.fromJson,
      ),
      connectedAction: reader.optionalObject(
        'connectedAction',
        ConnectedAction.fromJson,
      ),
    );
  }

  final ApprovalRequest approvalRequest;
  final ConnectedAction? connectedAction;

  Map<String, Object?> toJson() => withOptionalFields(<String, Object?>{
    'approvalRequest': approvalRequest.toJson(),
    'connectedAction': connectedAction?.toJson(),
  });
}

/// Approval request list with the transport-only pending count for the
/// app-shell Approvals badge (C-045).
class ApprovalRequestPage {
  const ApprovalRequestPage({required this.items, required this.pendingCount});

  factory ApprovalRequestPage.fromJson(
    Object? json, {
    String path = 'approvalRequestPage',
    String? contractId,
  }) {
    final ContractReader reader = ContractReader(
      json,
      contractId: contractId ?? 'C-045',
      path: path,
      allowedKeys: const <String>{'items', 'pendingCount'},
    );
    return ApprovalRequestPage(
      items: reader.requiredList('items', ApprovalRequestView.fromJson),
      pendingCount: reader.requiredInt('pendingCount', minimum: 0),
    );
  }

  final List<ApprovalRequestView> items;
  final int pendingCount;

  Map<String, Object?> toJson() => <String, Object?>{
    'items': items
        .map((ApprovalRequestView value) => value.toJson())
        .toList(growable: false),
    'pendingCount': pendingCount,
  };
}

/// Request body for C-046 `PATCH /approvals/{approvalRequestId}`.
class ApprovalDecisionRequest {
  const ApprovalDecisionRequest({required this.decision});

  final ApprovalDecision decision;

  Map<String, Object?> toJson() => <String, Object?>{'decision': decision.wire};
}
