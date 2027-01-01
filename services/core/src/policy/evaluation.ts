import type { PolicyRule } from "../db/schema.js";
import {
  comparePolicyScopeSpecificity,
  POLICY_EFFECT_RESTRICTIVENESS,
  policyScopeMatchesRelationship,
} from "./scopes.js";
import type {
  OwnerPolicySnapshot,
  PolicyApprovalReason,
  PolicyEffect,
  PolicyEvaluationRequest,
  PolicyEvaluationResult,
  PolicyPurchase,
} from "./types.js";

const CURRENCY_PATTERN = /^[A-Z]{3}$/;

function isRestrictiveEffect(effect: PolicyEffect): number {
  return POLICY_EFFECT_RESTRICTIVENESS[effect];
}

function isSamePolicyDomain(
  rule: PolicyRule,
  snapshot: OwnerPolicySnapshot,
  actionCategory: PolicyEvaluationRequest["actionCategory"],
): boolean {
  return (
    rule.accountId === snapshot.accountId &&
    rule.personalAgentId === snapshot.personalAgentId &&
    rule.actionCategory === actionCategory
  );
}

function isValidPurchase(purchase: PolicyPurchase): boolean {
  return (
    Number.isInteger(purchase.amountMinor) &&
    purchase.amountMinor >= 0 &&
    CURRENCY_PATTERN.test(purchase.currency)
  );
}

/**
 * Approval gates that can only escalate an allowed rule (FEAT-006, FEAT-007,
 * FEAT-008): a high-risk action, a purchase above the owner Account spend
 * limit, or a contract always requires owner approval. A currency mismatch
 * cannot prove the purchase is within the limit, so it also requires approval.
 */
function approvalGateFor(
  snapshot: OwnerPolicySnapshot,
  request: PolicyEvaluationRequest,
): PolicyApprovalReason | null {
  if (request.isHighRisk === true) {
    return "highRisk";
  }
  if (request.actionCategory === "purchases" && request.purchase !== undefined) {
    const limitMinor = snapshot.spendLimitMinor;
    const limitCurrency = snapshot.spendCurrency;
    if (
      limitMinor !== null &&
      limitCurrency !== null &&
      (request.purchase.currency !== limitCurrency ||
        request.purchase.amountMinor > limitMinor)
    ) {
      return "overSpendLimit";
    }
  }
  if (request.isContract === true) {
    return "contract";
  }
  return null;
}

/**
 * Pure policy evaluation against one owner's persisted snapshot (FEAT-006,
 * NFR-016). Missing permission denies; the narrowest matching scope governs;
 * equal-specificity conflicts resolve to the most restrictive effect; and
 * approval gates may only escalate an allowed action, never override a deny.
 * No caller-supplied permission, approval, or spend value is accepted.
 */
export function evaluatePolicyRules(
  snapshot: OwnerPolicySnapshot,
  request: PolicyEvaluationRequest,
): PolicyEvaluationResult {
  if (request.purchase !== undefined && !isValidPurchase(request.purchase)) {
    return {
      decision: "deny",
      reason: "invalidAction",
      governingRuleId: null,
      approvalReason: null,
      matchedRuleIds: [],
    };
  }

  const groupIds = request.friendGroupIds ?? [];
  const matched = snapshot.rules
    .filter(
      (rule) =>
        isSamePolicyDomain(rule, snapshot, request.actionCategory) &&
        policyScopeMatchesRelationship(
          rule,
          request.counterpartyAccountId,
          groupIds,
        ),
    )
    .sort((left, right) => comparePolicyScopeSpecificity(left, right) || left.id.localeCompare(right.id));

  if (matched.length === 0) {
    return {
      decision: "deny",
      reason: "noMatchingRule",
      governingRuleId: null,
      approvalReason: null,
      matchedRuleIds: [],
    };
  }

  const narrowest = matched[0];
  if (narrowest === undefined) {
    return {
      decision: "deny",
      reason: "noMatchingRule",
      governingRuleId: null,
      approvalReason: null,
      matchedRuleIds: [],
    };
  }
  const narrowestRank = narrowest.scopeType;
  const candidates = matched.filter((rule) => rule.scopeType === narrowestRank);

  const governingEffect = candidates.reduce<PolicyEffect>(
    (current, rule) =>
      isRestrictiveEffect(rule.effect) > isRestrictiveEffect(current)
        ? rule.effect
        : current,
    candidates[0]?.effect ?? "allow",
  );
  const governingRules = candidates
    .filter((rule) => rule.effect === governingEffect)
    .sort(
      (left, right) =>
        right.updatedAt.getTime() - left.updatedAt.getTime() ||
        left.id.localeCompare(right.id),
    );
  const governingRule = governingRules[0];
  const governingRuleId = governingRule?.id ?? null;
  const matchedRuleIds = matched.map((rule) => rule.id).sort();

  if (governingEffect === "deny") {
    return {
      decision: "deny",
      reason: "matchedDeny",
      governingRuleId,
      approvalReason: null,
      matchedRuleIds,
    };
  }

  const gate = approvalGateFor(snapshot, request);
  if (governingEffect === "approvalRequired") {
    return {
      decision: "approvalRequired",
      reason: "matchedApprovalRequired",
      governingRuleId,
      approvalReason: gate,
      matchedRuleIds,
    };
  }

  if (gate !== null) {
    return {
      decision: "approvalRequired",
      reason: gate,
      governingRuleId,
      approvalReason: gate,
      matchedRuleIds,
    };
  }

  return {
    decision: "allow",
    reason: "matchedAllow",
    governingRuleId,
    approvalReason: null,
    matchedRuleIds,
  };
}
