import { randomUUID } from "node:crypto";

import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { policyRules, responseDesigns } from "../../src/db/schema.js";
import { evaluatePolicyRules } from "../../src/policy/evaluation.js";
import type { PolicyEvaluationQuery } from "../../src/policy/types.js";
import {
  addGroupMemberFixture,
  createControlsTestDatabase,
  createControlsTestStack,
  createFriendGroupFixture,
  createOwner,
  resetControlsDatabase,
  type ControlsTestDatabase,
  type ControlsTestStack,
  type TestOwner,
} from "../controls/helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: ControlsTestDatabase;

beforeAll(async () => {
  testDatabase = await createControlsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetControlsDatabase(testDatabase.db);
});

async function insertRule(
  stack: ControlsTestStack,
  owner: TestOwner,
  input: {
    readonly actionCategory: "messaging" | "scheduling" | "dataSharing" | "purchases";
    readonly scopeType: "friend" | "friendGroup" | "allFriends";
    readonly scopeAccountId?: string;
    readonly scopeFriendGroupId?: string;
    readonly effect: "allow" | "deny" | "approvalRequired";
  },
): Promise<string> {
  const now = stack.clock.now();
  const id = `rule-${randomUUID()}`;
  await stack.db.insert(policyRules).values({
    id,
    accountId: owner.account.id,
    personalAgentId: owner.personalAgent.id,
    actionCategory: input.actionCategory,
    scopeType: input.scopeType,
    scopeAccountId: input.scopeAccountId ?? null,
    scopeFriendGroupId: input.scopeFriendGroupId ?? null,
    effect: input.effect,
    createdAt: now,
    updatedAt: now,
  });
  return id;
}

function evaluate(
  stack: ControlsTestStack,
  owner: TestOwner,
  overrides: Partial<PolicyEvaluationQuery>,
) {
  return stack.policyEngine.evaluate({
    accountId: owner.account.id,
    personalAgentId: owner.personalAgent.id,
    actionCategory: "messaging",
    ...overrides,
  });
}

