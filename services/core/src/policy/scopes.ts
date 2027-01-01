import type { PolicyRule } from "../db/schema.js";
import type {
  PolicyEffect,
  PolicyGroupMembership,
  PolicyScopeType,
} from "./types.js";

/**
 * Scope precedence for PolicyRule conflicts (FEAT-006, schema.md PolicyRule):
 * a rule scoped to one friend is narrower than one scoped to a FriendGroup,
 * which is narrower than an all-friends rule. Lower rank is narrower.
 */
export const POLICY_SCOPE_NARROWNESS: Readonly<Record<PolicyScopeType, number>> =
  Object.freeze({
    friend: 0,
    friendGroup: 1,
    allFriends: 2,
  });

/**
 * Tie-break restrictiveness when two overlapping rules share the same scope
 * specificity: the most restrictive effect governs so an ambiguous conflict
 * can never widen a personal agent's permission (deny-by-default, FEAT-006).
 */
export const POLICY_EFFECT_RESTRICTIVENESS: Readonly<Record<PolicyEffect, number>> =
  Object.freeze({
    allow: 0,
    approvalRequired: 1,
    deny: 2,
  });

export type PolicyRuleScopeFields = Pick<
  PolicyRule,
  "scopeType" | "scopeAccountId" | "scopeFriendGroupId"
>;

/** Narrower rule sorts before broader rule. */
export function comparePolicyScopeSpecificity(
  left: PolicyRuleScopeFields,
  right: PolicyRuleScopeFields,
): number {
  return POLICY_SCOPE_NARROWNESS[left.scopeType] - POLICY_SCOPE_NARROWNESS[right.scopeType];
}

/** True when both rules govern overlapping relationships for the same owner category. */
export function policyScopesOverlap(
  left: PolicyRuleScopeFields,
  right: PolicyRuleScopeFields,
  memberships: readonly PolicyGroupMembership[],
): boolean {
  if (left.scopeType === "allFriends" || right.scopeType === "allFriends") {
    return true;
  }
  if (left.scopeType === "friend" && right.scopeType === "friend") {
    return (
      left.scopeAccountId !== null &&
      left.scopeAccountId === right.scopeAccountId
    );
  }
  if (left.scopeType === "friendGroup" && right.scopeType === "friendGroup") {
    return (
      left.scopeFriendGroupId !== null &&
      left.scopeFriendGroupId === right.scopeFriendGroupId
    );
  }

  const friendRule = left.scopeType === "friend" ? left : right;
  const groupRule = left.scopeType === "friendGroup" ? left : right;
  if (
    friendRule.scopeAccountId === null ||
    groupRule.scopeFriendGroupId === null
  ) {
    return false;
  }
  return memberships.some(
    (membership) =>
      membership.friendGroupId === groupRule.scopeFriendGroupId &&
      membership.memberAccountId === friendRule.scopeAccountId,
  );
}

/** True when a rule's scope covers one evaluated relationship. */
export function policyScopeMatchesRelationship(
  rule: Pick<PolicyRule, "scopeType" | "scopeAccountId" | "scopeFriendGroupId">,
  counterpartyAccountId: string | null | undefined,
  friendGroupIds: readonly string[],
): boolean {
  switch (rule.scopeType) {
    case "allFriends":
      return true;
    case "friend":
      return (
        counterpartyAccountId !== null &&
        counterpartyAccountId !== undefined &&
        rule.scopeAccountId === counterpartyAccountId
      );
    case "friendGroup":
      return (
        rule.scopeFriendGroupId !== null &&
        friendGroupIds.includes(rule.scopeFriendGroupId)
      );
  }
}
