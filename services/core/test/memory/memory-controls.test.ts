import { eq, sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { confirmedMemories } from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createMemoryTestDatabase,
  createMemoryTestStack,
  createOwner,
  createOwnerSession,
  deleteMemory,
  listMemories,
  patchMemory,
  postMemory,
  resetMemoryDatabase,
  type MemoryTestDatabase,
  type MemoryTestStack,
  type TestOwner,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: MemoryTestDatabase;

beforeAll(async () => {
  testDatabase = await createMemoryTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetMemoryDatabase(testDatabase.db);
});

function itemsOf(response: { readonly body: unknown }): Record<string, unknown>[] {
  const items = asRecord(response.body)["items"];
  if (!Array.isArray(items)) {
    throw new Error("Expected an items array.");
  }
  return items.map((item) => asRecord(item));
}

async function createOwnerPair(stack: MemoryTestStack): Promise<{
  readonly first: TestOwner;
  readonly second: TestOwner;
}> {
  const first = await createOwner(stack);
  const second = await createOwner(stack);
  return { first, second };
}

describe("C-043/C-044 authentication and boundary validation (FEAT-010)", () => {
  it("rejects missing or unknown bearer credentials on every memory route", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const routes: readonly [string, string, unknown?][] = [
      ["GET", "/memories"],
      ["POST", "/memories", { label: "Coffee", detailText: "Oat milk latte" }],
      ["PATCH", "/memories/memory-1", { label: "Tea" }],
      ["DELETE", "/memories/memory-1"],
    ];

    for (const [method, path, body] of routes) {
      const missing = await apiRequest(stack.app, method, path, {
        ...(body === undefined ? {} : { body }),
      });
      expect(missing.status).toBe(401);
      expect(asRecord(missing.body)["code"]).toBe("unauthorized");

      const unknown = await apiRequest(stack.app, method, path, {
        token: "envoy_at_unknown",
        ...(body === undefined ? {} : { body }),
      });
      expect(unknown.status).toBe(401);
      expect(asRecord(unknown.body)["code"]).toBe("unauthorized");
    }

    const stored = await stack.db.select().from(confirmedMemories);
    expect(stored).toHaveLength(0);
    expect(owner.accessToken.length).toBeGreaterThan(0);
  });

  it("rejects unknown query fields, duplicate status params, and unvalidated status values", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    for (const query of [
      "?owner=someone-else",
      "?status=active&status=deleted",
      "?status=pending",
    ]) {
      const response = await listMemories(stack, owner, query);
      expect(response.status).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }
  });

  it("rejects unknown fields and malformed JSON on create and correct", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const created = await postMemory(stack, owner, {
      label: "Coffee",
      detailText: "Oat milk latte",
      status: "active",
    });
    expect(created.status).toBe(400);
    expect(asRecord(created.body)["code"]).toBe("invalid_request");

    const proposal = await postMemory(stack, owner, {
      label: "Coffee",
      detailText: "Oat milk latte",
      proposalId: "proposal-1",
    });
    expect(proposal.status).toBe(400);

    const valid = await postMemory(stack, owner, {
      label: "Coffee",
      detailText: "Oat milk latte",
    });
    const memoryId = asRecord(valid.body)["id"];
    if (typeof memoryId !== "string") {
      throw new Error("Expected a memory id.");
    }

    const unknownField = await patchMemory(stack, owner, memoryId, {
      label: "Tea",
      confirmedAt: "2026-01-01T00:00:00.000Z",
    });
    expect(unknownField.status).toBe(400);

    const malformed = await apiRequest(stack.app, "POST", "/memories", {
      token: owner.accessToken,
      body: "{not-json",
    });
    expect(malformed.status).toBe(400);
    expect(asRecord(malformed.body)["code"]).toBe("invalid_request");

    const stored = await stack.db.select().from(confirmedMemories);
    expect(stored).toHaveLength(1);
    expect(stored[0]).toMatchObject({
      label: "Coffee",
      detailText: "Oat milk latte",
    });
  });
});

