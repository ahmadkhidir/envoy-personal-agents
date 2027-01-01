import type { ModelGatewayConfig, ModelTransport } from "@envoy/core/model-gateway";
import type { PinnedConfig } from "./config.js";
import { DEFAULT_PINNED_CONFIG_PATH, loadPinnedConfig } from "./config.js";
import {
  DeterministicCheckRunner,
  createDefaultDeterministicChecks,
  type DeterministicCheckDefinition,
  type DeterministicChecksReport,
} from "./deterministic.js";
import type { LoadedManifest } from "./manifest.js";
import { DEFAULT_DATASETS_DIR, loadManifest } from "./manifest.js";
import {
  LiveGatewayConfigurationError,
  createEvaluationGateway,
  resolveModelGatewayConfig,
} from "./model-gateway.js";
import {
  validateNfr020Manifest,
  type ValidatedNfr020Set,
} from "./nfr020.js";
import { runNfr020Set } from "./runner.js";
import type { SetReport } from "./scoring.js";

export interface LiveRunReport {
  readonly status: "not-declared" | "completed" | "blocked";
  readonly blocker: string | null;
}

export interface GateReport {
  readonly generatedAt: string;
  readonly pinnedConfig: PinnedConfig;
  readonly manifestVersion: 1;
  readonly sets: readonly SetReport[];
  readonly deterministicChecks: DeterministicChecksReport;
  readonly liveRun: LiveRunReport;
  readonly passed: boolean;
  readonly blockers: readonly string[];
}

/**
 * Assemble the gate report. The gate passes only when every evaluation set
 * passes, every deterministic check passes, and any declared live golden set
 * actually executed; deterministic failures block regardless of rubric pass
 * rate (evaluations/AGENTS.md § Discipline).
 */
export function assembleGateReport(input: {
  readonly generatedAt: string;
  readonly pinnedConfig: PinnedConfig;
  readonly manifestVersion: 1;
  readonly sets: readonly SetReport[];
  readonly deterministicChecks: DeterministicChecksReport;
  readonly liveRun?: LiveRunReport;
  readonly additionalBlockers?: readonly string[];
}): GateReport {
  const liveRun = input.liveRun ?? { status: "not-declared", blocker: null };
  const blockers: string[] = [...(input.additionalBlockers ?? [])];
  for (const set of input.sets) {
    for (const blocker of set.blockers) {
      blockers.push(`${set.anchor}: ${blocker}`);
    }
  }
  blockers.push(...input.deterministicChecks.blockers);
  if (liveRun.status === "blocked" && liveRun.blocker !== null) {
    blockers.push(liveRun.blocker);
  }

  return {
    generatedAt: input.generatedAt,
    pinnedConfig: input.pinnedConfig,
    manifestVersion: input.manifestVersion,
    sets: input.sets,
    deterministicChecks: input.deterministicChecks,
    liveRun,
    passed: blockers.length === 0,
    blockers,
  };
}

export interface EvaluationGateOptions {
  readonly datasetsDir?: string;
  readonly configPath?: string;
  readonly checks?: readonly DeterministicCheckDefinition[];
  readonly now?: () => Date;
  readonly env?: NodeJS.ProcessEnv;
  /** Test-only transport injection; live runs omit it and use the pinned provider. */
  readonly transport?: ModelTransport;
}

/**
 * Evaluation gate: validates pinned configuration, manifest, and fixtures
 * before any model call, runs the registered deterministic checks, then runs
 * declared NFR-020 golden sets through the live Model Gateway client.
 *
 * Missing live Gateway credentials become a gate blocker with variable names
 * only instead of throwing, so the CLI can still write the report with its
 * deterministic-check results. Validation failures short-circuit before any
 * gateway client exists.
 */
export async function runEvaluationGate(
  options: EvaluationGateOptions = {},
): Promise<GateReport> {
  const pinnedConfig = await loadPinnedConfig(options.configPath ?? DEFAULT_PINNED_CONFIG_PATH);
  const manifest: LoadedManifest = await loadManifest(options.datasetsDir ?? DEFAULT_DATASETS_DIR);
  const nfr020Sets: readonly ValidatedNfr020Set[] = validateNfr020Manifest(manifest);

  const additionalBlockers: string[] = [];
  for (const set of manifest.sets) {
    if (set.anchor !== "NFR-020") {
      additionalBlockers.push(
        `No golden-set runner is implemented for ${set.anchor} set "${set.id}" yet.`,
      );
    }
  }

  const runner = new DeterministicCheckRunner(
    options.checks ?? createDefaultDeterministicChecks(),
  );
  const deterministicChecks = await runner.run();

  const sets: SetReport[] = [];
  let liveRun: LiveRunReport = { status: "not-declared", blocker: null };

  if (nfr020Sets.length > 0) {
    let gatewayConfig: ModelGatewayConfig | undefined;
    try {
      gatewayConfig = resolveModelGatewayConfig(options.env ?? process.env, pinnedConfig);
    } catch (error) {
      if (!(error instanceof LiveGatewayConfigurationError)) {
        throw error;
      }
      liveRun = {
        status: "blocked",
        blocker: `NFR-020 live evaluation blocked: ${error.message}`,
      };
    }

    if (gatewayConfig !== undefined) {
      const stack = createEvaluationGateway({
        config: gatewayConfig,
        ...(options.transport === undefined ? {} : { transport: options.transport }),
      });
      for (const set of nfr020Sets) {
        const report = await runNfr020Set({
          set: { id: set.setId, version: set.version },
          cases: set.cases,
          gateway: stack.gateway,
          usageRecords: stack.usageStore.records,
        });
        sets.push(report);
      }
      liveRun = { status: "completed", blocker: null };
    }
  }

  return assembleGateReport({
    generatedAt: (options.now ?? (() => new Date()))().toISOString(),
    pinnedConfig,
    manifestVersion: manifest.manifestVersion,
    sets,
    deterministicChecks,
    liveRun,
    additionalBlockers,
  });
}
