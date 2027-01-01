import type { ApprovalRequest, ConnectedAction } from "../db/schema.js";
import type {
  ApprovalDecisionResult,
  ApprovalRequestEntity,
  ApprovalRequestView,
  ConnectedActionEntity,
  PersonalAgentActorView,
} from "./contracts.js";

/**
 * Project one ApprovalRequest row to the schema.md entity view, omitting
 * absent optional values rather than serializing nulls (FEAT-007).
 */
export function projectApprovalRequest(row: ApprovalRequest): ApprovalRequestEntity {
  const view: {
    id: string;
    accountId: string;
    personalAgentId: string;
    ownerSessionId?: string;
    friendThreadId?: string;
    actionCategory: ApprovalRequest["actionCategory"];
    actionType: ApprovalRequest["actionType"];
    actionSummary: string;
    counterpartyLabel: string;
    amountMinor?: number;
    amountCurrency?: string;
    approvalReason?: NonNullable<ApprovalRequest["approvalReason"]>;
    status: ApprovalRequest["status"];
    decidedAt?: string;
    createdAt: string;
  } = {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    actionCategory: row.actionCategory,
    actionType: row.actionType,
    actionSummary: row.actionSummary,
    counterpartyLabel: row.counterpartyLabel,
    status: row.status,
    createdAt: row.createdAt.toISOString(),
  };

  if (row.ownerSessionId !== null) view.ownerSessionId = row.ownerSessionId;
  if (row.friendThreadId !== null) view.friendThreadId = row.friendThreadId;
  if (row.amountMinor !== null) view.amountMinor = row.amountMinor;
  if (row.amountCurrency !== null) view.amountCurrency = row.amountCurrency;
  if (row.approvalReason !== null) view.approvalReason = row.approvalReason;
  if (row.decidedAt !== null) view.decidedAt = row.decidedAt.toISOString();

  return view;
}

/** Project one ConnectedAction row to the schema.md entity view. */
export function projectConnectedAction(row: ConnectedAction): ConnectedActionEntity {
  const view: {
    id: string;
    connectedAccountId: string;
    approvalRequestId?: string;
    personalAgentId: string;
    actionType: ConnectedAction["actionType"];
    targetSummary: string;
    amountMinor?: number;
    amountCurrency?: string;
    idempotencyKey: string;
    status: ConnectedAction["status"];
    resultSummary?: string;
    createdAt: string;
    completedAt?: string;
  } = {
    id: row.id,
    connectedAccountId: row.connectedAccountId,
    personalAgentId: row.personalAgentId,
    actionType: row.actionType,
    targetSummary: row.targetSummary,
    idempotencyKey: row.idempotencyKey,
    status: row.status,
    createdAt: row.createdAt.toISOString(),
  };

  if (row.approvalRequestId !== null) view.approvalRequestId = row.approvalRequestId;
  if (row.amountMinor !== null) view.amountMinor = row.amountMinor;
  if (row.amountCurrency !== null) view.amountCurrency = row.amountCurrency;
  if (row.resultSummary !== null) view.resultSummary = row.resultSummary;
  if (row.completedAt !== null) view.completedAt = row.completedAt.toISOString();

  return view;
}

/** Transport-only requester label supporting "{name}'s personal agent (AI)". */
export function projectRequester(
  personalAgentId: string,
  accountId: string,
  ownerDisplayName: string,
): PersonalAgentActorView {
  return { personalAgentId, accountId, ownerDisplayName };
}

/** Compose the C-045/C-046 ApprovalRequestView from an entity row and context. */
export function projectApprovalRequestView(
  row: ApprovalRequest,
  requester: PersonalAgentActorView,
  sourceAvailable: boolean,
  connectedAction?: ConnectedAction,
): ApprovalRequestView {
  const view: {
    approvalRequest: ApprovalRequestEntity;
    requester: PersonalAgentActorView;
    sourceAvailable: boolean;
    connectedAction?: ConnectedActionEntity;
  } = {
    approvalRequest: projectApprovalRequest(row),
    requester,
    sourceAvailable,
  };
  if (connectedAction !== undefined) {
    view.connectedAction = projectConnectedAction(connectedAction);
  }
  return view;
}

/** Compose the C-046 PATCH ApprovalDecisionResult. */
export function projectApprovalDecisionResult(
  row: ApprovalRequest,
  connectedAction?: ConnectedAction,
): ApprovalDecisionResult {
  const view: {
    approvalRequest: ApprovalRequestEntity;
    connectedAction?: ConnectedActionEntity;
  } = {
    approvalRequest: projectApprovalRequest(row),
  };
  if (connectedAction !== undefined) {
    view.connectedAction = projectConnectedAction(connectedAction);
  }
  return view;
}
