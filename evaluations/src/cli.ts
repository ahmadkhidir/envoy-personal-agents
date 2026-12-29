import { mkdir, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { runOfflineGate } from "./gate.js";

const resultsDir = fileURLToPath(new URL("../results", import.meta.url));

async function main(): Promise<void> {
  const report = await runOfflineGate();
  await mkdir(resultsDir, { recursive: true });
  const reportPath = join(resultsDir, "gate-report.json");
  await writeFile(reportPath, `${JSON.stringify(report, null, 2)}\n`, "utf8");

  const summary = report.passed ? "PASS" : "FAIL";
  console.log(
    `Evaluation gate ${summary}: ${report.sets.length} golden set(s), ${report.deterministicChecks.results.length} deterministic check(s), ${report.blockers.length} blocker(s).`,
  );
  console.log(`Report written to ${reportPath}`);

  if (!report.passed) {
    for (const blocker of report.blockers) {
      console.error(`- ${blocker}`);
    }
    process.exitCode = 1;
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : "Evaluation gate failed to start.");
  process.exitCode = 1;
});
