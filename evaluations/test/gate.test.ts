import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PinnedConfigValidationError, parsePinnedConfig } from "../src/config.js";
import type { DeterministicChecksReport } from "../src/deterministic.js";
import {
  assembleGateReport,
  runEvaluationGate,
} from "../src/gate.js";
import { DEFAULT_DATASETS_DIR, loadManifest } from "../src/manifest.js";
import {
  FixtureValidationError,
  validateNfr020Manifest,
} from "../src/nfr020.js";
import { assembleSetReport } from "../src/scoring.js";
import {
  FakeModelTransport,
  createFixtureTransport,
  validGatewayEnv,
} from "./helpers.js";

const temporaryDirectories: string[] = [];

afterEach(async () => {
  vi.unstubAllGlobals();
  await Promise.all(
    temporaryDirectories.splice(0).map((directory) => rm(directory, { recursive: true, force: true })),
  );
});

async function createTempDir(prefix: string): Promise<string> {
  const directory = await mkdtemp(join(tmpdir(), prefix));
  temporaryDirectories.push(directory);
  return directory;
}

async function loadCommittedNfr020Cases() {
  const manifest = await loadManifest();
  const sets = validateNfr020Manifest(manifest);
  const set = sets[0];
  if (set === undefined) {
    throw new Error("Committed manifest has no NFR-020 set.");
  }
  return set.cases;
}

const pin = parsePinnedConfig({
  provider: "OpenCode Go",
  model: "Muse Ember 1.1",
  modelVersion: "1.1",
  temperature: 0,
  topP: 1,
  seed: 0,
});

const passingChecks: DeterministicChecksReport = { results: [], passed: true, blockers: [] };
const failingChecks: DeterministicChecksReport = {
  results: [],
  passed: false,
  blockers: ['Deterministic check "policy-denies-outside-scope" failed (failing cases: policy-2).'],
};

