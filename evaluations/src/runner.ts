import { randomUUID } from "node:crypto";
import type {
  ModelGateway,
  ModelUsageRecordInput,
  PromptId,
} from "@envoy/core/model-gateway";
import type { EvaluationFeatureId } from "./anchors.js";
import {
  buildNfr020PromptInput,
  gradeNfr020Output,
  type Nfr020Case,
} from "./nfr020.js";
import {
  ScoringError,
  assembleSetReport,
  type CaseScore,
  type ModelUsageCost,
  type SetReport,
} from "./scoring.js";

export interface RunNfr020SetInput {
  readonly set: {
    readonly id: string;
    readonly version: string;
  };
  readonly cases: readonly Nfr020Case[];
  readonly gateway: ModelGateway;
  /** ModelUsageRecord rows persisted by the Model Gateway during this set run. */
  readonly usageRecords: readonly ModelUsageRecordInput[];
}

/**
 * Run one NFR-020 owner-session golden set through the pinned Model Gateway
 * and score its rubric outcomes against the per-feature ModelUsageRecord cost.
 */
export async function runNfr020Set(input: RunNfr020SetInput): Promise<SetReport> {
  if (input.cases.length === 0) {
    throw new ScoringError("Cannot run an empty NFR-020 evaluation set.");
  }

  const scores: CaseScore[] = [];
  const usageRecordIds = new Set<string>();

  for (const nfrCase of input.cases) {
    const promptId: PromptId = nfrCase.promptId;
    const result = await input.gateway.complete({
      promptId,
      input: buildNfr020PromptInput(nfrCase),
      context: { correlationId: randomUUID() },
    });
    usageRecordIds.add(result.metadata.modelUsageRecordId);

    if (result.status === "completed") {
      const grade = gradeNfr020Output(nfrCase, result.output);
      scores.push({
        caseId: nfrCase.caseId,
        passed: grade.passed,
        expected: nfrCase.expected.description,
        observed: grade.observed,
      });
    } else {
      scores.push({
        caseId: nfrCase.caseId,
        passed: false,
        expected: nfrCase.expected.description,
        observed: `fallback:${result.reason}`,
      });
    }
  }

  const usage = input.usageRecords
    .filter((record) => usageRecordIds.has(record.id))
    .map(
      (record): ModelUsageCost => ({
        featureId: record.featureId as EvaluationFeatureId,
        costMinor: record.costMinor,
        costCurrency: record.costCurrency,
      }),
    );
  if (usage.length !== input.cases.length) {
    throw new ScoringError(
      `Model Gateway did not persist one ModelUsageRecord per NFR-020 case (${usage.length} records for ${input.cases.length} cases).`,
    );
  }

  return assembleSetReport({
    set: { id: input.set.id, anchor: "NFR-020", version: input.set.version },
    scores,
    usage,
  });
}
