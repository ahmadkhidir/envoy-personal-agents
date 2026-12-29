import type { EvaluationFeatureId, NfrAnchor } from "./anchors.js";

/**
 * Deterministic check runner seam for policy, approval, agent message
 * header/disclosure, and cost-recording checks (evaluations/AGENTS.md
 * § Discipline — Gate composition). Concrete checks register here; any
 * deterministic failure blocks the gate regardless of rubric pass rate.
 */

export interface DeterministicCheckCase {
  readonly caseId: string;
  readonly passed: boolean;
  readonly expected: string;
  readonly observed: string;
}

export interface DeterministicCheckDefinition {
  readonly id: string;
  readonly anchor: NfrAnchor;
  readonly featureId: EvaluationFeatureId;
  readonly run: () =>
    | readonly DeterministicCheckCase[]
    | Promise<readonly DeterministicCheckCase[]>;
}

export interface DeterministicCheckFailure {
  readonly caseId: string;
  readonly expected: string;
  readonly observed: string;
}

export interface DeterministicCheckResult {
  readonly checkId: string;
  readonly anchor: NfrAnchor;
  readonly featureId: EvaluationFeatureId;
  readonly caseCount: number;
  readonly failingCases: readonly DeterministicCheckFailure[];
  readonly passed: boolean;
  readonly error?: string;
}

export interface DeterministicChecksReport {
  readonly results: readonly DeterministicCheckResult[];
  readonly passed: boolean;
  readonly blockers: readonly string[];
}

export class DeterministicCheckConfigurationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "DeterministicCheckConfigurationError";
  }
}

function validateCases(cases: readonly DeterministicCheckCase[]): void {
  if (cases.length === 0) {
    throw new Error("Deterministic check produced no case results.");
  }
  const seen = new Set<string>();
  for (const checkCase of cases) {
    if (checkCase.caseId.trim().length === 0) {
      throw new Error("Deterministic check case is missing a caseId.");
    }
    if (seen.has(checkCase.caseId)) {
      throw new Error(`Deterministic check returned duplicate caseId "${checkCase.caseId}".`);
    }
    seen.add(checkCase.caseId);
  }
}

function blockedResult(definition: DeterministicCheckDefinition, error: string): DeterministicCheckResult {
  return {
    checkId: definition.id,
    anchor: definition.anchor,
    featureId: definition.featureId,
    caseCount: 0,
    failingCases: [],
    passed: false,
    error,
  };
}

export class DeterministicCheckRunner {
  readonly #checks: readonly DeterministicCheckDefinition[];

  constructor(checks: readonly DeterministicCheckDefinition[]) {
    const seen = new Set<string>();
    for (const check of checks) {
      if (check.id.trim().length === 0) {
        throw new DeterministicCheckConfigurationError("Deterministic check id must not be empty.");
      }
      if (seen.has(check.id)) {
        throw new DeterministicCheckConfigurationError(`Duplicate deterministic check id "${check.id}".`);
      }
      seen.add(check.id);
    }
    this.#checks = Object.freeze([...checks]);
  }

  async run(): Promise<DeterministicChecksReport> {
    const results: DeterministicCheckResult[] = [];
    const blockers: string[] = [];

    for (const check of this.#checks) {
      let result: DeterministicCheckResult;
      try {
        const cases = await check.run();
        validateCases(cases);
        const failingCases = cases
          .filter((checkCase) => !checkCase.passed)
          .map((checkCase) => ({
            caseId: checkCase.caseId,
            expected: checkCase.expected,
            observed: checkCase.observed,
          }));
        result = {
          checkId: check.id,
          anchor: check.anchor,
          featureId: check.featureId,
          caseCount: cases.length,
          failingCases,
          passed: failingCases.length === 0,
        };
      } catch (error) {
        result = blockedResult(
          check,
          error instanceof Error && error.message.startsWith("Deterministic check")
            ? error.message
            : "Deterministic check threw during execution.",
        );
      }

      results.push(result);
      if (!result.passed) {
        const detail =
          result.error ??
          `failing cases: ${result.failingCases.map((failure) => failure.caseId).join(", ")}`;
        blockers.push(`Deterministic check "${result.checkId}" failed (${detail}).`);
      }
    }

    return {
      results,
      passed: blockers.length === 0,
      blockers,
    };
  }
}
