import { randomUUID } from "node:crypto";

import { eq, sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import {
  friendGroupMembers,
  friendGroups,
  policyRules,
} from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createFriendsTestDatabase,
  createFriendsTestStack,
  createOwner,
  inviteViaApi,
  makeActiveFriends,
  resetFriendsDatabase,
  type FriendsTestDatabase,
  type FriendsTestStack,
  type TestOwner,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: FriendsTestDatabase;

beforeAll(async () => {
  testDatabase = await createFriendsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetFriendsDatabase(testDatabase.db);
});

function groupOf(body: unknown): Record<string, unknown> {
  return asRecord(asRecord(body)["friendGroup"]);
}

function membersOf(body: unknown): Record<string, unknown>[] {
  return asRecord(body)["members"] as Record<string, unknown>[];
}

async function createGroup(
  stack: FriendsTestStack,
  owner: TestOwner,
  name: string,
  memberAccountIds: readonly string[],
): Promise<{ status: number; body: Record<string, unknown>; groupId: string }> {
  const response = await apiRequest(stack.app, "POST", "/friend-groups", {
    token: owner.accessToken,
    body: { name, memberAccountIds },
  });
  const body = asRecord(response.body);
  return {
    status: response.status,
    body,
    groupId: response.status === 201 ? (groupOf(body)["id"] as string) : "",
  };
}

async function insertPolicyRule(
  stack: FriendsTestStack,
  owner: TestOwner,
  input: {
    readonly scopeType: "friend" | "friendGroup" | "allFriends";
    readonly scopeAccountId?: string;
    readonly scopeFriendGroupId?: string;
    readonly actionCategory: "messaging" | "scheduling" | "dataSharing" | "purchases";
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
    ...(input.scopeAccountId === undefined
      ? {}
      : { scopeAccountId: input.scopeAccountId }),
    ...(input.scopeFriendGroupId === undefined
      ? {}
      : { scopeFriendGroupId: input.scopeFriendGroupId }),
    effect: input.effect,
    createdAt: now,
    updatedAt: now,
  });
  return id;
}