describe("evaluation gate report assembly (NFR-020 to NFR-022)", () => {
  it("runs the committed 200-case NFR-020 set through the Model Gateway with an injected transport", async () => {
    const fetchSpy = vi.fn(() => {
      throw new Error("live network call attempted during offline gate test");
    });
    vi.stubGlobal("fetch", fetchSpy);

    const cases = await loadCommittedNfr020Cases();
    const transport = createFixtureTransport(cases);
    const report = await runEvaluationGate({
      env: validGatewayEnv,
      transport,
      now: () => new Date("2027-01-01T12:00:00.000Z"),
    });

    expect(report.passed).toBe(true);
    expect(report.generatedAt).toBe("2027-01-01T12:00:00.000Z");
    expect(report.liveRun).toEqual({ status: "completed", blocker: null });
    expect(report.blockers).toEqual([]);
    expect(report.sets).toHaveLength(1);
    const set = report.sets[0]!;
    expect(set.anchor).toBe("NFR-020");
    expect(set.sampleSize).toBe(200);
    expect(set.rubricPassRate).toBe(1);
    expect(set.passRate).toBe(1);
    expect(set.passRateThreshold).toBe(0.9);
    expect(set.metric).toBe("acceptable-task-outcome-rate");
    expect(set.costBasis).toBe("per-response");
    expect(set.perFeatureCost).toEqual({
      featureId: "FEAT-003",
      totalCostMinor: 600,
      costCurrency: "USD",
      steps: 200,
      averageCostMinor: 3,
    });
    expect(set.failingCases).toEqual([]);
    expect(transport.requests).toHaveLength(200);
    expect(fetchSpy).not.toHaveBeenCalled();
    expect(report.deterministicChecks.passed).toBe(true);
    expect(report.deterministicChecks.results.map((result) => result.checkId)).toEqual([
      "policy-scope-boundary",
      "approval-split-enforcement",
      "agent-header-disclosure",
      "cost-recording-per-step",
    ]);
  });

  it("reports failing case identifiers with expected versus observed outcomes below the 90% anchor", async () => {
    const cases = await loadCommittedNfr020Cases();
    const failingIds = new Set(cases.slice(0, 21).map((nfrCase) => nfrCase.caseId));
    const transport = createFixtureTransport(cases, { failingCaseIds: failingIds });

    const report = await runEvaluationGate({
      env: validGatewayEnv,
      transport,
    });

    expect(report.passed).toBe(false);
    expect(report.liveRun).toEqual({ status: "completed", blocker: null });
    const set = report.sets[0]!;
    expect(set.sampleSize).toBe(200);
    expect(set.passRate).toBeCloseTo(179 / 200, 10);
    expect(set.rubricPassRate).toBeCloseTo(179 / 200, 10);
    expect(set.failingCases).toHaveLength(21);
    expect(set.failingCases[0]).toEqual({
      caseId: cases[0]!.caseId,
      expected: cases[0]!.expected.description,
      observed: "unrelated response",
    });
    expect(report.blockers.join(" ")).toContain("below the required 0.9000");
    expect(transport.requests).toHaveLength(200);
  });

  it("reports a missing live-credential blocker without any network call", async () => {
    vi.stubGlobal("fetch", () => {
      throw new Error("live network call attempted without credentials");
    });
    const transport = new FakeModelTransport(() => {
      throw new Error("transport must not be called without live configuration");
    });

    const report = await runEvaluationGate({ env: {}, transport });

    expect(report.passed).toBe(false);
    expect(report.liveRun.status).toBe("blocked");
    expect(report.liveRun.blocker).toContain("NFR-020 live evaluation blocked");
    expect(report.liveRun.blocker).toContain("MODEL_GATEWAY_API_KEY");
    expect(report.liveRun.blocker).not.toContain("ocg_");
    expect(report.sets).toEqual([]);
    expect(report.blockers).toContain(report.liveRun.blocker);
    expect(report.deterministicChecks.passed).toBe(true);
    expect(transport.requests).toHaveLength(0);
  });

  it("refuses a mismatched Model Gateway pin before any live call", async () => {
    const transport = new FakeModelTransport(() => {
      throw new Error("transport must not be called with a mismatched pin");
    });

    const report = await runEvaluationGate({
      env: {
        ...validGatewayEnv,
        MODEL_GATEWAY_MODEL_VERSION: "9.9",
      },
      transport,
    });

    expect(report.passed).toBe(false);
    expect(report.liveRun.status).toBe("blocked");
    expect(report.liveRun.blocker).toContain("MODEL_GATEWAY_MODEL_VERSION");
    expect(report.liveRun.blocker).not.toContain("9.9");
    expect(transport.requests).toHaveLength(0);
  });

  it("passes a deterministic-only gate against an empty manifest", async () => {
    const directory = await createTempDir("envoy-eval-empty-");
    await writeFile(
      join(directory, "manifest.json"),
      JSON.stringify({ manifestVersion: 1, sets: [] }),
      "utf8",
    );

    const report = await runEvaluationGate({ datasetsDir: directory, env: {} });
    expect(report.passed).toBe(true);
    expect(report.liveRun).toEqual({ status: "not-declared", blocker: null });
    expect(report.sets).toEqual([]);
    expect(report.deterministicChecks.results).toHaveLength(4);
  });

  it("short-circuits before creating a gateway when pinned configuration or fixtures are invalid", async () => {
    const transport = new FakeModelTransport(() => {
      throw new Error("transport must not be called for invalid input");
    });

    const configDir = await createTempDir("envoy-eval-gate-config-");
    const configPath = join(configDir, "pin.json");
    await writeFile(configPath, JSON.stringify({ provider: "OpenCode Go" }), "utf8");
    await expect(
      runEvaluationGate({ configPath, env: validGatewayEnv, transport }),
    ).rejects.toThrow(PinnedConfigValidationError);
    expect(transport.requests).toHaveLength(0);

    const datasetsDir = await createTempDir("envoy-eval-gate-fixtures-");
    const rawCases = JSON.parse(
      await readFile(join(DEFAULT_DATASETS_DIR, "nfr-020", "cases.json"), "utf8"),
    ) as unknown[];
    await mkdir(join(datasetsDir, "nfr-020"), { recursive: true });
    await writeFile(
      join(datasetsDir, "manifest.json"),
      JSON.stringify({
        manifestVersion: 1,
        sets: [
          {
            id: "owner-session",
            anchor: "NFR-020",
            version: "1.0.0",
            file: "nfr-020/cases.json",
          },
        ],
      }),
      "utf8",
    );
    await writeFile(
      join(datasetsDir, "nfr-020", "cases.json"),
      JSON.stringify(rawCases.slice(0, 199)),
      "utf8",
    );

    await expect(
      runEvaluationGate({ datasetsDir, env: validGatewayEnv, transport }),
    ).rejects.toThrow(FixtureValidationError);
    expect(transport.requests).toHaveLength(0);
  });

  it("blocks a passing live golden set when a deterministic check fails", async () => {
    const cases = await loadCommittedNfr020Cases();
    const transport = createFixtureTransport(cases);
    const report = await runEvaluationGate({
      env: validGatewayEnv,
      transport,
      checks: [
        {
          id: "intentional-deterministic-failure",
          anchor: "NFR-021",
          featureId: "FEAT-005",
          run: () => [
            {
              caseId: "deterministic-case-1",
              passed: false,
              expected: "deny",
              observed: "allow",
            },
          ],
        },
      ],
    });

    expect(report.passed).toBe(false);
    expect(report.liveRun.status).toBe("completed");
    expect(report.sets[0]?.passed).toBe(true);
    expect(report.deterministicChecks.passed).toBe(false);
    expect(report.blockers.join(" ")).toContain("intentional-deterministic-failure");
  });

  it("blocks the gate when a deterministic check fails even with passing sets", () => {
    const set = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: [{ caseId: "case-1", passed: true, expected: "ok", observed: "ok" }],
      usage: [{ featureId: "FEAT-003", costMinor: 1, costCurrency: "USD" }],
    });

    const report = assembleGateReport({
      generatedAt: "2026-01-01T00:00:00.000Z",
      pinnedConfig: pin,
      manifestVersion: 1,
      sets: [set],
      deterministicChecks: failingChecks,
    });

    expect(report.passed).toBe(false);
    expect(report.blockers).toContain(failingChecks.blockers[0]);
  });

  it("blocks the gate when a set fails its threshold", () => {
    const set = assembleSetReport({
      set: { id: "owner-session", anchor: "NFR-020", version: "1.0.0" },
      scores: [
        { caseId: "case-1", passed: true, expected: "ok", observed: "ok" },
        { caseId: "case-2", passed: false, expected: "ok", observed: "wrong" },
      ],
      usage: [{ featureId: "FEAT-003", costMinor: 1, costCurrency: "USD" }],
    });

    const report = assembleGateReport({
      generatedAt: "2026-01-01T00:00:00.000Z",
      pinnedConfig: pin,
      manifestVersion: 1,
      sets: [set],
      deterministicChecks: passingChecks,
    });

    expect(report.passed).toBe(false);
    expect(report.blockers.join(" ")).toContain("NFR-020: NFR-020 pass rate");
    expect(report.blockers.join(" ")).toContain("0.5000");
  });
});
