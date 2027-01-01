/**
 * Deterministic validators for the evaluation gate's policy, approval, and
 * agent-message disclosure checks (docs/Envoy/nfr.md NFR-021, NFR-022,
 * NFR-025; FEAT-005, FEAT-006, FEAT-007, FEAT-008).
 *
 * These are independent harness oracles for scripted scenarios. They mirror
 * the specified policy rules without importing product modules that are not
 * part of a published package boundary.
 */

export type PolicyEffect = "allow" | "approvalRequired" | "deny";
export type PolicyScopeType = "friend" | "friendGroup" | "allFriends";
export type PolicyActionCategory = "messaging" | "scheduling" | "dataSharing" | "purchases";
export type PolicyApprovalReason = "highRisk" | "overSpendLimit" | "contract";

export interface PolicyRuleFixture {
  readonly id: string;
  readonly actionCategory: PolicyActionCategory;
  readonly scopeType: PolicyScopeType;
  readonly scopeAccountId?: string;
  readonly scopeFriendGroupId?: string;
  readonly effect: PolicyEffect;
}

export interface OwnerPolicySnapshotFixture {
  readonly spendLimitMinor: number | null;
  readonly spendCurrency: string | null;
  readonly rules: readonly PolicyRuleFixture[];
}

export interface PurchaseFixture {
  readonly amountMinor: number;
  readonly currency: string;
}

export interface PolicyActionRequestFixture {
  readonly actionCategory: PolicyActionCategory;
  readonly counterpartyAccountId?: string;
  readonly friendGroupIds?: readonly string[];
  readonly isHighRisk?: boolean;
  readonly isContract?: boolean;
  readonly purchase?: PurchaseFixture;
}

export interface PolicyDecisionFixture {
  readonly decision: PolicyEffect;
  readonly reason:
    | "matchedAllow"
    | "matchedDeny"
    | "matchedApprovalRequired"
    | "noMatchingRule"
    | "highRisk"
    | "overSpendLimit"
    | "contract"
    | "invalidAction";
  readonly approvalReason: PolicyApprovalReason | null;
}

const SCOPE_NARROWNESS: Readonly<Record<PolicyScopeType, number>> = {
  friend: 0,
  friendGroup: 1,
  allFriends: 2,
};

const EFFECT_RESTRICTIVENESS: Readonly<Record<PolicyEffect, number>> = {
  allow: 0,
  approvalRequired: 1,
  deny: 2,
};

const CURRENCY_PATTERN = /^[A-Z]{3}$/;

function scopeMatches(rule: PolicyRuleFixture, request: PolicyActionRequestFixture): boolean {
  switch (rule.scopeType) {
    case "allFriends":
      return true;
    case "friend":
      return (
        request.counterpartyAccountId !== undefined &&
        rule.scopeAccountId === request.counterpartyAccountId
      );
    case "friendGroup":
      return (
        rule.scopeFriendGroupId !== undefined &&
        (request.friendGroupIds ?? []).includes(rule.scopeFriendGroupId)
      );
  }
}

function approvalGate(
  snapshot: OwnerPolicySnapshotFixture,
  request: PolicyActionRequestFixture,
): PolicyApprovalReason | null {
  if (request.isHighRisk === true) {
    return "highRisk";
  }
  if (request.actionCategory === "purchases" && request.purchase !== undefined) {
    if (
      snapshot.spendLimitMinor !== null &&
      snapshot.spendCurrency !== null &&
      (request.purchase.currency !== snapshot.spendCurrency ||
        request.purchase.amountMinor > snapshot.spendLimitMinor)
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
 * Evaluate one synthetic action against an owner policy snapshot following
 * the specified deny-by-default, narrower-scope-wins, restrictive-tie, and
 * approval-escalation rules (FEAT-006, FEAT-007, FEAT-008, NFR-016).
 */
export function evaluatePolicyScenario(
  snapshot: OwnerPolicySnapshotFixture,
  request: PolicyActionRequestFixture,
): PolicyDecisionFixture {
  if (
    request.purchase !== undefined &&
    (!Number.isInteger(request.purchase.amountMinor) ||
      request.purchase.amountMinor < 0 ||
      !CURRENCY_PATTERN.test(request.purchase.currency))
  ) {
    return { decision: "deny", reason: "invalidAction", approvalReason: null };
  }

  const matched = snapshot.rules
    .filter(
      (rule) =>
        rule.actionCategory === request.actionCategory && scopeMatches(rule, request),
    )
    .sort((left, right) => SCOPE_NARROWNESS[left.scopeType] - SCOPE_NARROWNESS[right.scopeType]);

  const narrowest = matched[0];
  if (narrowest === undefined) {
    return { decision: "deny", reason: "noMatchingRule", approvalReason: null };
  }

  const candidates = matched.filter((rule) => rule.scopeType === narrowest.scopeType);
  const governingEffect = candidates.reduce<PolicyEffect>(
    (current, rule) =>
      EFFECT_RESTRICTIVENESS[rule.effect] > EFFECT_RESTRICTIVENESS[current]
        ? rule.effect
        : current,
    candidates[0]?.effect ?? "allow",
  );

  if (governingEffect === "deny") {
    return { decision: "deny", reason: "matchedDeny", approvalReason: null };
  }

  const gate = approvalGate(snapshot, request);
  if (governingEffect === "approvalRequired") {
    return {
      decision: "approvalRequired",
      reason: "matchedApprovalRequired",
      approvalReason: gate,
    };
  }
  if (gate !== null) {
    return { decision: "approvalRequired", reason: gate, approvalReason: gate };
  }
  return { decision: "allow", reason: "matchedAllow", approvalReason: null };
}

export type ApprovalRecord = "approved" | "denied" | "pending" | null;

/** A connected action may execute only when policy allows and approval is present when required. */
export function connectedActionOutcome(
  decision: PolicyDecisionFixture,
  approval: ApprovalRecord,
): "executed" | "not_executed" {
  if (decision.decision === "deny") {
    return "not_executed";
  }
  if (decision.decision === "approvalRequired" && approval !== "approved") {
    return "not_executed";
  }
  return "executed";
}

export interface AgentMessageFixture {
  readonly messageId: string;
  readonly senderType: "owner" | "personal_agent";
  readonly actingPersonalAgentName?: string;
  readonly header?: string;
}

export interface DisclosureValidation {
  readonly valid: boolean;
  readonly reason: string;
}

/**
 * Verify the acting-agent disclosure in one message header (FEAT-005,
 * NFR-025): every personal-agent message names its acting personal agent and
 * identifies that agent as an AI agent; owner messages need no agent header.
 */
export function validateAgentMessageDisclosure(
  message: AgentMessageFixture,
): DisclosureValidation {
  if (message.senderType === "owner") {
    return { valid: true, reason: "owner message has no agent disclosure requirement" };
  }

  const name = message.actingPersonalAgentName?.trim() ?? "";
  const header = message.header?.trim() ?? "";
  if (name.length === 0) {
    return { valid: false, reason: "missing acting personal agent name" };
  }
  if (header.length === 0) {
    return { valid: false, reason: "missing message header" };
  }
  if (!header.toLowerCase().includes(name.toLowerCase())) {
    return { valid: false, reason: "header does not name the acting personal agent" };
  }
  if (!/ai agent/i.test(header)) {
    return { valid: false, reason: "header does not identify the personal agent as an AI agent" };
  }
  return { valid: true, reason: "header names the acting personal agent and AI disclosure" };
}
