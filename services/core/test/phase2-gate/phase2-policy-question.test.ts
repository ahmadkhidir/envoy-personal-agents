import { sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { successfulCompletion } from "../model-gateway/helpers.js";
import {
  apiRequest,
  asRecord,
  createAppTestDatabase,
  createAppTestStack,
  resetAppDatabase,
  signUpOwner,
  type AppTestDatabase,
  type AppTestStack,
} from "../app/helpers.js";

let database: AppTestDatabase;

beforeAll(async () => {
  database = await createAppTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetAppDatabase(database.db);
  await database.db.execute(sql`DELETE FROM private.audit_records`);
});

function newStack(): AppTestStack {
  return createAppTestStack({ db: database.db });
}

function completion(output: unknown) {
  return { ...successfulCompletion, text: JSON.stringify(output) };
}

describe("Phase 2 gate: informational questions stay answerable under deny-by-default policy (FEAT-003, FEAT-006)", () => {
  it(
    "answers a confirmed-memory question that mentions a scheduling noun instead of declining it as an unpermitted action",
    async () => {
      const stack = newStack();
      const owner = await signUpOwner(stack, {
        email: "gate-question-owner@example.test",
        displayName: "Question Owner",
      });
      const memory = await apiRequest(stack.app, "POST", "/memories", {
        token: owner.token,
        body: {
          label: "Dentist appointment",
          detailText: "Thursday at 15:30 at Riverside Dental.",
        },
      });
      expect(memory.status).toBe(201);
      const sessionResponse = await apiRequest(stack.app, "POST", "/owner-sessions", {
        token: owner.token,
        body: {},
      });
      expect(sessionResponse.status).toBe(201);
      const sessionId = asRecord(sessionResponse.body)["id"] as string;

      stack.modelTransport.enqueue(
        completion({
          answer:
            "Your dentist appointment is Thursday at 15:30 at Riverside Dental.",
        }),
      );
      const turn = await apiRequest(
        stack.app,
        "POST",
        `/owner-sessions/${sessionId}/messages`,
        {
          token: owner.token,
          body: { body: "When is my dentist appointment?" },
          correlationId: "gate-question-turn",
        },
      );
      expect(turn.status).toBe(201);
      const turnBody = asRecord(turn.body);
      expect(turnBody["status"]).toBe("completed");
      expect(stack.modelTransport.requests).toHaveLength(1);
      const agentBody = asRecord(turnBody["agentMessage"])["body"] as string;
      expect(agentBody).toContain(
        "Your dentist appointment is Thursday at 15:30 at Riverside Dental.",
      );
      expect(agentBody).not.toContain("No permission in your policy covers");
    },
    30_000,
  );
});