describe("C-043 confirmed memory list and create (FEAT-010)", () => {
  it("creates an active confirmed memory with confirmedAt and owner agent references", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const confirmedAt = stack.clock.now();

    const response = await postMemory(stack, owner, {
      label: "  Coffee order  ",
      detailText: "  Oat milk latte, no sugar  ",
    });

    expect(response.status).toBe(201);
    const memory = asRecord(response.body);
    expect(Object.keys(memory).sort()).toEqual([
      "accountId",
      "confirmedAt",
      "detailText",
      "id",
      "label",
      "personalAgentId",
      "status",
      "updatedAt",
    ]);
    expect(memory).toMatchObject({
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      label: "Coffee order",
      detailText: "Oat milk latte, no sugar",
      status: "active",
      confirmedAt: confirmedAt.toISOString(),
      updatedAt: confirmedAt.toISOString(),
    });
    expect(memory).not.toHaveProperty("deletedAt");
    expect(memory).not.toHaveProperty("sourceOwnerSessionId");
    expect(typeof memory["id"]).toBe("string");

    const list = await listMemories(stack, owner);
    expect(list.status).toBe(200);
    expect(itemsOf(list)).toEqual([memory]);
  });

  it("accepts an owner-owned sourceOwnerSessionId and refuses unknown or another owner's session", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const { first, second } = await createOwnerPair(stack);
    const ownSession = await createOwnerSession(stack, first);
    const otherSession = await createOwnerSession(stack, second);

    const accepted = await postMemory(stack, first, {
      label: "Project",
      detailText: "Ships in March",
      sourceOwnerSessionId: ownSession.id,
    });
    expect(accepted.status).toBe(201);
    expect(asRecord(accepted.body)).toMatchObject({
      sourceOwnerSessionId: ownSession.id,
    });

    const anotherOwner = await postMemory(stack, first, {
      label: "Other",
      detailText: "Should not save",
      sourceOwnerSessionId: otherSession.id,
    });
    expect(anotherOwner.status).toBe(400);
    expect(asRecord(anotherOwner.body)["code"]).toBe("invalid_request");

    const unknown = await postMemory(stack, first, {
      label: "Unknown",
      detailText: "Should not save",
      sourceOwnerSessionId: "missing-session",
    });
    expect(unknown.status).toBe(400);

    const stored = await stack.db.select().from(confirmedMemories);
    expect(stored).toHaveLength(1);
    expect(stored[0]?.["sourceOwnerSessionId"]).toBe(ownSession.id);
  });

  it("refuses empty, whitespace-only, and over-length label or detail text without saving", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const invalidBodies: readonly Record<string, unknown>[] = [
      { label: "", detailText: "Detail" },
      { label: "Label", detailText: "" },
      { label: "   ", detailText: "Detail" },
      { label: "Label", detailText: " \n\t " },
      { label: "x".repeat(101), detailText: "Detail" },
      { label: "Label", detailText: "x".repeat(5001) },
      { label: "Label" },
      { detailText: "Detail" },
    ];

    for (const body of invalidBodies) {
      const response = await postMemory(stack, owner, body);
      expect(response.status).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }

    expect(await stack.db.select().from(confirmedMemories)).toHaveLength(0);
  });

  it("lists active details by default, supports the deleted filter, and isolates owners", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const { first, second } = await createOwnerPair(stack);

    const activeCreated = await postMemory(stack, first, {
      label: "First",
      detailText: "Active detail",
    });
    stack.clock.advanceSeconds(1);
    const deletedCreated = await postMemory(stack, first, {
      label: "Second",
      detailText: "Will be deleted",
    });
    await postMemory(stack, second, {
      label: "Other owner",
      detailText: "Not visible to first",
    });

    const deletedId = asRecord(deletedCreated.body)["id"];
    if (typeof deletedId !== "string") {
      throw new Error("Expected a memory id.");
    }
    const deleted = await deleteMemory(stack, first, deletedId);
    expect(deleted.status).toBe(200);

    const defaultList = await listMemories(stack, first);
    expect(defaultList.status).toBe(200);
    expect(itemsOf(defaultList).map((item) => item["id"])).toEqual([
      asRecord(activeCreated.body)["id"],
    ]);

    const activeList = await listMemories(stack, first, "?status=active");
    expect(itemsOf(activeList).map((item) => item["id"])).toEqual([
      asRecord(activeCreated.body)["id"],
    ]);

    const deletedList = await listMemories(stack, first, "?status=deleted");
    expect(itemsOf(deletedList)).toHaveLength(1);
    expect(itemsOf(deletedList)[0]).toMatchObject({
      id: deletedId,
      status: "deleted",
    });

    const secondList = await listMemories(stack, second);
    expect(itemsOf(secondList).map((item) => item["label"])).toEqual(["Other owner"]);

    const activeForSessions = await stack.service.listActiveMemories(first.account.id);
    expect(activeForSessions.map((item) => item.id)).toEqual([
      asRecord(activeCreated.body)["id"],
    ]);
  });

  it("refuses saving when the owner has no personal agent", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    // Remove the provisioned agent to exercise the fail-closed state guard.
    // Deleting it also cascades owner sessions; this owner has none.
    await stack.db.execute(sql`DELETE FROM personal_agents WHERE id = ${owner.personalAgent.id}`);

    const response = await postMemory(stack, owner, {
      label: "Coffee",
      detailText: "Oat milk latte",
    });
    expect(response.status).toBe(409);
    expect(asRecord(response.body)["code"]).toBe("personal_agent_unavailable");
    expect(await stack.db.select().from(confirmedMemories)).toHaveLength(0);
  });
});

