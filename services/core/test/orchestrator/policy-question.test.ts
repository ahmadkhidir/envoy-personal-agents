import { randomUUID } from "node:crypto";

import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { confirmedMemories, friendThreads } from "../../src/db/schema.js";
import { successfulCompletion } from "../model-gateway/helpers.js";
import {
  asRecord,
  sendOwnerMessageViaApi,
  startSession,
} from "../sessions/helpers.js";
import {
  createFriendsTestDatabase,
  createOrchestratorTestStack,
  createSessionOwner,
  resetFriendsDatabase,
  type FriendsTestDatabase,
} from "./helpers.js";

let database: FriendsTestDatabase;

beforeAll(async () => {
  database = await createFriendsTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetFriendsDatabase(database.db);
  await database.db.delete(friendThreads);
});

function completion(output: unknown) {
  return { ...successfulCompletion, text: JSON.stringify(output) };
}

describe("informational owner questions stay model-answered without a policy rule (FEAT-003, FEAT-006, C-027)", () => {
  it("reaches the pinned model and answers a confirmed-memory appointment question", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const now = stack.clock.now();
    await database.db.insert(confirmedMemories).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      label: "Dentist appointment",
      detailText: "Thursday at 15:30 at Riverside Dental.",
      status: "active",
      confirmedAt: now,
      deletedAt: null,
      updatedAt: now,
    });
    const session = await startSession(stack, owner);
    const answer =
      "Your dentist appointment is Thursday at 15:30 at Riverside Dental.";
    stack.transport.enqueue(completion({ answer }));

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "When is my dentist appointment?" },
      correlationId: "corr-policy-question-model",
    });

    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    const agentBody = asRecord(result["agentMessage"])["body"] as string;
    expect(agentBody).toContain(answer);
    expect(agentBody).not.toContain("No permission in your policy covers");
    expect(stack.transport.requests).toHaveLength(1);
    const promptContext = JSON.parse(
      stack.transport.requests[0]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(promptContext["intent"]).toBe("turnAnswer");
    expect(JSON.stringify(promptContext)).toContain(
      "Thursday at 15:30 at Riverside Dental.",
    );
  });

  it("still declines policy-gated action requests, including polite question form", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);

    for (const body of [
      "Book a dentist appointment for tomorrow",
      "Can you book a dentist appointment for tomorrow?",
    ]) {
      const before = stack.transport.requests.length;
      const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
        body: { body },
        correlationId: `corr-policy-action-${body.length}`,
      });
      expect(response.status).toBe(201);
      const result = asRecord(response.body);
      expect(result["status"]).toBe("completed");
      const agentBody = asRecord(result["agentMessage"])["body"] as string;
      expect(agentBody).toContain(
        "No permission in your policy covers scheduling",
      );
      expect(agentBody).not.toContain("rephrasing or clarifying");
      expect(stack.transport.requests).toHaveLength(before);
    }
  });
});
