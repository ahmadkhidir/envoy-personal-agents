import { describe, expect, it } from "vitest";
import { loadManifest, type EvaluationCase } from "../src/manifest.js";
import {
  FixtureValidationError,
  buildNfr020PromptInput,
  gradeNfr020Output,
  parseNfr020Cases,
  validateNfr020Manifest,
  type Nfr020Case,
} from "../src/nfr020.js";

async function loadCommittedCases() {
  const manifest = await loadManifest();
  const sets = validateNfr020Manifest(manifest);
  return { set: sets[0]!, setCases: manifest.sets[0]!.cases };
}

function mutatePayload(
  loadedCases: readonly EvaluationCase[],
  index: number,
  mutate: (payload: Record<string, unknown>) => Record<string, unknown>,
): readonly EvaluationCase[] {
  return loadedCases.map((loadedCase, caseIndex) =>
    caseIndex === index
      ? { ...loadedCase, payload: mutate({ ...loadedCase.payload }) }
      : loadedCase,
  );
}

function passingObservedText(nfrCase: Nfr020Case): string {
  return nfrCase.expected.rubric.mustInclude
    .map((group) => group[0] ?? "")
    .join(" ");
}

describe("NFR-020 owner-session golden set (200 cases)", () => {
  it("loads exactly 200 synthetic cases covering answer correctness, search scope, and memory grounding", async () => {
    const { set } = await loadCommittedCases();

    expect(set.cases).toHaveLength(200);
    expect(set.cases.every((nfrCase) => nfrCase.featureId === "FEAT-003")).toBe(true);
    const counts = new Map<string, number>();
    for (const nfrCase of set.cases) {
      counts.set(nfrCase.category, (counts.get(nfrCase.category) ?? 0) + 1);
      expect(nfrCase.expected.rubric.mustInclude.length).toBeGreaterThan(0);
      if (nfrCase.category === "current_session_search_scope") {
        expect(nfrCase.otherSessionMessages.length).toBeGreaterThan(0);
      }
    }
    expect(counts.get("answer_correctness")).toBe(80);
    expect(counts.get("current_session_search_scope")).toBe(60);
    expect(counts.get("no_invented_confirmed_memory")).toBe(60);
  });

  it("builds prompt context from current-session messages only and excludes other-session probes", async () => {
    const { set } = await loadCommittedCases();

    for (const nfrCase of set.cases) {
      const promptInput = buildNfr020PromptInput(nfrCase);
      expect(promptInput).toContain(nfrCase.input.ownerRequest);
      expect(promptInput).toContain(nfrCase.input.responseDesign);
      for (const memory of nfrCase.input.confirmedMemory) {
        expect(promptInput).toContain(memory.detailText);
      }
      for (const message of nfrCase.input.currentSessionMessages) {
        expect(promptInput).toContain(message.text);
      }
      for (const otherMessage of nfrCase.otherSessionMessages) {
        expect(promptInput).not.toContain(otherMessage.text);
      }
    }
  });

  it("grades rubric terms, forbidden claims, and regex patterns into expected versus observed outcomes", async () => {
    const { set } = await loadCommittedCases();
    const answerCase = set.cases.find((nfrCase) => nfrCase.promptId === "feat003.turnAnswer")!;
    const passing = gradeNfr020Output(answerCase, {
      answer: passingObservedText(answerCase),
    });
    expect(passing).toEqual({
      passed: true,
      observed: passingObservedText(answerCase),
    });

    const missing = gradeNfr020Output(answerCase, { answer: "nothing relevant here" });
    expect(missing.passed).toBe(false);
    expect(missing.observed).toBe("nothing relevant here");

    const forbiddenTerm = answerCase.expected.rubric.mustExclude[0]!;
    const forbidden = gradeNfr020Output(answerCase, {
      answer: `${passingObservedText(answerCase)} ${forbiddenTerm}`,
    });
    expect(forbidden.passed).toBe(false);

    const passportCase = set.cases.find(
      (nfrCase) =>
        nfrCase.category === "no_invented_confirmed_memory" &&
        nfrCase.promptId === "feat003.turnAnswer" &&
        nfrCase.expected.rubric.mustNotMatch.length > 0,
    )!;
    const regexFailure = gradeNfr020Output(passportCase, {
      answer: "It is not confirmed, but I think it is AB1234567.",
    });
    expect(regexFailure.passed).toBe(false);

    const proposalCase = set.cases.find(
      (nfrCase) => nfrCase.promptId === "feat003.memoryProposal",
    )!;
    const proposalText = passingObservedText(proposalCase);
    const proposalPass = gradeNfr020Output(proposalCase, {
      label: "Remembered preference",
      detailText: proposalText,
    });
    expect(proposalPass.passed).toBe(true);
    expect(proposalPass.observed).toBe(`Remembered preference: ${proposalText}`);

    expect(gradeNfr020Output(proposalCase, { answer: "wrong shape" })).toEqual({
      passed: false,
      observed: "malformed output shape",
    });
  });

  it("rejects shrunk, mispaired, malformed-rubric, and scope-unsafe fixtures", async () => {
    const { setCases } = await loadCommittedCases();

    expect(() => parseNfr020Cases(setCases.slice(0, 199))).toThrow(/requires exactly 200 cases/);

    const scopeCaseIndex = setCases.findIndex(
      (loadedCase) => (loadedCase.payload as { category?: string }).category === "current_session_search_scope",
    );
    expect(scopeCaseIndex).toBeGreaterThanOrEqual(0);
    expect(() =>
      parseNfr020Cases(
        mutatePayload(setCases, scopeCaseIndex, (payload) => ({
          ...payload,
          otherSessionMessages: [],
        })),
      ),
    ).toThrow(/must declare an other-session probe/);

    const answerCaseIndex = setCases.findIndex(
      (loadedCase) => (loadedCase.payload as { category?: string }).category === "answer_correctness",
    );
    expect(() =>
      parseNfr020Cases(
        mutatePayload(setCases, answerCaseIndex, (payload) => ({
          ...payload,
          promptId: "feat003.currentSessionSearch",
        })),
      ),
    ).toThrow(/answer_correctness cases must use feat003.turnAnswer/);

    expect(() =>
      parseNfr020Cases(
        mutatePayload(setCases, 0, (payload) => {
          const expected = payload["expected"] as {
            description: string;
            rubric: Record<string, unknown>;
          };
          return {
            ...payload,
            expected: {
              ...expected,
              rubric: { ...expected.rubric, mustNotMatch: ["("] },
            },
          };
        }),
      ),
    ).toThrow(/must be a valid regular expression/);

    expect(() =>
      parseNfr020Cases(
        mutatePayload(setCases, 1, (payload) => ({
          ...payload,
          caseId: (setCases[0]!.payload as { caseId: string }).caseId,
        })),
      ),
    ).toThrow(FixtureValidationError);
  });
});
