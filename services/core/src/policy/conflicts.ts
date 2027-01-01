import type { PolicyRule } from "../db/schema.js";
import {
  POLICY_EFFECT_RESTRICTIVENESS,
  POLICY_SCOPE_NARROWNESS,
  policyScopesOverlap,
} from "./scopes.js";
import type { PolicyGroupMembership, PolicyRuleConflict } from "./types.js";

export interface DetectPolicyConflictsInput {
  readonly candidate: PolicyRule;
  readonly existingRules: readonly PolicyRule[];
  readonly memberships: readonly PolicyGroupMembership[];
}

function samePolicyDomain(left: PolicyRule, right: PolicyRule): boolean {
  return (
    left.accountId === right.accountId &&
    left.personalAgentId === right.personalAgentId &&
    left.actionCategory === right.actionCategory
  );
}

/**
 * Order an overlapping conflicting pair into broader and narrower rules.
 * Narrower scope (friend > friendGroup > allFriends) is the narrower rule;
 * equal scope specificity resolves by the most restrictive effect so the
 * warning matches the engine's safe tie-break (FEAT-006, C-036).
 */
function orderConflict(
  candidate: PolicyRule,
  existing: PolicyRule,
): PolicyRuleConflict {
  const candidateRank = POLICY_SCOPE_NARROWNESS[candidate.scopeType];
  const existingRank = POLICY_SCOPE_NARROWNESS[existing.scopeType];
  if (candidateRank !== existingRank) {
    return candidateRank < existingRank
      ? { broaderRule: existing, narrowerRule: candidate }
      : { broaderRule: candidate, narrowerRule: existing };
  }
  return POLICY_EFFECT_RESTRICTIVENESS[candidate.effect] >=
    POLICY_EFFECT_RESTRICTIVENESS[existing.effect]
    ? { broaderRule: existing, narrowerRule: candidate }
    : { broaderRule: candidate, narrowerRule: existing };
}

/**
 * Return every existing owner rule that overlaps the candidate rule with a
 * different effect, naming both rules (C-036, FEAT-006). This is pure: no
 * rule is persisted and the owner-scoped query happens in the caller.
 */
export function detectPolicyConflicts(
  input: DetectPolicyConflictsInput,
): PolicyRuleConflict[] {
  const conflicts: PolicyRuleConflict[] = [];
  for (const existing of input.existingRules) {
    if (existing.id === input.candidate.id) {
      continue;
    }
    if (!samePolicyDomain(existing, input.candidate)) {
      continue;
    }
    if (existing.effect === input.candidate.effect) {
      continue;
    }
    if (
      !policyScopesOverlap(
        input.candidate,
        existing,
        input.memberships,
      )
    ) {
      continue;
    }
    conflicts.push(orderConflict(input.candidate, existing));
  }
  return conflicts.sort(
    (left, right) =>
      left.narrowerRule.id.localeCompare(right.narrowerRule.id) ||
      left.broaderRule.id.localeCompare(right.broaderRule.id),
  );
}
