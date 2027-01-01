import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { policyRules } from "../../src/db/schema.js";
import {
  addGroupMemberFixture,
  apiRequest,
  asRecord,
  createControlsTestDatabase,
  createControlsTestStack,
  createFriendGroupFixture,
  createOwner,
  resetControlsDatabase,
  type ControlsTestDatabase,
  type ControlsTestStack,
  type TestOwner,
} from "./helpers.js";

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

function itemsOf(body: unknown): Record<string, unknown>[] {
  const items = asRecord(body)["items"];
  if (!Array.isArray(items)) {
    throw new Error("Expected an items array.");
  }
  return items.map((entry) => asRecord(entry));
}

function conflictsOf(body: unknown): Record<string, unknown>[] {
  const conflicts = asRecord(body)["conflicts"];
  if (!Array.isArray(conflicts)) {
    throw new Error("Expected a conflicts array.");
  }
  return conflicts.map((entry) => asRecord(entry));
}

async function createRuleViaApi(
  stack: ControlsTestStack,
  owner: TestOwner,
  body: Record<string, unknown>,
) {
  return apiRequest(stack.app, "POST", "/policy-rules", {
    token: owner.accessToken,
    body,
  });
}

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

describe("C-035 policy rule list and create (FEAT-006)", () => {
  it("lists only the owner's rules and creates rules with exact contract shapes", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { displayName: "Maya Lin" });
    const jonas = await createOwner(stack, { displayName: "Jonas Park" });
    const groupId = await createFriendGroupFixture(stack, maya, "Close friends");

    const friendCreated = await createRuleViaApi(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: jonas.account.id,
      effect: "allow",
    });
    expect(friendCreated.status).toBe(201);
    const friendRule = asRecord(friendCreated.body);
    expect(Object.keys(friendRule).sort()).toEqual([
      "accountId",
      "actionCategory",
      "createdAt",
      "effect",
      "id",
      "personalAgentId",
      "scopeAccountId",
      "scopeType",
      "updatedAt",
    ]);
    expect(friendRule).toMatchObject({
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: jonas.account.id,
      effect: "allow",
    });
    expect(friendRule["createdAt"]).toBe(stack.clock.now().toISOString());
    expect(friendRule["updatedAt"]).toBe(stack.clock.now().toISOString());

    stack.clock.advanceSeconds(1);
    const groupCreated = await createRuleViaApi(stack, maya, {
      actionCategory: "dataSharing",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "approvalRequired",
    });
    expect(groupCreated.status).toBe(201);
    expect(asRecord(groupCreated.body)).toMatchObject({
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "approvalRequired",
    });

    stack.clock.advanceSeconds(1);
    const allCreated = await createRuleViaApi(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "deny",
    });
    expect(allCreated.status).toBe(201);
    expect(Object.keys(asRecord(allCreated.body)).sort()).toEqual([
      "accountId",
      "actionCategory",
      "createdAt",
      "effect",
      "id",
      "personalAgentId",
      "scopeType",
      "updatedAt",
    ]);

    const jonasCreated = await createRuleViaApi(stack, jonas, {
      actionCategory: "purchases",
      scopeType: "allFriends",
      effect: "allow",
    });
    expect(jonasCreated.status).toBe(201);

    const mayaList = await apiRequest(stack.app, "GET", "/policy-rules", {
      token: maya.accessToken,
    });
    expect(mayaList.status).toBe(200);
    const mayaItems = itemsOf(mayaList.body);
    expect(mayaItems.map((item) => item["id"])).toEqual([
      friendRule["id"],
      asRecord(groupCreated.body)["id"],
      asRecord(allCreated.body)["id"],
    ]);
    const serialized = JSON.stringify(mayaList.body);
    expect(serialized).not.toContain("maya@example");
    expect(serialized).not.toContain("Jonas Park");

    const jonasList = await apiRequest(stack.app, "GET", "/policy-rules", {
      token: jonas.accessToken,
    });
    expect(itemsOf(jonasList.body)).toHaveLength(1);
    expect(itemsOf(jonasList.body)[0]?.["accountId"]).toBe(jonas.account.id);
  });

  it("rejects unauthenticated, malformed, and scope-invalid creations without saving", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const jonas = await createOwner(stack);
    const otherGroupId = await createFriendGroupFixture(stack, jonas, "Jonas group");
    const mayaGroupId = await createFriendGroupFixture(stack, maya, "Maya group");

    expect(
      (await apiRequest(stack.app, "GET", "/policy-rules")).status,
    ).toBe(401);
    expect(
      (
        await apiRequest(stack.app, "POST", "/policy-rules", {
          body: {
            actionCategory: "messaging",
            scopeType: "allFriends",
            effect: "allow",
          },
        })
      ).status,
    ).toBe(401);
    expect(
      (
        await apiRequest(stack.app, "GET", "/policy-rules?owner=someone-else", {
          token: maya.accessToken,
        })
      ).status,
    ).toBe(400);

    const unknownField = await createRuleViaApi(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
      accountId: jonas.account.id,
    });
    expect(unknownField.status).toBe(400);
    expect(asRecord(unknownField.body)["code"]).toBe("invalid_request");

    const invalidEnum = await createRuleViaApi(stack, maya, {
      actionCategory: "travel",
      scopeType: "allFriends",
      effect: "allow",
    });
    expect(invalidEnum.status).toBe(400);

    const missingEffect = await createRuleViaApi(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
    });
    expect(missingEffect.status).toBe(400);

    const invalidScopes: readonly Record<string, unknown>[] = [
      {
        actionCategory: "messaging",
        scopeType: "friend",
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: jonas.account.id,
        scopeFriendGroupId: mayaGroupId,
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "friendGroup",
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "allFriends",
        scopeAccountId: jonas.account.id,
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: maya.account.id,
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: `missing-${randomUUID()}`,
        effect: "allow",
      },
      {
        actionCategory: "messaging",
        scopeType: "friendGroup",
        scopeFriendGroupId: otherGroupId,
        effect: "allow",
      },
    ];
    for (const body of invalidScopes) {
      const response = await createRuleViaApi(stack, maya, body);
      expect(response.status).toBe(422);
      expect(asRecord(response.body)["code"]).toBe("validation_error");
    }

    expect(await stack.db.select().from(policyRules)).toHaveLength(0);
  });

  it("refuses creation for an inactive account or personal agent", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const inactiveAgentOwner = await createOwner(stack, {
      personalAgentStatus: "paused",
    });
    const inactiveAccountOwner = await createOwner(stack, { status: "deactivated" });

    for (const owner of [inactiveAgentOwner, inactiveAccountOwner]) {
      const response = await createRuleViaApi(stack, owner, {
        actionCategory: "messaging",
        scopeType: "allFriends",
        effect: "allow",
      });
      expect(response.status).toBe(403);
      expect(["account_inactive", "personal_agent_unavailable"]).toContain(
        asRecord(response.body)["code"],
      );
    }
    expect(await stack.db.select().from(policyRules)).toHaveLength(0);
    expect(
      (
        await createRuleViaApi(stack, maya, {
          actionCategory: "messaging",
          scopeType: "allFriends",
          effect: "allow",
        })
      ).status,
    ).toBe(201);
  });
});

