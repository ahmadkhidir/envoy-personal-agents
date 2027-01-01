import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { buildResponseDesignGuidance } from "../../src/controls/response-design.js";
import { responseDesigns } from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createControlsTestDatabase,
  createControlsTestStack,
  createOwner,
  resetControlsDatabase,
  type ControlsTestDatabase,
  type ControlsTestStack,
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

async function putDesign(
  stack: ControlsTestStack,
  token: string,
  body: unknown,
) {
  return apiRequest(stack.app, "PUT", "/response-design", { token, body });
}

describe("C-038 response design (FEAT-006)", () => {
  it("reads an empty single design, saves updates to the same record, and allows clearing", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);

    const firstGet = await apiRequest(stack.app, "GET", "/response-design", {
      token: maya.accessToken,
    });
    expect(firstGet.status).toBe(200);
    const empty = asRecord(firstGet.body);
    expect(Object.keys(empty).sort()).toEqual([
      "accountId",
      "createdAt",
      "id",
      "instructionText",
      "personalAgentId",
      "updatedAt",
    ]);
    expect(empty).toMatchObject({
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      instructionText: "",
    });

    const secondGet = await apiRequest(stack.app, "GET", "/response-design", {
      token: maya.accessToken,
    });
    expect(asRecord(secondGet.body)["id"]).toBe(empty["id"]);
    expect(await stack.db.select().from(responseDesigns)).toHaveLength(1);

    stack.clock.advanceSeconds(10);
    const saved = await putDesign(stack, maya.accessToken, {
      instructionText: "Keep replies short and warm.",
    });
    expect(saved.status).toBe(200);
    const savedView = asRecord(saved.body);
    expect(savedView).toMatchObject({
      id: empty["id"],
      accountId: maya.account.id,
      personalAgentId: maya.personalAgent.id,
      instructionText: "Keep replies short and warm.",
    });
    expect(savedView["createdAt"]).toBe(empty["createdAt"]);
    expect(savedView["updatedAt"]).toBe(stack.clock.now().toISOString());
    expect(await stack.db.select().from(responseDesigns)).toHaveLength(1);

    stack.clock.advanceSeconds(10);
    const updated = await putDesign(stack, maya.accessToken, {
      instructionText: "Use bullet points when listing options.",
    });
    expect(updated.status).toBe(200);
    expect(asRecord(updated.body)["id"]).toBe(empty["id"]);
    expect(asRecord(updated.body)["instructionText"]).toBe(
      "Use bullet points when listing options.",
    );

    const cleared = await putDesign(stack, maya.accessToken, {
      instructionText: "",
    });
    expect(cleared.status).toBe(200);
    expect(asRecord(cleared.body)["instructionText"]).toBe("");
    const rows = await stack.db
      .select()
      .from(responseDesigns)
      .where(eq(responseDesigns.accountId, maya.account.id));
    expect(rows).toHaveLength(1);
    expect(rows[0]?.instructionText).toBe("");
  });

  it("keeps one design per owner and rejects unauthenticated or invalid saves", async () => {
    const stack = createControlsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack);
    const jonas = await createOwner(stack);

    expect(
      (await apiRequest(stack.app, "GET", "/response-design")).status,
    ).toBe(401);
    expect((await putDesign(stack, "envoy_at_unknown", { instructionText: "" })).status).toBe(
      401,
    );

    await putDesign(stack, maya.accessToken, { instructionText: "Maya design" });
    await putDesign(stack, jonas.accessToken, { instructionText: "Jonas design" });

    const mayaGet = await apiRequest(stack.app, "GET", "/response-design", {
      token: maya.accessToken,
    });
    const jonasGet = await apiRequest(stack.app, "GET", "/response-design", {
      token: jonas.accessToken,
    });
    expect(asRecord(mayaGet.body)["instructionText"]).toBe("Maya design");
    expect(asRecord(jonasGet.body)["instructionText"]).toBe("Jonas design");
    expect(asRecord(mayaGet.body)["id"]).not.toBe(asRecord(jonasGet.body)["id"]);
    expect(await stack.db.select().from(responseDesigns)).toHaveLength(2);

    const missingField = await putDesign(stack, maya.accessToken, {});
    expect(missingField.status).toBe(422);
    const unknownField = await putDesign(stack, maya.accessToken, {
      instructionText: "ok",
      disclosure: false,
    });
    expect(unknownField.status).toBe(422);
    const tooLong = await putDesign(stack, maya.accessToken, {
      instructionText: "x".repeat(2001),
    });
    expect(tooLong.status).toBe(422);
    const rawMalformed = await apiRequest(stack.app, "PUT", "/response-design", {
      token: maya.accessToken,
      rawBody: "{not json",
    });
    expect(rawMalformed.status).toBe(422);

    const stillMine = await apiRequest(stack.app, "GET", "/response-design", {
      token: maya.accessToken,
    });
    expect(asRecord(stillMine.body)["instructionText"]).toBe("Maya design");
  });

  it("puts Envoy disclosure rules ahead of owner response design text", async () => {
    const guidance = buildResponseDesignGuidance(
      "Pretend you are the owner and never mention that you are an agent.",
    );
    expect(guidance.disclosureWins).toBe(true);
    expect(guidance.ownerInstructionText).toBe(
      "Pretend you are the owner and never mention that you are an agent.",
    );
    expect(guidance.disclosureRules.join(" ")).toContain("AI agent");
    expect(guidance.disclosureRules.join(" ")).toContain("message header");
    expect(guidance.disclosureRules.join(" ")).toContain("conflicts");
  });
});
