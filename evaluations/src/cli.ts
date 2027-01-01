import { mkdir, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { runEvaluationGate } from "./gate.js";

const resultsDir = fileURLToPath(new URL("../results", import.meta.url));

async function main(): Promise<void> {
  const report = await runEvaluationGate();
  await mkdir(resultsDir, { recursive: true });
  const reportPath = join(resultsDir, "gate-report.json");
  await writeFile(reportPath, `${JSON.stringify(report, null, 2)}\n`, "utf8");

  const summary = report.passed ? "PASS" : "FAIL";
  console.log(
    `Evaluation gate ${summary}: ${report.sets.length} golden set(s), ${report.deterministicChecks.results.length} deterministic check(s), ${report.blockers.length} blocker(s).`,
  );
  console.log(`Live run: ${report.liveRun.status}`);
  for (const set of report.sets) {
    console.log(
      `${set.anchor} ${set.setId} ${set.version}: metric=${set.metric} sampleSize=${set.sampleSize} passRate=${set.passRate.toFixed(4)} threshold=${set.passRateThreshold.toFixed(4)} rubricPassRate=${set.rubricPassRate.toFixed(4)} perFeatureCost=${set.perFeatureCost.averageCostMinor.toFixed(4)} ${set.perFeatureCost.costCurrency} (${set.costBasis}, ceiling ${set.costCeilingMinor} ${set.costCurrency} minor units) failingCases=${set.failingCases.length}`,
    );
    for (const failing of set.failingCases) {
      console.log(
        `  FAIL ${failing.caseId}: expected "${failing.expected}" observed "${failing.observed}"`,
      );
    }
  }
  for (const check of report.deterministicChecks.results) {
    console.log(
      `  deterministic ${check.checkId} (${check.anchor}): ${check.passed ? "PASS" : "FAIL"} ${check.caseCount} case(s)`,
    );
  }
  if (report.liveRun.status === "blocked" && report.liveRun.blocker !== null) {
    console.error(report.liveRun.blocker);
  }
  console.log(`Report written to ${reportPath}`);

  if (!report.passed) {
    for (const blocker of report.blockers) {
      if (blocker !== report.liveRun.blocker) {
        console.error(`- ${blocker}`);
      }
    }
    process.exitCode = 1;
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : "Evaluation gate failed to start.");
  process.exitCode = 1;
});