describe("C-023 friend groups (FEAT-002, FEAT-006)", () => {
  it("creates owner-scoped groups only from consenting mutual friends and lists members without emails", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, {
      email: "maya@example.test",
      displayName: "Maya Lin",
    });
    const jonas = await createOwner(stack, {
      email: "jonas@example.test",
      displayName: "Jonas Park",
    });
    const priya = await createOwner(stack, {
      email: "priya@example.test",
      displayName: "Priya Shah",
    });
    await makeActiveFriends(stack, maya, jonas);
    await makeActiveFriends(stack, maya, priya);

    stack.clock.advanceSeconds(5);
    const created = await createGroup(stack, maya, "  Close friends  ", [
      jonas.account.id,
      priya.account.id,
      jonas.account.id,
    ]);
    expect(created.status).toBe(201);
    expect(Object.keys(created.body).sort()).toEqual(["friendGroup", "members"]);
    const group = groupOf(created.body);
    expect(Object.keys(group).sort()).toEqual([
      "createdAt",
      "id",
      "name",
      "ownerAccountId",
      "updatedAt",
    ]);
    expect(group).toMatchObject({
      ownerAccountId: maya.account.id,
      name: "Close friends",
    });

    const members = membersOf(created.body);
    expect(members).toHaveLength(2);
    expect(members.map((entry) => asRecord(entry["member"])["id"]).sort()).toEqual(
      [jonas.account.id, priya.account.id].sort(),
    );
    for (const entry of members) {
      expect(Object.keys(entry).sort()).toEqual(["member", "membership"]);
      const membership = asRecord(entry["membership"]);
      expect(Object.keys(membership).sort()).toEqual([
        "createdAt",
        "friendGroupId",
        "id",
        "memberAccountId",
      ]);
      expect(membership["friendGroupId"]).toBe(group["id"]);
      expect(Object.keys(asRecord(entry["member"])).sort()).toEqual([
        "displayName",
        "id",
      ]);
    }
    const serialized = JSON.stringify(created.body);
    expect(serialized).not.toContain("jonas@example.test");
    expect(serialized).not.toContain("priya@example.test");
    expect(serialized).not.toContain("Maya Lin");

    const mayaList = await apiRequest(stack.app, "GET", "/friend-groups", {
      token: maya.accessToken,
    });
    expect(mayaList.status).toBe(200);
    expect((asRecord(mayaList.body)["items"] as unknown[]).length).toBe(1);
    const jonasList = await apiRequest(stack.app, "GET", "/friend-groups", {
      token: jonas.accessToken,
    });
    expect(jonasList.status).toBe(200);
    expect(asRecord(jonasList.body)["items"]).toEqual([]);
    expect(
      (await apiRequest(stack.app, "GET", "/friend-groups")).status,
    ).toBe(401);

    const empty = await createGroup(stack, maya, "Empty group", []);
    expect(empty.status).toBe(201);
    expect(membersOf(empty.body)).toEqual([]);
  });

  it("refuses non-consenting, unrelated, blocked, self, and unknown accounts without creating a group", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const pending = await createOwner(stack, { email: "pending@example.test" });
    const stranger = await createOwner(stack, { email: "stranger@example.test" });
    const blocked = await createOwner(stack, { email: "blocked@example.test" });
    await inviteViaApi(stack, maya, pending.account.email);
    const blockedFriendship = await makeActiveFriends(stack, maya, blocked);
    await apiRequest(stack.app, "POST", `/friendships/${blockedFriendship}/block`, {
      token: maya.accessToken,
    });

    for (const memberId of [
      pending.account.id,
      stranger.account.id,
      blocked.account.id,
      maya.account.id,
      "unknown-account",
    ]) {
      const response = await apiRequest(stack.app, "POST", "/friend-groups", {
        token: maya.accessToken,
        body: { name: "Not allowed", memberAccountIds: [memberId] },
      });
      expect(response.status, memberId).toBe(422);
      expect(asRecord(response.body)["code"]).toBe("ineligible_friend_group_member");
    }

    expect(await stack.db.select().from(friendGroups)).toHaveLength(0);
    expect(await stack.db.select().from(friendGroupMembers)).toHaveLength(0);
  });

  it("rejects malformed group create payloads with no persisted rows", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });

    const invalidBodies: unknown[] = [
      {},
      { name: "Only name" },
      { name: "   ", memberAccountIds: [] },
      { name: "x".repeat(51), memberAccountIds: [] },
      { name: "Valid", memberAccountIds: "not-array" },
      { name: "Valid", memberAccountIds: [""] },
      { name: "Valid", memberAccountIds: [], extra: true },
    ];
    for (const body of invalidBodies) {
      const response = await apiRequest(stack.app, "POST", "/friend-groups", {
        token: maya.accessToken,
        body,
      });
      expect(response.status).toBe(400);
    }
    const malformed = await apiRequest(stack.app, "POST", "/friend-groups", {
      token: maya.accessToken,
      rawBody: "{",
    });
    expect(malformed.status).toBe(400);
    expect(
      (
        await apiRequest(stack.app, "POST", "/friend-groups", {
          body: { name: "No token", memberAccountIds: [] },
        })
      ).status,
    ).toBe(401);
    expect(await stack.db.select().from(friendGroups)).toHaveLength(0);
  });
});