describe("C-036 policy rule conflict validation (FEAT-006)", () => {
  it("returns every overlapping broader/narrower pair with different effects without saving", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friendA = await createOwner(stack, { displayName: "Friend A" });
    const friendB = await createOwner(stack, { displayName: "Friend B" });
    const groupId = await createFriendGroupFixture(stack, maya, "Group A");
    await addGroupMemberFixture(stack, groupId, friendA.account.id);

    const allFriendsDeny = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "deny",
    });
    const groupApproval = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "approvalRequired",
    });
    const friendAApproval = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: friendA.account.id,
      effect: "approvalRequired",
    });
    const friendBAllow = await insertRule(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: friendB.account.id,
      effect: "allow",
    });
    const messagingAllow = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
    });

    const response = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: maya.accessToken,
      body: {
        actionCategory: "scheduling",
        scopeType: "friend",
        scopeAccountId: friendA.account.id,
        effect: "allow",
      },
    });
    expect(response.status).toBe(200);
    const conflicts = conflictsOf(response.body);
    expect(conflicts).toHaveLength(3);

    const narrowIds = conflicts.map(
      (conflict) => asRecord(conflict["narrowerRule"])["id"],
    );
    const broaderIds = conflicts.map(
      (conflict) => asRecord(conflict["broaderRule"])["id"],
    );
    const pairs = conflicts.map((conflict) => ({
      broader: asRecord(conflict["broaderRule"]),
      narrower: asRecord(conflict["narrowerRule"]),
    }));

    // A friend-scoped candidate is narrower than allFriends and friendGroup.
    const vsAllFriends = pairs.find((pair) => pair.broader["id"] === allFriendsDeny);
    expect(vsAllFriends).toBeDefined();
    expect(vsAllFriends?.narrower["scopeType"]).toBe("friend");
    expect(vsAllFriends?.narrower["effect"]).toBe("allow");
    expect(vsAllFriends?.broader["effect"]).toBe("deny");

    const vsGroup = pairs.find((pair) => pair.broader["id"] === groupApproval);
    expect(vsGroup).toBeDefined();
    expect(vsGroup?.narrower["scopeType"]).toBe("friend");

    // Equal-scope conflict names both rules with the more restrictive rule as narrower.
    const vsSameScope = pairs.find(
      (pair) =>
        pair.narrower["id"] === friendAApproval &&
        pair.broader["id"] !== allFriendsDeny &&
        pair.broader["id"] !== groupApproval,
    );
    expect(vsSameScope).toBeDefined();
    expect(vsSameScope?.broader["id"]).not.toBe(friendAApproval);
    expect(vsSameScope?.narrower["effect"]).toBe("approvalRequired");

    expect(narrowIds).not.toContain(friendBAllow);
    expect(narrowIds).not.toContain(messagingAllow);
    expect(broaderIds).not.toContain(friendBAllow);

    expect(await stack.db.select().from(policyRules)).toHaveLength(5);
    expect(
      (await stack.db.select().from(policyRules)).some(
        (row) => row.id !== allFriendsDeny && row.id !== groupApproval &&
          row.id !== friendAApproval && row.id !== friendBAllow &&
          row.id !== messagingAllow,
      ),
    ).toBe(false);
  });

  it("excludes the edited rule itself and returns no conflict for equal effects", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friendA = await createOwner(stack);
    const existing = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "friend",
      scopeAccountId: friendA.account.id,
      effect: "deny",
    });
    const broader = await insertRule(stack, maya, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
    });

    const editing = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: maya.accessToken,
      body: {
        policyRuleId: existing,
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: friendA.account.id,
        effect: "approvalRequired",
      },
    });
    expect(editing.status).toBe(200);
    const editingConflicts = conflictsOf(editing.body);
    expect(editingConflicts).toHaveLength(1);
    expect(asRecord(editingConflicts[0]?.["broaderRule"])["id"]).toBe(broader);
    expect(asRecord(editingConflicts[0]?.["narrowerRule"])["accountId"]).toBe(
      maya.account.id,
    );
    expect(asRecord(editingConflicts[0]?.["narrowerRule"])["id"]).toBe(existing);

    const otherOwner = await createOwner(stack);
    await insertRule(stack, otherOwner, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "allow",
    });
    const sameEffect = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: otherOwner.accessToken,
      body: {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: friendA.account.id,
        effect: "allow",
      },
    });
    expect(sameEffect.status).toBe(200);
    expect(conflictsOf(sameEffect.body)).toEqual([]);
  });

  it("ignores another owner's rules and rejects another owner's rule id or scope", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const jonas = await createOwner(stack);
    const mayaFriend = await createOwner(stack);
    await insertRule(stack, jonas, {
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "deny",
    });

    const isolated = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: maya.accessToken,
      body: {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: mayaFriend.account.id,
        effect: "allow",
      },
    });
    expect(isolated.status).toBe(200);
    expect(conflictsOf(isolated.body)).toEqual([]);

    const foreignRule = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: maya.accessToken,
      body: {
        policyRuleId: "rule-owned-by-jonas",
        actionCategory: "messaging",
        scopeType: "allFriends",
        effect: "allow",
      },
    });
    expect(foreignRule.status).toBe(422);

    const jonasGroup = await createFriendGroupFixture(stack, jonas, "Jonas group");
    const foreignGroup = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: maya.accessToken,
      body: {
        actionCategory: "messaging",
        scopeType: "friendGroup",
        scopeFriendGroupId: jonasGroup,
        effect: "allow",
      },
    });
    expect(foreignGroup.status).toBe(422);
    expect(await stack.db.select().from(policyRules)).toHaveLength(1);
  });
});

