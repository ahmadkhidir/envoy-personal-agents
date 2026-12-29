import { fileURLToPath } from "node:url";

import { defineConfig } from "vitest/config";

// Colocated analytics tests live under `src/analytics/` (owned path) rather
// than `test/`; keep the existing suite in the same run.
export default defineConfig({
  root: fileURLToPath(new URL("../..", import.meta.url)),
  test: {
    environment: "node",
    include: ["test/**/*.test.ts", "src/analytics/**/*.test.mts"],
  },
});
