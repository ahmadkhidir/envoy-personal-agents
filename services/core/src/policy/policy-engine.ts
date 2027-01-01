import { and, eq } from "drizzle-orm";

import {
  accounts,
  friendGroupMembers,
  friendGroups,
  personalAgents,
  policyRules,
  type PolicyRule,
} from "../db/schema.js";
import { evaluatePolicyRules } from "./evaluation.js";
import type {
  OwnerPolicySnapshot,
  PolicyDatabase,
  PolicyDecision,
  PolicyEvaluationQuery,
  PolicyEvaluationReason,
  PolicyEvaluationResult,
} from "./types.js";

export interface PolicyEngineDependencies {
  readonly db: PolicyDatabase;
  readonly clock?: () => Date;
}

function denied(
  reason: Extract<
    PolicyEvaluationReason,
    "accountInactive" | "personalAgentUnavailable"
  >,
): PolicyEvaluationResult {
  return {
    decision: "deny",
    reason,
    governingRuleId: null,
    approvalReason: null,
    matchedRuleIds: [],
  };
}

/**
 * Policy and Approval Engine evaluation (FEAT-006, FEAT-007, FEAT-008,
 * NFR-016). Every evaluation reads the owner's persisted PolicyRule rows and
 * Account spend limit from the relational store, scoped to the owner account
 * and their single personal agent. Inputs carry only action facts, never
 * permissions, approvals, or spend values, so a personal agent can never
 * widen its own policy, approval, spend, or data-sharing permission.
 */
export class PolicyEngine {
  private readonly db: PolicyDatabase;

  constructor(dependencies: PolicyEngineDependencies) {
    this.db = dependencies.db;
  }

  /** Evaluate allow, deny, or approvalRequired for one agent action. */
  async evaluate(query: PolicyEvaluationQuery): Promise<PolicyEvaluationResult> {
    const [account] = await this.db
      .select({
        status: accounts.status,
        spendLimitMinor: accounts.spendLimitMinor,
        spendCurrency: accounts.spendCurrency,
      })
      .from(accounts)
      .where(eq(accounts.id, query.accountId))
      .limit(1);
    if (account === undefined || account.status !== "active") {
      return denied("accountInactive");
    }

    const [agent] = await this.db
      .select({ id: personalAgents.id, status: personalAgents.status })
      .from(personalAgents)
      .where(
        and(
          eq(personalAgents.id, query.personalAgentId),
          eq(personalAgents.accountId, query.accountId),
        ),
      )
      .limit(1);
    if (agent === undefined || agent.status !== "active") {
      return denied("personalAgentUnavailable");
    }

    const rules: PolicyRule[] = await this.db
      .select()
      .from(policyRules)
      .where(
        and(
          eq(policyRules.accountId, query.accountId),
          eq(policyRules.personalAgentId, query.personalAgentId),
          eq(policyRules.actionCategory, query.actionCategory),
        ),
      );

    let friendGroupIds: string[] = [];
    if (query.counterpartyAccountId !== undefined) {
      const memberships = await this.db
        .select({ friendGroupId: friendGroupMembers.friendGroupId })
        .from(friendGroupMembers)
        .innerJoin(friendGroups, eq(friendGroups.id, friendGroupMembers.friendGroupId))
        .where(
          and(
            eq(friendGroups.ownerAccountId, query.accountId),
            eq(friendGroupMembers.memberAccountId, query.counterpartyAccountId),
          ),
        );
      friendGroupIds = [...new Set(memberships.map((row) => row.friendGroupId))];
    }

    const snapshot: OwnerPolicySnapshot = {
      accountId: query.accountId,
      personalAgentId: query.personalAgentId,
      spendLimitMinor: account.spendLimitMinor,
      spendCurrency: account.spendCurrency,
      rules,
    };

    return evaluatePolicyRules(snapshot, {
      actionCategory: query.actionCategory,
      ...(query.counterpartyAccountId === undefined
        ? {}
        : { counterpartyAccountId: query.counterpartyAccountId }),
      friendGroupIds,
      ...(query.isHighRisk === undefined ? {} : { isHighRisk: query.isHighRisk }),
      ...(query.isContract === undefined ? {} : { isContract: query.isContract }),
      ...(query.purchase === undefined ? {} : { purchase: query.purchase }),
    });
  }
}

export function createPolicyEngine(
  dependencies: PolicyEngineDependencies,
): PolicyEngine {
  return new PolicyEngine(dependencies);
}

/** Convenience predicate used by Orchestrator consumers that only need the decision. */
export function isPolicyDecisionAllowing(decision: PolicyDecision): boolean {
  return decision === "allow";
}