describe("C-037 policy rule edit and deletion (FEAT-006)", () => {
  it("edits fields, switches scope types cleanly, and keeps ownership boundaries", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const jonas = await createOwner(stack);
    const friend = await createOwner(stack);
    const groupId = await createFriendGroupFixture(stack, maya, "Maya group");

    const created = await createRuleViaApi(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friend",
      scopeAccountId: friend.account.id,
      effect: "allow",
    });
    const rule = asRecord(created.body);
    const ruleId = rule["id"] as string;

    stack.clock.advanceSeconds(5);
    const edited = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      {
        token: maya.accessToken,
        body: { effect: "deny" },
      },
    );
    expect(edited.status).toBe(200);
    expect(asRecord(edited.body)).toMatchObject({
      id: ruleId,
      effect: "deny",
      scopeType: "friend",
      scopeAccountId: friend.account.id,
    });
    expect(asRecord(edited.body)["updatedAt"]).toBe(
      stack.clock.now().toISOString(),
    );

    stack.clock.advanceSeconds(1);
    const switchedToAll = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      {
        token: maya.accessToken,
        body: { scopeType: "allFriends", effect: "allow" },
      },
    );
    expect(switchedToAll.status).toBe(200);
    expect(Object.keys(asRecord(switchedToAll.body)).sort()).toEqual([
      "accountId",
      "actionCategory",
      "createdAt",
      "effect",
      "id",
      "personalAgentId",
      "scopeType",
      "updatedAt",
    ]);

    stack.clock.advanceSeconds(1);
    const switchedToGroup = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      {
        token: maya.accessToken,
        body: { scopeType: "friendGroup", scopeFriendGroupId: groupId },
      },
    );
    expect(switchedToGroup.status).toBe(200);
    expect(asRecord(switchedToGroup.body)).toMatchObject({
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
    });
    expect(asRecord(switchedToGroup.body)["scopeAccountId"]).toBeUndefined();

    const emptyPatch = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      { token: maya.accessToken, body: {} },
    );
    expect(emptyPatch.status).toBe(400);

    const invalidSwitch = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      {
        token: maya.accessToken,
        body: { scopeType: "friend" },
      },
    );
    expect(invalidSwitch.status).toBe(422);

    const mixedFields = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      {
        token: maya.accessToken,
        body: { scopeAccountId: friend.account.id },
      },
    );
    expect(mixedFields.status).toBe(422);

    const foreignPatch = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${ruleId}`,
      { token: jonas.accessToken, body: { effect: "deny" } },
    );
    expect(foreignPatch.status).toBe(404);

    const foreignDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/policy-rules/${ruleId}`,
      { token: jonas.accessToken },
    );
    expect(foreignDelete.status).toBe(404);
    const stillThere = await stack.db
      .select()
      .from(policyRules)
      .where(eq(policyRules.id, ruleId));
    expect(stillThere).toHaveLength(1);
    expect(stillThere[0]?.effect).toBe("allow");
  });

  it("deletes a rule so actions fall back to the next matching rule or deny", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const friend = await createOwner(stack);
    const groupId = await createFriendGroupFixture(stack, maya, "Group");
    await addGroupMemberFixture(stack, groupId, friend.account.id);

    const allFriends = await createRuleViaApi(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "allFriends",
      effect: "deny",
    });
    const group = await createRuleViaApi(stack, maya, {
      actionCategory: "scheduling",
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      effect: "allow",
    });
    const groupRuleId = asRecord(group.body)["id"] as string;
    const allRuleId = asRecord(allFriends.body)["id"] as string;

    const evaluate = () =>
      stack.policyEngine.evaluate({
        accountId: maya.account.id,
        personalAgentId: maya.personalAgent.id,
        actionCategory: "scheduling",
        counterpartyAccountId: friend.account.id,
      });

    expect((await evaluate()).decision).toBe("allow");

    const deletedGroup = await apiRequest(
      stack.app,
      "DELETE",
      `/policy-rules/${groupRuleId}`,
      { token: maya.accessToken },
    );
    expect(deletedGroup.status).toBe(204);
    expect((await evaluate()).decision).toBe("deny");

    const deletedAll = await apiRequest(
      stack.app,
      "DELETE",
      `/policy-rules/${allRuleId}`,
      { token: maya.accessToken },
    );
    expect(deletedAll.status).toBe(204);
    const result = await evaluate();
    expect(result.decision).toBe("deny");
    expect(result.reason).toBe("noMatchingRule");

    const missing = await apiRequest(
      stack.app,
      "DELETE",
      `/policy-rules/${allRuleId}`,
      { token: maya.accessToken },
    );
    expect(missing.status).toBe(404);
  });
});
