import { describe, expect, it } from "vitest";

import {
  FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA,
  FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA,
  FEAT003_TURN_ANSWER_OUTPUT_SCHEMA,
  getPromptDefinition,
  PROMPT_DEFINITIONS,
  PROMPT_IDS,
} from "../../src/model-gateway/prompts.js";

describe("FEAT-003 versioned prompt artifacts", () => {
  it("defines a versioned system instruction and output schema for every required prompt", () => {
    expect(PROMPT_IDS).toEqual([
      "feat003.turnAnswer",
      "feat003.currentSessionSearch",
      "feat003.memoryProposal",
      "feat003.friendThreadProposal",
      "feat003.addParticipantProposal",
    ]);

    for (const id of PROMPT_IDS) {
      const definition = getPromptDefinition(id);
      expect(definition.id).toBe(id);
      expect(definition.featureId).toBe("FEAT-003");
      expect(definition.version).toMatch(/^\d+\.\d+\.\d+$/);
      expect(definition.systemInstruction.length).toBeGreaterThan(20);
      expect(definition.outputSchema).toBeDefined();
    }
    expect(Object.keys(PROMPT_DEFINITIONS)).toHaveLength(PROMPT_IDS.length);
  });

  it("rejects malformed structured outputs for each prompt", () => {
    const cases: ReadonlyArray<{
      readonly schema: { safeParse: (value: unknown) => { success: boolean } };
      readonly valid: unknown;
      readonly invalid: unknown;
    }> = [
      {
        schema: FEAT003_TURN_ANSWER_OUTPUT_SCHEMA,
        valid: { answer: "Answer from supplied context." },
        invalid: { answer: "   " },
      },
      {
        schema: FEAT003_SESSION_SEARCH_OUTPUT_SCHEMA,
        valid: { result: "You said this earlier in this session." },
        invalid: { result: "" },
      },
      {
        schema: FEAT003_MEMORY_PROPOSAL_OUTPUT_SCHEMA,
        valid: { label: "Preferred city", detailText: "Lives in Lisbon." },
        invalid: { label: "Preferred city" },
      },
      {
        schema: FEAT003_FRIEND_THREAD_PROPOSAL_OUTPUT_SCHEMA,
        valid: { participants: ["account-1", "account-2"], purpose: "Plan dinner." },
        invalid: { participants: [], purpose: "Plan dinner." },
      },
      {
        schema: FEAT003_ADD_PARTICIPANT_PROPOSAL_OUTPUT_SCHEMA,
        valid: { friendThreadId: "thread-1", accountId: "account-3" },
        invalid: { accountId: "account-3" },
      },
    ];

    for (const testCase of cases) {
      expect(testCase.schema.safeParse(testCase.valid).success).toBe(true);
      expect(testCase.schema.safeParse(testCase.invalid).success).toBe(false);
      expect(
        testCase.schema.safeParse({ ...(testCase.valid as object), unexpected: "field" }).success,
      ).toBe(false);
    }
  });
});