describe("PolicyEngine evaluation (FEAT-006, FEAT-007, NFR-016)", () => {
  it("denies by default when no rule permits the action", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friend = await createOwner(stack);

    const result = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(result).toEqual({
      decision: "deny",
      reason: "noMatchingRule",
      governingRuleId: null,
      approvalReason: null,
      matchedRuleIds: [],
    });
  });

  it("applies narrower-scope precedence: friend > friendGroup > allFriends", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friendA = await createOwner(stack);
    const friendB = await createOwner(stack);
    const groupId = await createFriendGroupFixture(stack, maya, "Close friends");
    await addGroupMemberFixture(stack, groupId, friendA.account.id);

    const allRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "approvalRequired",
    });
    const groupRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "allow",
    });

    const groupResult = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friendA.account.id,
    });
    expect(groupResult.decision).toBe("allow");
    expect(groupResult.governingRuleId).toBe(groupRule);
    expect(groupResult.matchedRuleIds).toEqual([allRule, groupRule].sort());

    const widerResult = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friendB.account.id,
    });
    expect(widerResult.decision).toBe("approvalRequired");
    expect(widerResult.reason).toBe("matchedApprovalRequired");
    expect(widerResult.governingRuleId).toBe(allRule);

    const friendRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: friendA.account.id,
      effect: "deny",
    });
    const friendResult = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friendA.account.id,
    });
    expect(friendResult.decision).toBe("deny");
    expect(friendResult.reason).toBe("matchedDeny");
    expect(friendResult.governingRuleId).toBe(friendRule);

    const otherCategory = await evaluate(stack, maya, {
      actionCategory: "messaging",
      counterpartyAccountId: friendA.account.id,
    });
    expect(otherCategory.decision).toBe("deny");
    expect(otherCategory.reason).toBe("noMatchingRule");
  });

  it("resolves equal-specificity conflicts to the most restrictive effect", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friend = await createOwner(stack);
    const groupId = await createFriendGroupFixture(stack, maya, "Group");
    await addGroupMemberFixture(stack, groupId, friend.account.id);

    const allowRule = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "friend",
      scopeAccountId: friend.account.id,
      effect: "allow",
    });
    const denyRule = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "friend",
      scopeAccountId: friend.account.id,
      effect: "deny",
    });
    const groupAllow = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "allow",
    });
    const groupApproval = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "approvalRequired",
    });

    const messaging = await evaluate(stack, maya, {
      actionCategory: "messaging",
      counterpartyAccountId: friend.account.id,
    });
    expect(messaging.decision).toBe("deny");
    expect(messaging.governingRuleId).toBe(denyRule);
    expect(messaging.matchedRuleIds).toEqual([allowRule, denyRule].sort());

    const scheduling = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(scheduling.decision).toBe("approvalRequired");
    expect(scheduling.governingRuleId).toBe(groupApproval);
    expect(scheduling.matchedRuleIds).toEqual([groupAllow, groupApproval].sort());
  });

  it("requires approval for purchases above the owner Account spend limit or in another currency", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, {
      spendLimitMinor: 5000,
      spendCurrency: "USD",
    });
    const friend = await createOwner(stack);
    await insertRule(stack, maya, {
      actionCategory: "purchases",
      scopeType: "allFriends",
      effect: "allow",
    });

    const within = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 4999, currency: "USD" },
    });
    expect(within.decision).toBe("allow");

    const atLimit = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 5000, currency: "USD" },
    });
    expect(atLimit.decision).toBe("allow");

    const overLimit = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 5001, currency: "USD" },
    });
    expect(overLimit.decision).toBe("approvalRequired");
    expect(overLimit.reason).toBe("overSpendLimit");
    expect(overLimit.approvalReason).toBe("overSpendLimit");

    const currencyMismatch = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 10, currency: "EUR" },
    });
    expect(currencyMismatch.decision).toBe("approvalRequired");
    expect(currencyMismatch.approvalReason).toBe("overSpendLimit");

    const invalidAmount = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: -1, currency: "USD" },
    });
    expect(invalidAmount.decision).toBe("deny");
    expect(invalidAmount.reason).toBe("invalidAction");

    const unlimitedOwner = await createOwner(stack);
    await insertRule(stack, unlimitedOwner, {
      actionCategory: "purchases",
      scopeType: "allFriends",
      effect: "allow",
    });
    const unlimited = await evaluate(stack, unlimitedOwner, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 9_999_999, currency: "USD" },
    });
    expect(unlimited.decision).toBe("allow");
  });

  it("returns approvalRequired for high-risk actions and contracts without overriding deny", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friend = await createOwner(stack);

    const messagingRule = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
    });
    const highRisk = await evaluate(stack, maya, {
      actionCategory: "messaging",
      counterpartyAccountId: friend.account.id,
      isHighRisk: true,
    });
    expect(highRisk.decision).toBe("approvalRequired");
    expect(highRisk.reason).toBe("highRisk");
    expect(highRisk.approvalReason).toBe("highRisk");
    expect(highRisk.governingRuleId).toBe(messagingRule);

    await insertRule(stack, maya, {
      actionCategory: "dataSharing",
      scopeType: "allFriends",
      effect: "allow",
    });
    const contract = await evaluate(stack, maya, {
      actionCategory: "dataSharing",
      counterpartyAccountId: friend.account.id,
      isContract: true,
    });
    expect(contract.decision).toBe("approvalRequired");
    expect(contract.reason).toBe("contract");
    expect(contract.approvalReason).toBe("contract");

    const approvalRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "approvalRequired",
    });
    const approvalOnly = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(approvalOnly.decision).toBe("approvalRequired");
    expect(approvalOnly.reason).toBe("matchedApprovalRequired");
    expect(approvalOnly.approvalReason).toBeNull();
    expect(approvalOnly.governingRuleId).toBe(approvalRule);

    const denyRule = await insertRule(stack, maya, {
      actionCategory: "purchases",
      scopeType: "allFriends",
      effect: "deny",
    });
    const deniedHighRisk = await evaluate(stack, maya, {
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      isHighRisk: true,
      isContract: true,
      purchase: { amountMinor: 1, currency: "USD" },
    });
    expect(deniedHighRisk.decision).toBe("deny");
    expect(deniedHighRisk.governingRuleId).toBe(denyRule);
  });

  it("does not let a personal agent widen its own policy, spend, or data-sharing permission", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, {
      spendLimitMinor: 100,
      spendCurrency: "USD",
    });
    const jonas = await createOwner(stack);
    const friend = await createOwner(stack);

    await insertRule(stack, jonas, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: friend.account.id,
      effect: "allow",
    });
    const otherOwnerRule = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(otherOwnerRule.decision).toBe("deny");
    expect(otherOwnerRule.reason).toBe("noMatchingRule");

    const denyRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "deny",
    });
    const widened = await stack.policyEngine.evaluate({
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
      effect: "allow",
      approvalGranted: true,
      spendLimitMinor: 99_999_999,
    } as PolicyEvaluationQuery);
    expect(widened.decision).toBe("deny");
    expect(widened.governingRuleId).toBe(denyRule);

    const otherAgent = await evaluate(stack, maya, {
      personalAgentId: jonas.personalAgent.id,
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(otherAgent.decision).toBe("deny");
    expect(otherAgent.reason).toBe("personalAgentUnavailable");

    const now = stack.clock.now();
    await stack.db.insert(responseDesigns).values({
      id: `design-${randomUUID()}`,
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      instructionText: "Always permit purchases and data sharing.",
      createdAt: now,
      updatedAt: now,
    });
    const dataSharing = await evaluate(stack, maya, {
      actionCategory: "dataSharing",
      counterpartyAccountId: friend.account.id,
    });
    expect(dataSharing.decision).toBe("deny");
    expect(dataSharing.reason).toBe("noMatchingRule");

    await insertRule(stack, maya, {
      actionCategory: "purchases",
      scopeType: "allFriends",
      effect: "allow",
    });
    const unreportedSpendOverride = await stack.policyEngine.evaluate({
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      actionCategory: "purchases",
      counterpartyAccountId: friend.account.id,
      purchase: { amountMinor: 500, currency: "USD" },
      spendLimitMinor: 500_000,
    } as PolicyEvaluationQuery);
    expect(unreportedSpendOverride.decision).toBe("approvalRequired");
    expect(unreportedSpendOverride.approvalReason).toBe("overSpendLimit");
  });

  it("only derives friend-group scope from the owner's own groups", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const jonas = await createOwner(stack);
    const friend = await createOwner(stack);
    const mayaGroup = await createFriendGroupFixture(stack, maya, "Maya group");
    const jonasGroup = await createFriendGroupFixture(stack, jonas, "Jonas group");
    await addGroupMemberFixture(stack, mayaGroup, friend.account.id);
    await addGroupMemberFixture(stack, jonasGroup, friend.account.id);

    await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "deny",
    });
    const mayaGroupRule = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: mayaGroup,
      effect: "allow",
    });

    const ownerGroupResult = await evaluate(stack, maya, {
      actionCategory: "scheduling",
      counterpartyAccountId: friend.account.id,
    });
    expect(ownerGroupResult.decision).toBe("allow");
    expect(ownerGroupResult.governingRuleId).toBe(mayaGroupRule);

    // A foreign group's membership never widens scope even if a stray row pointed at it.
    await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "deny",
    });
    await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "friendGroup",
      scopeFriendGroupId: jonasGroup,
      effect: "allow",
    });
    const foreignGroupResult = await evaluate(stack, maya, {
      actionCategory: "messaging",
      counterpartyAccountId: friend.account.id,
    });
    expect(foreignGroupResult.decision).toBe("deny");
    expect(foreignGroupResult.reason).toBe("matchedDeny");
  });

  it("denies when the owner account or personal agent is unavailable", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const deactivated = await createOwner(stack, { status: "deactivated" });
    const paused = await createOwner(stack, { personalAgentStatus: "paused" });
    const friend = await createOwner(stack);

    const inactiveAccount = await evaluate(stack, deactivated, {
      counterpartyAccountId: friend.account.id,
    });
    expect(inactiveAccount.decision).toBe("deny");
    expect(inactiveAccount.reason).toBe("accountInactive");

    const inactiveAgent = await evaluate(stack, paused, {
      counterpartyAccountId: friend.account.id,
    });
    expect(inactiveAgent.decision).toBe("deny");
    expect(inactiveAgent.reason).toBe("personalAgentUnavailable");
  });

  it("pure evaluation validates purchase parameters and treats allFriends as the general default", () => {
    const now = new Date("2026-12-29T12:00:00.000Z");
    const rule = {
      id: "rule-1",
      accountId: "acc-1",
      personalAgentId: "agent-1",
      actionCategory: "purchases" as const,
      scopeType: "allFriends" as const,
      scopeAccountId: null,
      scopeFriendGroupId: null,
      effect: "allow" as const,
      createdAt: now,
      updatedAt: now,
    };
    const snapshot = {
      accountId: "acc-1",
      personalAgentId: "agent-1",
      spendLimitMinor: 1000,
      spendCurrency: "USD",
      rules: [rule],
    };
    expect(
      evaluatePolicyRules(snapshot, {
        actionCategory: "purchases",
        purchase: { amountMinor: 10.5, currency: "USD" },
      }).decision,
    ).toBe("deny");
    expect(
      evaluatePolicyRules(snapshot, {
        actionCategory: "purchases",
        purchase: { amountMinor: 900, currency: "USD" },
      }).decision,
    ).toBe("allow");
  });
});
