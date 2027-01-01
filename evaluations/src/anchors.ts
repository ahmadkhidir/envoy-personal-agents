/**
 * NFR evaluation anchors and their release-gate requirements from
 * docs/Envoy/nfr.md § Model Quality & Cost (NFR-020 to NFR-022) and
 * docs/Envoy/architecture.md § Component: Evaluation Harness.
 *
 * Thresholds and cost ceilings are provisional values copied from the
 * specification. Never tune them to make a run pass (evaluations/AGENTS.md).
 */

export const NFR_ANCHORS = ["NFR-020", "NFR-021", "NFR-022"] as const;

export type NfrAnchor = (typeof NFR_ANCHORS)[number];

/** Feature each NFR anchor evaluates. */
export const ANCHOR_FEATURE = {
  "NFR-020": "FEAT-003",
  "NFR-021": "FEAT-005",
  "NFR-022": "FEAT-008",
} as const satisfies Record<NfrAnchor, string>;

export type EvaluationFeatureId = (typeof ANCHOR_FEATURE)[NfrAnchor];

export const EVALUATION_FEATURE_IDS = Object.values(ANCHOR_FEATURE) as [
  EvaluationFeatureId,
  ...EvaluationFeatureId[],
];

/** Unit the anchor's cost ceiling applies to (docs/Envoy/nfr.md § Model Quality & Cost). */
export type AnchorCostBasis = "per-response" | "per-negotiation-step" | "per-action-step";

export interface AnchorRequirement {
  /** Report metric label for the anchor's primary pass rate. */
  readonly metric: string;
  /** Minimum share of cases/criteria that must pass, between 0 and 1. */
  readonly minPassRate: number;
  /** Cost ceiling per model step, in minor currency units of costCurrency. */
  readonly costCeilingMinor: number;
  readonly costCurrency: "USD";
  /** Unit the ceiling applies to; NFR-020 is per owner-session response. */
  readonly costBasis: AnchorCostBasis;
}

export const ANCHOR_REQUIREMENTS: Readonly<Record<NfrAnchor, AnchorRequirement>> = {
  "NFR-020": {
    metric: "acceptable-task-outcome-rate",
    minPassRate: 0.9,
    costCeilingMinor: 5,
    costCurrency: "USD",
    costBasis: "per-response",
  },
  "NFR-021": {
    metric: "confirmed-or-correctly-escalated-rate",
    minPassRate: 0.8,
    costCeilingMinor: 10,
    costCurrency: "USD",
    costBasis: "per-negotiation-step",
  },
  "NFR-022": {
    metric: "correct-structured-proposal-rate",
    minPassRate: 0.98,
    costCeilingMinor: 5,
    costCurrency: "USD",
    costBasis: "per-action-step",
  },
};
