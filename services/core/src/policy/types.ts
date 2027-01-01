import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { PolicyRule, schema } from "../db/schema.js";

/**
 * Query executor for the Policy and Approval Engine. A Drizzle transaction
 * satisfies the same shape so callers can evaluate inside a broader action
 * transaction (services/core/AGENTS.md).
 */
export type PolicyDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Policy action category from schema.md PolicyRule.actionCategory (FEAT-006). */
export type PolicyActionCategory = PolicyRule["actionCategory"];

/** Policy scope kind from schema.md PolicyRule.scopeType (FEAT-006). */
export type PolicyScopeType = PolicyRule["scopeType"];

/** Policy effect from schema.md PolicyRule.effect (FEAT-006). */
export type PolicyEffect = PolicyRule["effect"];

/** Final permission decision returned to agent-action consumers (FEAT-006). */
export type PolicyDecision = "allow" | "deny" | "approvalRequired";

/** Approval gate reason stored on ApprovalRequest (schema.md ApprovalRequest, FEAT-007). */
export type PolicyApprovalReason = "highRisk" | "overSpendLimit" | "contract";

/** Why the evaluation produced its decision. */
export type PolicyEvaluationReason =
  | "matchedAllow"
  | "matchedDeny"
  | "matchedApprovalRequired"
  | "noMatchingRule"
  | "highRisk"
  | "overSpendLimit"
  | "contract"
  | "invalidAction"
  | "accountInactive"
  | "personalAgentUnavailable";

/** Purchase details validated against the owner Account spend limit (FEAT-006, FEAT-008). */
export interface PolicyPurchase {
  readonly amountMinor: number;
  readonly currency: string;
}

/**
 * Relationship and action facts for one policy evaluation. Owner policy and
 * spend limit come from the relational store, never from this request, so a
 * personal agent cannot widen its own permission by supplying an override.
 */
export interface PolicyEvaluationQuery {
  readonly accountId: string;
  readonly personalAgentId: string;
  readonly actionCategory: PolicyActionCategory;
  readonly counterpartyAccountId?: string;
  readonly isHighRisk?: boolean;
  readonly isContract?: boolean;
  readonly purchase?: PolicyPurchase;
}

/** Pure evaluation request independent of storage (FEAT-006). */
export interface PolicyEvaluationRequest {
  readonly actionCategory: PolicyActionCategory;
  readonly counterpartyAccountId?: string | null;
  readonly friendGroupIds?: readonly string[];
  readonly isHighRisk?: boolean;
  readonly isContract?: boolean;
  readonly purchase?: PolicyPurchase;
}

/** Persisted owner policy snapshot consumed by pure evaluation. */
export interface OwnerPolicySnapshot {
  readonly accountId: string;
  readonly personalAgentId: string;
  readonly spendLimitMinor: number | null;
  readonly spendCurrency: string | null;
  readonly rules: readonly PolicyRule[];
}

/** Result of evaluating one action against the owner policy and approval gates. */
export interface PolicyEvaluationResult {
  readonly decision: PolicyDecision;
  readonly reason: PolicyEvaluationReason;
  /** Governing PolicyRule id, or null when deny-by-default or no rule matched. */
  readonly governingRuleId: string | null;
  /** ApprovalRequest.approvalReason when the decision is approvalRequired. */
  readonly approvalReason: PolicyApprovalReason | null;
  /** Every rule that matched the action category and relationship. */
  readonly matchedRuleIds: readonly string[];
}

/** One broader/narrower overlapping rule pair with different effects (C-036). */
export interface PolicyRuleConflict {
  readonly broaderRule: PolicyRule;
  readonly narrowerRule: PolicyRule;
}

/** FriendGroup membership fact used to detect friend/group scope overlap (C-036). */
export interface PolicyGroupMembership {
  readonly friendGroupId: string;
  readonly memberAccountId: string;
}