describe("C-044 confirmed memory correction and deletion (FEAT-010)", () => {
  async function seedMemory(
    stack: MemoryTestStack,
    owner: TestOwner,
    label = "Coffee",
    detailText = "Oat milk latte",
  ): Promise<Record<string, unknown>> {
    const response = await postMemory(stack, owner, { label, detailText });
    expect(response.status).toBe(201);
    return asRecord(response.body);
  }

  it("updates only the supplied fields on an active record and advances updatedAt", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const memory = await seedMemory(stack, owner);
    const memoryId = memory["id"];
    if (typeof memoryId !== "string") {
      throw new Error("Expected a memory id.");
    }
    const confirmedAt = memory["confirmedAt"];

    stack.clock.advanceSeconds(10);
    const labelOnly = await patchMemory(stack, owner, memoryId, { label: "Drink" });
    expect(labelOnly.status).toBe(200);
    expect(asRecord(labelOnly.body)).toMatchObject({
      id: memoryId,
      label: "Drink",
      detailText: "Oat milk latte",
      confirmedAt,
      updatedAt: stack.clock.now().toISOString(),
    });

    stack.clock.advanceSeconds(10);
    const detailOnly = await patchMemory(stack, owner, memoryId, {
      detailText: "Whole milk cappuccino",
    });
    expect(detailOnly.status).toBe(200);
    expect(asRecord(detailOnly.body)).toMatchObject({
      label: "Drink",
      detailText: "Whole milk cappuccino",
      updatedAt: stack.clock.now().toISOString(),
    });

    stack.clock.advanceSeconds(10);
    const both = await patchMemory(stack, owner, memoryId, {
      label: "Breakfast",
      detailText: "Oatmeal with berries",
    });
    expect(both.status).toBe(200);
    expect(asRecord(both.body)).toMatchObject({
      label: "Breakfast",
      detailText: "Oatmeal with berries",
      updatedAt: stack.clock.now().toISOString(),
    });

    const [stored] = await stack.db.select().from(confirmedMemories);
    expect(stored).toMatchObject({
      label: "Breakfast",
      detailText: "Oatmeal with berries",
      status: "active",
    });
  });

  it("refuses empty corrections and leaves the existing detail unchanged", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const memory = await seedMemory(stack, owner);
    const memoryId = memory["id"];
    if (typeof memoryId !== "string") {
      throw new Error("Expected a memory id.");
    }

    const invalidBodies: readonly Record<string, unknown>[] = [
      {},
      { label: "" },
      { detailText: "" },
      { label: "   " },
      { detailText: " \n " },
      { label: "x".repeat(101) },
      { detailText: "x".repeat(5001) },
      { label: "", detailText: "Replacement" },
    ];

    for (const body of invalidBodies) {
      const response = await patchMemory(stack, owner, memoryId, body);
      expect(response.status).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }

    const list = await listMemories(stack, owner);
    expect(itemsOf(list)).toEqual([memory]);
  });

  it("marks deletion with deletedAt, hides it from active lists immediately, and is idempotent", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const memory = await seedMemory(stack, owner);
    const memoryId = memory["id"];
    if (typeof memoryId !== "string") {
      throw new Error("Expected a memory id.");
    }

    stack.clock.advanceSeconds(5);
    const deletedAt = stack.clock.now().toISOString();
    const deleted = await deleteMemory(stack, owner, memoryId);
    expect(deleted.status).toBe(200);
    expect(asRecord(deleted.body)).toMatchObject({
      id: memoryId,
      status: "deleted",
      deletedAt,
      updatedAt: deletedAt,
    });

    const activeList = await listMemories(stack, owner);
    expect(itemsOf(activeList)).toEqual([]);
    const activeForSessions = await stack.service.listActiveMemories(owner.account.id);
    expect(activeForSessions).toEqual([]);
    const deletedList = await listMemories(stack, owner, "?status=deleted");
    expect(itemsOf(deletedList)).toEqual([asRecord(deleted.body)]);

    stack.clock.advanceSeconds(5);
    const repeated = await deleteMemory(stack, owner, memoryId);
    expect(repeated.status).toBe(200);
    expect(repeated.body).toEqual(deleted.body);
  });

  it("follows contract statuses for missing, owned-inactive, and another owner's records", async () => {
    const stack = createMemoryTestStack({ db: testDatabase.db });
    const { first, second } = await createOwnerPair(stack);
    const firstMemory = await seedMemory(stack, first, "First", "Owner one detail");
    const secondMemory = await seedMemory(stack, second, "Second", "Owner two detail");
    const firstId = firstMemory["id"];
    const secondId = secondMemory["id"];
    if (typeof firstId !== "string" || typeof secondId !== "string") {
      throw new Error("Expected memory ids.");
    }

    const missingPatch = await patchMemory(stack, first, "missing-id", { label: "x" });
    expect(missingPatch.status).toBe(404);
    expect(asRecord(missingPatch.body)["code"]).toBe("memory_not_found");

    const missingDelete = await deleteMemory(stack, first, "missing-id");
    expect(missingDelete.status).toBe(404);

    const crossPatch = await patchMemory(stack, first, secondId, { label: "Stolen" });
    expect(crossPatch.status).toBe(404);
    expect(asRecord(crossPatch.body)["code"]).toBe("memory_not_found");

    const crossDelete = await deleteMemory(stack, first, secondId);
    expect(crossDelete.status).toBe(404);

    const [secondStored] = await stack.db
      .select()
      .from(confirmedMemories)
      .where(eq(confirmedMemories.id, secondId));
    expect(secondStored).toMatchObject({
      label: "Second",
      detailText: "Owner two detail",
      status: "active",
    });

    const secondList = await listMemories(stack, second);
    expect(itemsOf(secondList)).toEqual([secondMemory]);

    const deleted = await deleteMemory(stack, first, firstId);
    expect(deleted.status).toBe(200);

    const inactivePatch = await patchMemory(stack, first, firstId, { label: "Revived" });
    expect(inactivePatch.status).toBe(409);
    expect(asRecord(inactivePatch.body)["code"]).toBe("memory_not_active");

    const deletedList = await listMemories(stack, first, "?status=deleted");
    expect(itemsOf(deletedList)).toHaveLength(1);
    expect(itemsOf(deletedList)[0]).toMatchObject({
      id: firstId,
      label: "First",
      detailText: "Owner one detail",
      status: "deleted",
    });
  });
});
