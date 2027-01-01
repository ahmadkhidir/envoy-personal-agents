import { spawnSync } from "node:child_process";
import { readFile, readdir, stat } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { describe, expect, it } from "vitest";

const EVALUATIONS_ROOT = fileURLToPath(new URL("../../", import.meta.url));
const REPO_ROOT = fileURLToPath(new URL("../../../", import.meta.url));

async function collectFiles(
  directory: string,
  extensions: readonly string[],
): Promise<string[]> {
  const results: string[] = [];
  for (const entry of await readdir(directory)) {
    const path = join(directory, entry);
    const info = await stat(path);
    if (info.isDirectory()) {
      results.push(...(await collectFiles(path, extensions)));
    } else if (extensions.some((extension) => path.endsWith(extension))) {
      results.push(path);
    }
  }
  return results;
}

describe("Phase 2 gate: evaluation CLI reporting, pinned-model honesty, and harness separation (NFR-020–NFR-022)", () => {
  it(
    "writes the gate report with all deterministic checks passing and names the missing live-credential variables as the NFR-020 blocker without any live call",
    async () => {
      const environment: NodeJS.ProcessEnv = { ...process.env };
      for (const key of Object.keys(environment)) {
        if (key.startsWith("MODEL_GATEWAY_")) {
          delete environment[key];
        }
      }

      const result = spawnSync(
        process.execPath,
        ["--import", "tsx", "src/cli.ts"],
        {
          cwd: EVALUATIONS_ROOT,
          env: environment,
          encoding: "utf8",
          timeout: 30_000,
        },
      );

      expect(result.status, result.stderr).toBe(1);
      expect(result.stdout).toContain("Evaluation gate FAIL");
      expect(result.stdout).toContain("Live run: blocked");
      expect(result.stderr).toContain("NFR-020 live evaluation blocked");
      expect(result.stderr).toContain("MODEL_GATEWAY_API_KEY");

      const reportPath = join(EVALUATIONS_ROOT, "results", "gate-report.json");
      const report = JSON.parse(await readFile(reportPath, "utf8")) as {
        pinnedConfig: Record<string, unknown>;
        manifestVersion: number;
        sets: unknown[];
        deterministicChecks: {
          results: Array<{
            checkId: string;
            anchor: string;
            passed: boolean;
            failingCases: unknown[];
          }>;
          passed: boolean;
          blockers: string[];
        };
        liveRun: { status: string; blocker: string | null };
        passed: boolean;
        blockers: string[];
      };
      const pinned = JSON.parse(
        await readFile(join(EVALUATIONS_ROOT, "config", "pinned-model.json"), "utf8"),
      ) as Record<string, unknown>;

      expect(report.pinnedConfig).toEqual(pinned);
      expect(report.manifestVersion).toBe(1);
      expect(report.sets).toEqual([]);
      expect(report.deterministicChecks.passed).toBe(true);
      expect(
        report.deterministicChecks.results.map((check) => check.checkId),
      ).toEqual([
        "policy-scope-boundary",
        "approval-split-enforcement",
        "agent-header-disclosure",
        "cost-recording-per-step",
      ]);
      for (const check of report.deterministicChecks.results) {
        expect(check.passed, check.checkId).toBe(true);
        expect(check.failingCases).toEqual([]);
      }
      expect(report.liveRun.status).toBe("blocked");
      expect(report.liveRun.blocker).toContain("NFR-020 live evaluation blocked");
      for (const variable of [
        "MODEL_GATEWAY_PROVIDER",
        "MODEL_GATEWAY_MODEL",
        "MODEL_GATEWAY_MODEL_VERSION",
        "MODEL_GATEWAY_TEMPERATURE",
        "MODEL_GATEWAY_TOP_P",
        "MODEL_GATEWAY_SEED",
        "MODEL_GATEWAY_API_ENDPOINT",
        "MODEL_GATEWAY_API_KEY",
      ]) {
        expect(report.liveRun.blocker).toContain(variable);
      }
      expect(report.passed).toBe(false);
      expect(report.blockers).toContain(report.liveRun.blocker);
      expect(JSON.stringify(report)).not.toContain("ocg_");
      expect(JSON.stringify(report)).not.toContain("gate-synthetic");
    },
    60_000,
  );

  it("keeps Evaluation Harness code and golden fixtures out of product source and dependencies", async () => {
    const productFiles: string[] = [];
    for (const root of [
      join(REPO_ROOT, "services", "core", "src"),
      join(REPO_ROOT, "apps", "mobile", "lib"),
    ]) {
      productFiles.push(
        ...(await collectFiles(root, [".ts", ".mts", ".dart"])),
      );
    }
    const violations: string[] = [];
    for (const file of productFiles) {
      const source = await readFile(file, "utf8");
      const lines = source.split("\n");
      lines.forEach((line, index) => {
        if (
          /^\s*(?:import|export)\b/.test(line) &&
          (line.includes("@envoy/evaluations") ||
            /from\s+["'][^"']*evaluations[./]/.test(line))
        ) {
          violations.push(`${file}:${index + 1}: ${line.trim()}`);
        }
      });
    }
    expect(violations).toEqual([]);

    const coreManifest = JSON.parse(
      await readFile(join(REPO_ROOT, "services", "core", "package.json"), "utf8"),
    ) as { dependencies?: Record<string, string>; devDependencies?: Record<string, string> };
    expect(coreManifest.dependencies ?? {}).not.toHaveProperty("@envoy/evaluations");
    expect(coreManifest.devDependencies ?? {}).not.toHaveProperty(
      "@envoy/evaluations",
    );
    const mobilePubspec = await readFile(
      join(REPO_ROOT, "apps", "mobile", "pubspec.yaml"),
      "utf8",
    );
    expect(mobilePubspec).not.toContain("evaluations");
  });
});
