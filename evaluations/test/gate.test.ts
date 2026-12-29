import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import type { DeterministicChecksReport } from "../src/deterministic.js";
import { assembleGateReport, OfflineGateError, runOfflineGate } from "../src/gate.js";
import { parsePinnedConfig } from "../src/config.js";
import { assembleSetReport } from "../src/scoring.js";

const temporaryDirectories: string[] = [];

afterEach(async () => {
  await Promise.all(
    temporaryDirectories.splice(0).map((directory) => rm(directory, { recursive: true, force: true })),
  );
});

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
  it("passes the offline gate against the committed empty manifest and pin", async () => {
    const report = await runOfflineGate();
    expect(report.passed).toBe(true);
    expect(report.sets).toEqual([]);
    expect(report.deterministicChecks.results).toEqual([]);
    expect(report.pinnedConfig).toEqual(pin);
    expect(report.blockers).toEqual([]);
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

  it("refuses offline gate execution when golden sets are declared without a wired gateway", async () => {
    const directory = await mkdtemp(join(tmpdir(), "envoy-eval-gate-"));
    temporaryDirectories.push(directory);
    const fullManifest = {
      manifestVersion: 1,
      sets: [
        { id: "a", anchor: "NFR-020", version: "1.0.0", file: "a.json" },
        { id: "b", anchor: "NFR-021", version: "1.0.0", file: "b.json" },
        { id: "c", anchor: "NFR-022", version: "1.0.0", file: "c.json" },
      ],
    };
    await writeFile(join(directory, "manifest.json"), JSON.stringify(fullManifest), "utf8");
    await writeFile(
      join(directory, "a.json"),
      JSON.stringify([{ caseId: "a1", featureId: "FEAT-003" }]),
      "utf8",
    );
    await writeFile(
      join(directory, "b.json"),
      JSON.stringify([{ caseId: "b1", featureId: "FEAT-005" }]),
      "utf8",
    );
    await writeFile(
      join(directory, "c.json"),
      JSON.stringify([{ caseId: "c1", featureId: "FEAT-008" }]),
      "utf8",
    );

    await expect(runOfflineGate({ datasetsDir: directory })).rejects.toThrow(OfflineGateError);
  });

  it("refuses to start when pinned configuration is invalid", async () => {
    const directory = await mkdtemp(join(tmpdir(), "envoy-eval-gate-config-"));
    temporaryDirectories.push(directory);
    const configPath = join(directory, "pin.json");
    await writeFile(configPath, JSON.stringify({ provider: "OpenCode Go" }), "utf8");

    await expect(runOfflineGate({ configPath })).rejects.toThrow(/Invalid pinned evaluation configuration/);
  });
});
