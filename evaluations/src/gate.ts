import { fileURLToPath } from "node:url";
import type { PinnedConfig } from "./config.js";
import { loadPinnedConfig } from "./config.js";
import {
  DeterministicCheckRunner,
  type DeterministicCheckDefinition,
  type DeterministicChecksReport,
} from "./deterministic.js";
import type { LoadedManifest } from "./manifest.js";
import { DEFAULT_DATASETS_DIR, loadManifest } from "./manifest.js";
import type { SetReport } from "./scoring.js";

export const DEFAULT_PINNED_CONFIG_PATH = fileURLToPath(
  new URL("../config/pinned-model.json", import.meta.url),
);

export interface GateReport {
  readonly generatedAt: string;
  readonly pinnedConfig: PinnedConfig;
  readonly manifestVersion: 1;
  readonly sets: readonly SetReport[];
  readonly deterministicChecks: DeterministicChecksReport;
  readonly passed: boolean;
  readonly blockers: readonly string[];
}

export class OfflineGateError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "OfflineGateError";
  }
}

/**
 * Assemble the gate report. The gate passes only when every evaluation set
 * passes and every deterministic check passes; deterministic failures block
 * regardless of rubric pass rate (evaluations/AGENTS.md § Discipline).
 */
export function assembleGateReport(input: {
  readonly generatedAt: string;
  readonly pinnedConfig: PinnedConfig;
  readonly manifestVersion: 1;
  readonly sets: readonly SetReport[];
  readonly deterministicChecks: DeterministicChecksReport;
}): GateReport {
  const blockers: string[] = [];
  for (const set of input.sets) {
    for (const blocker of set.blockers) {
      blockers.push(`${set.anchor}: ${blocker}`);
    }
  }
  blockers.push(...input.deterministicChecks.blockers);

  return {
    generatedAt: input.generatedAt,
    pinnedConfig: input.pinnedConfig,
    manifestVersion: input.manifestVersion,
    sets: input.sets,
    deterministicChecks: input.deterministicChecks,
    passed: blockers.length === 0,
    blockers,
  };
}

export interface OfflineGateOptions {
  readonly datasetsDir?: string;
  readonly configPath?: string;
  readonly checks?: readonly DeterministicCheckDefinition[];
  readonly now?: () => Date;
}

/**
 * Offline gate validation: validates the pinned configuration and manifest
 * before any model call, runs registered deterministic checks, and assembles
 * the gate report. Golden-set execution is refused until a Model Gateway
 * client is wired, so no run can pass silently without evaluating its sets.
 */
export async function runOfflineGate(options: OfflineGateOptions = {}): Promise<GateReport> {
  const pinnedConfig = await loadPinnedConfig(options.configPath ?? DEFAULT_PINNED_CONFIG_PATH);
  const manifest: LoadedManifest = await loadManifest(options.datasetsDir ?? DEFAULT_DATASETS_DIR);

  if (manifest.sets.length > 0) {
    throw new OfflineGateError(
      "Golden evaluation sets are declared, but no Model Gateway client is wired for live runs.",
    );
  }

  const runner = new DeterministicCheckRunner(options.checks ?? []);
  const deterministicChecks = await runner.run();

  return assembleGateReport({
    generatedAt: (options.now ?? (() => new Date()))().toISOString(),
    pinnedConfig,
    manifestVersion: manifest.manifestVersion,
    sets: [],
    deterministicChecks,
  });
}
