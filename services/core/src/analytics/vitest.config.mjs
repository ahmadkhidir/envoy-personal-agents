import { fileURLToPath } from "node:url";

import { defineConfig } from "vitest/config";

// Colocated analytics tests live under `src/analytics/` (owned path) rather
// than `test/`; keep the existing suite in the same run.
export default defineConfig({
  root: fileURLToPath(new URL("../..", import.meta.url)),
  test: {
    environment: "node",
    // Migration tests create and drop isolated PostgreSQL databases; allow hooks
    // to finish dropping under a loaded local disk before failing the run.
    hookTimeout: 60_000,
    include: ["test/**/*.test.ts", "src/analytics/**/*.test.mts"],
  },
});