describe("C-024 friend group update and atomic deletion (FEAT-006)", () => {
  it("renames and replaces members owner-scoped while preserving unspecified fields", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const priya = await createOwner(stack, { email: "priya@example.test" });
    const pending = await createOwner(stack, { email: "pending@example.test" });
    await makeActiveFriends(stack, maya, jonas);
    await makeActiveFriends(stack, maya, priya);
    await inviteViaApi(stack, maya, pending.account.email);

    const created = await createGroup(stack, maya, "Original", [jonas.account.id]);
    const groupId = created.groupId;
    const originalMembershipId = asRecord(membersOf(created.body)[0]?.["membership"])["id"];

    stack.clock.advanceSeconds(5);
    const renamed = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
      body: { name: "Renamed" },
    });
    expect(renamed.status).toBe(200);
    expect(groupOf(renamed.body)["name"]).toBe("Renamed");
    expect(membersOf(renamed.body)).toHaveLength(1);
    expect(asRecord(membersOf(renamed.body)[0]?.["membership"])["id"]).toBe(
      originalMembershipId,
    );

    stack.clock.advanceSeconds(5);
    const replaced = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
      body: { memberAccountIds: [priya.account.id, priya.account.id] },
    });
    expect(replaced.status).toBe(200);
    expect(groupOf(replaced.body)["name"]).toBe("Renamed");
    expect(membersOf(replaced.body).map((entry) => asRecord(entry["member"])["id"])).toEqual([
      priya.account.id,
    ]);

    stack.clock.advanceSeconds(5);
    const both = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
      body: { name: "Trio", memberAccountIds: [jonas.account.id, priya.account.id] },
    });
    expect(both.status).toBe(200);
    expect(groupOf(both.body)["name"]).toBe("Trio");
    expect(membersOf(both.body)).toHaveLength(2);

    const invalidMember = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
      body: { name: "Should not save", memberAccountIds: [pending.account.id] },
    });
    expect(invalidMember.status).toBe(422);
    const [unchanged] = await stack.db
      .select()
      .from(friendGroups)
      .where(eq(friendGroups.id, groupId));
    expect(unchanged?.name).toBe("Trio");
    expect(
      await stack.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, groupId)),
    ).toHaveLength(2);

    const cleared = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
      body: { memberAccountIds: [] },
    });
    expect(cleared.status).toBe(200);
    expect(membersOf(cleared.body)).toEqual([]);

    const foreign = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: jonas.accessToken,
      body: { name: "Hijacked" },
    });
    expect(foreign.status).toBe(404);
    const unknown = await apiRequest(stack.app, "PATCH", `/friend-groups/${randomUUID()}`, {
      token: maya.accessToken,
      body: { name: "Missing" },
    });
    expect(unknown.status).toBe(404);
    const invalidBodies: unknown[] = [{}, { name: "" }, { extra: true }, { name: "x".repeat(51) }];
    for (const body of invalidBodies) {
      const response = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
        token: maya.accessToken,
        body,
      });
      expect(response.status).toBe(400);
    }
    expect(
      (
        await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
          body: { name: "No auth" },
        })
      ).status,
    ).toBe(401);
  });

  it("deletes a group, memberships, and scoped policy rules atomically and preserves broader rules", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const priya = await createOwner(stack, { email: "priya@example.test" });
    await makeActiveFriends(stack, maya, jonas);
    await makeActiveFriends(stack, maya, priya);

    const created = await createGroup(stack, maya, "Close friends", [
      jonas.account.id,
      priya.account.id,
    ]);
    const groupId = created.groupId;
    const scopedMessaging = await insertPolicyRule(stack, maya, {
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      actionCategory: "messaging",
      effect: "allow",
    });
    const scopedScheduling = await insertPolicyRule(stack, maya, {
      scopeType: "friendGroup",
      scopeFriendGroupId: groupId,
      actionCategory: "scheduling",
      effect: "approvalRequired",
    });
    const friendRule = await insertPolicyRule(stack, maya, {
      scopeType: "friend",
      scopeAccountId: jonas.account.id,
      actionCategory: "messaging",
      effect: "deny",
    });
    const allFriendsRule = await insertPolicyRule(stack, maya, {
      scopeType: "allFriends",
      actionCategory: "dataSharing",
      effect: "allow",
    });

    const deleted = await apiRequest(stack.app, "DELETE", `/friend-groups/${groupId}`, {
      token: maya.accessToken,
    });
    expect(deleted.status).toBe(204);
    expect(deleted.text).toBe("");

    expect(
      await stack.db.select().from(friendGroups).where(eq(friendGroups.id, groupId)),
    ).toHaveLength(0);
    expect(
      await stack.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, groupId)),
    ).toHaveLength(0);
    const remainingRuleIds = (
      await stack.db
        .select({ id: policyRules.id })
        .from(policyRules)
        .where(eq(policyRules.accountId, maya.account.id))
    )
      .map((row) => row.id)
      .sort();
    expect(remainingRuleIds).toEqual([friendRule, allFriendsRule].sort());
    expect(remainingRuleIds).not.toContain(scopedMessaging);
    expect(remainingRuleIds).not.toContain(scopedScheduling);

    const second = await createGroup(stack, maya, "Reportable", [jonas.account.id]);
    const secondRule = await insertPolicyRule(stack, maya, {
      scopeType: "friendGroup",
      scopeFriendGroupId: second.groupId,
      actionCategory: "purchases",
      effect: "deny",
    });
    const secondResult = await stack.friendsService.deleteFriendGroup(
      maya.account.id,
      second.groupId,
    );
    expect(secondResult).toEqual({
      friendGroupId: second.groupId,
      deletedMembershipCount: 1,
      deletedPolicyRules: [
        { id: secondRule, actionCategory: "purchases", effect: "deny" },
      ],
      fallbackSemantics: "nextMatchingRuleOrDeny",
    });
  });

  it("returns 404 for another owner's group and leaves group, memberships, and rules unchanged", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    await makeActiveFriends(stack, maya, jonas);

    const created = await createGroup(stack, maya, "Private group", [jonas.account.id]);
    const scopedRule = await insertPolicyRule(stack, maya, {
      scopeType: "friendGroup",
      scopeFriendGroupId: created.groupId,
      actionCategory: "messaging",
      effect: "allow",
    });

    const foreignDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friend-groups/${created.groupId}`,
      { token: jonas.accessToken },
    );
    expect(foreignDelete.status).toBe(404);
    const unknownDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friend-groups/${randomUUID()}`,
      { token: maya.accessToken },
    );
    expect(unknownDelete.status).toBe(404);
    expect(
      (
        await apiRequest(stack.app, "DELETE", `/friend-groups/${created.groupId}`)
      ).status,
    ).toBe(401);

    expect(
      await stack.db.select().from(friendGroups).where(eq(friendGroups.id, created.groupId)),
    ).toHaveLength(1);
    expect(
      await stack.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, created.groupId)),
    ).toHaveLength(1);
    expect(
      await stack.db.select().from(policyRules).where(eq(policyRules.id, scopedRule)),
    ).toHaveLength(1);
  });

  it("rolls back group, memberships, and scoped rules when the group delete fails", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    await makeActiveFriends(stack, maya, jonas);

    const created = await createGroup(stack, maya, "Atomic group", [jonas.account.id]);
    const scopedRule = await insertPolicyRule(stack, maya, {
      scopeType: "friendGroup",
      scopeFriendGroupId: created.groupId,
      actionCategory: "messaging",
      effect: "allow",
    });

    try {
      await stack.db.execute(sql`
        CREATE OR REPLACE FUNCTION fail_friend_group_delete() RETURNS trigger AS $$
        BEGIN
          RAISE EXCEPTION 'forced friend group delete failure';
        END;
        $$ LANGUAGE plpgsql
      `);
      await stack.db.execute(sql`
        CREATE TRIGGER fail_friend_group_delete_trigger
        BEFORE DELETE ON friend_groups
        FOR EACH ROW EXECUTE FUNCTION fail_friend_group_delete()
      `);

      const failed = await apiRequest(
        stack.app,
        "DELETE",
        `/friend-groups/${created.groupId}`,
        { token: maya.accessToken },
      );
      expect(failed.status).toBe(500);
      expect(asRecord(failed.body)["code"]).toBe("internal_error");
    } finally {
      await stack.db.execute(
        sql`DROP TRIGGER IF EXISTS fail_friend_group_delete_trigger ON friend_groups`,
      );
      await stack.db.execute(
        sql`DROP FUNCTION IF EXISTS fail_friend_group_delete()`,
      );
    }

    expect(
      await stack.db.select().from(friendGroups).where(eq(friendGroups.id, created.groupId)),
    ).toHaveLength(1);
    expect(
      await stack.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, created.groupId)),
    ).toHaveLength(1);
    expect(
      await stack.db.select().from(policyRules).where(eq(policyRules.id, scopedRule)),
    ).toHaveLength(1);
  });
});
