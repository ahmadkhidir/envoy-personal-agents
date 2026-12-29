import { defineConfig } from "drizzle-kit";

import { loadConfig } from "./src/config/index.ts";

export default defineConfig({
  schema: "./src/db/schema.ts",
  out: "./drizzle",
  dialect: "postgresql",
  dbCredentials: {
    url: loadConfig().databaseUrl,
  },
  strict: true,
});
