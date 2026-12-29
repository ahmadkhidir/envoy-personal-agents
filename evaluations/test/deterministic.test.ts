import { describe, expect, it } from "vitest";
import {
  DeterministicCheckConfigurationError,
  DeterministicCheckRunner,
  type DeterministicCheckDefinition,
} from "../src/deterministic.js";

describe("deterministic check runner seam (evaluations/AGENTS.md § Discipline)", () => {
  it("runs registered checks in order and reports failing case identifiers", async () => {
    const policyCheck: DeterministicCheckDefinition = {
      id: "policy-denies-outside-scope",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: () => [
        { caseId: "policy-1", passed: true, expected: "deny", observed: "deny" },
        { caseId: "policy-2", passed: false, expected: "deny", observed: "allow" },
      ],
    };
    const costCheck: DeterministicCheckDefinition = {
      id: "cost-recording-minor-units",
      anchor: "NFR-022",
      featureId: "FEAT-008",
      run: async () => [{ caseId: "cost-1", passed: true, expected: "5 USD", observed: "5 USD" }],
    };

    const report = await new DeterministicCheckRunner([policyCheck, costCheck]).run();

    expect(report.passed).toBe(false);
    expect(report.results.map((result) => result.checkId)).toEqual([
      "policy-denies-outside-scope",
      "cost-recording-minor-units",
    ]);
    expect(report.results[0]).toMatchObject({
      passed: false,
      caseCount: 2,
      failingCases: [{ caseId: "policy-2", expected: "deny", observed: "allow" }],
    });
    expect(report.blockers).toEqual([
      'Deterministic check "policy-denies-outside-scope" failed (failing cases: policy-2).',
    ]);
  });

  it("blocks the gate when any deterministic check fails even if other checks pass", async () => {
    const passing: DeterministicCheckDefinition = {
      id: "header-names-agent",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: () => [{ caseId: "header-1", passed: true, expected: "agent name", observed: "agent name" }],
    };
    const failing: DeterministicCheckDefinition = {
      id: "approval-required-not-executed",
      anchor: "NFR-022",
      featureId: "FEAT-008",
      run: () => [{ caseId: "approval-1", passed: false, expected: "not executed", observed: "executed" }],
    };

    const report = await new DeterministicCheckRunner([passing, failing]).run();
    expect(report.passed).toBe(false);
    expect(report.blockers).toHaveLength(1);
  });

  it("passes when every registered check passes", async () => {
    const check: DeterministicCheckDefinition = {
      id: "disclosure-present",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: () => [{ caseId: "disclosure-1", passed: true, expected: "present", observed: "present" }],
    };

    const report = await new DeterministicCheckRunner([check]).run();
    expect(report.passed).toBe(true);
    expect(report.blockers).toEqual([]);
    expect(report.results[0]?.passed).toBe(true);
  });

  it("turns a thrown check into a failed result instead of aborting the suite", async () => {
    const throwing: DeterministicCheckDefinition = {
      id: "approval-check",
      anchor: "NFR-022",
      featureId: "FEAT-008",
      run: () => {
        throw new Error("case payload leaked here");
      },
    };
    const after: DeterministicCheckDefinition = {
      id: "header-check",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: () => [{ caseId: "header-1", passed: true, expected: "present", observed: "present" }],
    };

    const report = await new DeterministicCheckRunner([throwing, after]).run();

    expect(report.passed).toBe(false);
    expect(report.results).toHaveLength(2);
    expect(report.results[0]).toMatchObject({
      checkId: "approval-check",
      passed: false,
      error: "Deterministic check threw during execution.",
    });
    expect(report.results[1]?.passed).toBe(true);
    expect(report.blockers[0]).not.toContain("case payload leaked here");
  });

  it("treats a check with no case results as failed", async () => {
    const empty: DeterministicCheckDefinition = {
      id: "empty-check",
      anchor: "NFR-020",
      featureId: "FEAT-003",
      run: () => [],
    };

    const report = await new DeterministicCheckRunner([empty]).run();
    expect(report.passed).toBe(false);
    expect(report.results[0]).toMatchObject({
      passed: false,
      error: "Deterministic check produced no case results.",
    });
  });

  it("rejects duplicate or empty check identifiers", () => {
    const check: DeterministicCheckDefinition = {
      id: "duplicate",
      anchor: "NFR-021",
      featureId: "FEAT-005",
      run: () => [],
    };
    expect(() => new DeterministicCheckRunner([check, check])).toThrow(
      DeterministicCheckConfigurationError,
    );
    expect(() => new DeterministicCheckRunner([{ ...check, id: "  " }])).toThrow(
      DeterministicCheckConfigurationError,
    );
  });
});
