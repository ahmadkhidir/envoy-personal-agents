import {
  ANCHOR_REQUIREMENTS,
  ANCHOR_FEATURE,
  type AnchorCostBasis,
  type EvaluationFeatureId,
  type NfrAnchor,
} from "./anchors.js";

/**
 * Scoring and per-set report assembly seam for NFR-020, NFR-021, and NFR-022
 * runs (docs/Envoy/nfr.md § Model Quality & Cost and § Measurement & Verification).
 * Kept separate from the runner so it is testable offline with mocked or
 * recorded provider outcomes (evaluations/AGENTS.md § Structure).
 */

export interface CaseScore {
  readonly caseId: string;
  readonly passed: boolean;
  readonly expected: string;
  readonly observed: string;
}

/** Per-step cost input taken from ModelUsageRecord fields (docs/Envoy/schema.md). */
export interface ModelUsageCost {
  readonly featureId: EvaluationFeatureId;
  readonly costMinor: number;
  readonly costCurrency: string;
}

export interface FailingCaseReport {
  readonly caseId: string;
  readonly expected: string;
  readonly observed: string;
}

export interface PerFeatureCost {
  readonly featureId: EvaluationFeatureId;
  readonly totalCostMinor: number;
  readonly costCurrency: string;
  /** Number of Model Gateway model steps (ModelUsageRecord rows) billed to this set. */
  readonly steps: number;
  /** Cost per model step in minor units; NFR-020 is one step per response. */
  readonly averageCostMinor: number;
}

export interface SetReport {
  readonly setId: string;
  readonly anchor: NfrAnchor;
  readonly version: string;
  readonly featureId: EvaluationFeatureId;
  readonly metric: string;
  readonly sampleSize: number;
  /** Rubric pass rate: passed cases divided by sample size (NFR-020 acceptable task outcome). */
  readonly rubricPassRate: number;
  /** Alias kept for existing report consumers; equals rubricPassRate. */
  readonly passRate: number;
  readonly passRateThreshold: number;
  readonly perFeatureCost: PerFeatureCost;
  readonly costCeilingMinor: number;
  readonly costCurrency: string;
  readonly costBasis: AnchorCostBasis;
  readonly failingCases: readonly FailingCaseReport[];
  readonly passed: boolean;
  readonly blockers: readonly string[];
}

export class ScoringError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "ScoringError";
  }
}

export interface SetReportInput {
  readonly set: {
    readonly id: string;
    readonly anchor: NfrAnchor;
    readonly version: string;
  };
  readonly scores: readonly CaseScore[];
  readonly usage: readonly ModelUsageCost[];
}

const CURRENCY_PATTERN = /^[A-Z]{3}$/;

function validateScores(scores: readonly CaseScore[]): void {
  if (scores.length === 0) {
    throw new ScoringError("Cannot score an evaluation set with no case results.");
  }
  const seen = new Set<string>();
  for (const score of scores) {
    if (score.caseId.trim().length === 0) {
      throw new ScoringError("Case score is missing a caseId.");
    }
    if (seen.has(score.caseId)) {
      throw new ScoringError(`Duplicate case result for "${score.caseId}".`);
    }
    seen.add(score.caseId);
  }
}

function summarizeUsage(
  usage: readonly ModelUsageCost[],
  featureId: EvaluationFeatureId,
): PerFeatureCost {
  if (usage.length === 0) {
    throw new ScoringError(`Missing Model Gateway usage records for ${featureId}.`);
  }

  let totalCostMinor = 0;
  let currency: string | undefined;
  for (const record of usage) {
    if (record.featureId !== featureId) {
      throw new ScoringError(
        `Usage record featureId "${record.featureId}" does not match evaluation feature "${featureId}".`,
      );
    }
    if (!Number.isInteger(record.costMinor) || record.costMinor < 0) {
      throw new ScoringError("Usage record costMinor must be a non-negative integer.");
    }
    if (!CURRENCY_PATTERN.test(record.costCurrency)) {
      throw new ScoringError("Usage record costCurrency must be a three-letter ISO currency code.");
    }
    if (currency === undefined) {
      currency = record.costCurrency;
    } else if (currency !== record.costCurrency) {
      throw new ScoringError("Usage records for one evaluation set must share one currency.");
    }
    totalCostMinor += record.costMinor;
  }

  const resolvedCurrency = currency ?? "USD";
  return {
    featureId,
    totalCostMinor,
    costCurrency: resolvedCurrency,
    steps: usage.length,
    averageCostMinor: totalCostMinor / usage.length,
  };
}

/**
 * Aggregate case results and Model Gateway usage into one set report.
 * A set passes only when its rubric pass rate meets the anchor threshold and
 * its average per-step/per-response cost is within the anchor's provisional ceiling.
 */
export function assembleSetReport(input: SetReportInput): SetReport {
  validateScores(input.scores);
  const requirement = ANCHOR_REQUIREMENTS[input.set.anchor];
  const featureId = ANCHOR_FEATURE[input.set.anchor];
  const perFeatureCost = summarizeUsage(input.usage, featureId);

  const sampleSize = input.scores.length;
  const passedCount = input.scores.filter((score) => score.passed).length;
  const passRate = passedCount / sampleSize;
  const failingCases: FailingCaseReport[] = input.scores
    .filter((score) => !score.passed)
    .map((score) => ({
      caseId: score.caseId,
      expected: score.expected,
      observed: score.observed,
    }));

  const blockers: string[] = [];
  if (passRate < requirement.minPassRate) {
    blockers.push(
      `${input.set.anchor} pass rate ${passRate.toFixed(4)} is below the required ${requirement.minPassRate.toFixed(4)}.`,
    );
  }
  if (perFeatureCost.costCurrency !== requirement.costCurrency) {
    blockers.push(
      `${input.set.anchor} cost currency ${perFeatureCost.costCurrency} cannot be compared with the ${requirement.costCurrency} cost ceiling.`,
    );
  } else if (perFeatureCost.totalCostMinor > requirement.costCeilingMinor * perFeatureCost.steps) {
    blockers.push(
      `${input.set.anchor} average ${requirement.costBasis.replace("-", " ")} cost ${perFeatureCost.averageCostMinor.toFixed(4)} ${perFeatureCost.costCurrency} exceeds the ceiling ${requirement.costCeilingMinor} ${requirement.costCurrency} minor units.`,
    );
  }

  return {
    setId: input.set.id,
    anchor: input.set.anchor,
    version: input.set.version,
    featureId,
    metric: requirement.metric,
    sampleSize,
    rubricPassRate: passRate,
    passRate,
    passRateThreshold: requirement.minPassRate,
    perFeatureCost,
    costCeilingMinor: requirement.costCeilingMinor,
    costCurrency: requirement.costCurrency,
    costBasis: requirement.costBasis,
    failingCases,
    passed: blockers.length === 0,
    blockers,
  };
}
