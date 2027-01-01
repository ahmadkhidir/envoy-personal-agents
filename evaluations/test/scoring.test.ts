import { describe, expect, it } from "vitest";
import { ScoringError, assembleSetReport, type CaseScore, type ModelUsageCost } from "../src/scoring.js";

function scores(passedCount: number, total: number): CaseScore[] {
  return Array.from({ length: total }, (_, index) => ({
    caseId: `case-${index + 1}`,
    passed: index < passedCount,
    expected: "accepted",
    observed: index < passedCount ? "accepted" : "rejected",
  }));
}

const usage = (costMinor: number, featureId: "FEAT-003" | "FEAT-005" | "FEAT-008" = "FEAT-003"): ModelUsageCost[] => [
  { featureId, costMinor, costCurrency: "USD" },
];

describe("evaluation scoring and report assembly (NFR-020 to NFR-022)", () => {
  it("passes NFR-020 at the 90% boundary and reports failing cases", () => {
    const report = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: scores(9, 10),
      usage: usage(5),
    });

    expect(report.passed).toBe(true);
    expect(report.sampleSize).toBe(10);
    expect(report.passRate).toBe(0.9);
    expect(report.rubricPassRate).toBe(0.9);
    expect(report.passRateThreshold).toBe(0.9);
    expect(report.metric).toBe("acceptable-task-outcome-rate");
    expect(report.costBasis).toBe("per-response");
    expect(report.costCurrency).toBe("USD");
    expect(report.perFeatureCost).toEqual({
      featureId: "FEAT-003",
      totalCostMinor: 5,
      costCurrency: "USD",
      steps: 1,
      averageCostMinor: 5,
    });
    expect(report.failingCases).toHaveLength(1);
    expect(report.failingCases[0]?.caseId).toBe("case-10");
    expect(report.failingCases[0]?.expected).toBe("accepted");
    expect(report.failingCases[0]?.observed).toBe("rejected");
  });

  it("fails below the anchor threshold and names the blocker", () => {
    const report = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: scores(8, 10),
      usage: usage(1),
    });

    expect(report.passed).toBe(false);
    expect(report.blockers.join(" ")).toContain("below the required 0.9000");
  });

  it("uses the NFR-021 and NFR-022 thresholds and cost ceilings", () => {
    const negotiation = assembleSetReport({
      set: { id: "negotiation", anchor: "NFR-021", version: "1.0.0" },
      scores: scores(8, 10),
      usage: usage(10, "FEAT-005"),
    });
    expect(negotiation.passed).toBe(true);
    expect(negotiation.costBasis).toBe("per-negotiation-step");

    const connectedAction = assembleSetReport({
      set: { id: "connected-action", anchor: "NFR-022", version: "1.0.0" },
      scores: scores(98, 100),
      usage: usage(5, "FEAT-008"),
    });
    expect(connectedAction.passed).toBe(true);
    expect(connectedAction.costBasis).toBe("per-action-step");

    const belowThreshold = assembleSetReport({
      set: { id: "connected-action", anchor: "NFR-022", version: "1.0.0" },
      scores: scores(97, 100),
      usage: usage(1, "FEAT-008"),
    });
    expect(belowThreshold.passed).toBe(false);
  });

  it("fails when average per-step cost exceeds the ceiling", () => {
    const report = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: scores(10, 10),
      usage: [
        { featureId: "FEAT-003", costMinor: 6, costCurrency: "USD" },
        { featureId: "FEAT-003", costMinor: 5, costCurrency: "USD" },
      ],
    });

    expect(report.passed).toBe(false);
    expect(report.perFeatureCost.averageCostMinor).toBe(5.5);
    expect(report.perFeatureCost.steps).toBe(2);
    expect(report.blockers.join(" ")).toContain("exceeds the ceiling 5 USD minor units");
  });

  it("fails when usage uses a currency that cannot be compared with the USD ceiling", () => {
    const report = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: scores(10, 10),
      usage: [{ featureId: "FEAT-003", costMinor: 1, costCurrency: "EUR" }],
    });

    expect(report.passed).toBe(false);
    expect(report.blockers.join(" ")).toContain("cannot be compared");
  });

  it("rejects missing usage records, mismatched features, duplicate cases, and empty score lists", () => {
    const baseSet = { id: "owner-session", anchor: "NFR-020", version: "1.0.0" } as const;

    expect(() => assembleSetReport({ set: baseSet, scores: scores(1, 1), usage: [] })).toThrow(
      ScoringError,
    );
    expect(() =>
      assembleSetReport({
        set: baseSet,
        scores: scores(1, 1),
        usage: usage(1, "FEAT-005"),
      }),
    ).toThrow(/does not match evaluation feature/);
    expect(() =>
      assembleSetReport({
        set: baseSet,
        scores: [scores(1, 1)[0]!, scores(1, 1)[0]!],
        usage: usage(1),
      }),
    ).toThrow(/Duplicate case result/);
    expect(() => assembleSetReport({ set: baseSet, scores: [], usage: usage(1) })).toThrow(
      /no case results/,
    );
  });

  it("rejects malformed usage costs and mixed currencies", () => {
    const baseSet = { id: "owner-session", anchor: "NFR-020", version: "1.0.0" } as const;

    expect(() =>
      assembleSetReport({
        set: baseSet,
        scores: scores(1, 1),
        usage: [{ featureId: "FEAT-003", costMinor: -1, costCurrency: "USD" }],
      }),
    ).toThrow(/non-negative integer/);
    expect(() =>
      assembleSetReport({
        set: baseSet,
        scores: scores(1, 1),
        usage: [{ featureId: "FEAT-003", costMinor: 1, costCurrency: "usd" }],
      }),
    ).toThrow(/three-letter ISO currency/);
    expect(() =>
      assembleSetReport({
        set: baseSet,
        scores: scores(1, 1),
        usage: [
          { featureId: "FEAT-003", costMinor: 1, costCurrency: "USD" },
          { featureId: "FEAT-003", costMinor: 1, costCurrency: "EUR" },
        ],
      }),
    ).toThrow(/share one currency/);
  });
});
