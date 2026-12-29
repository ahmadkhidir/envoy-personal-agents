import { ConfigError, loadConfig } from "../config/index.js";
import { createLogger } from "../http/logger.js";
import { databaseErrorCode } from "./client.js";
import { runMigrations } from "./migrate.js";

async function main(): Promise<void> {
  let config;
  try {
    config = loadConfig();
  } catch (error) {
    if (error instanceof ConfigError) {
      process.stderr.write(`${error.message}\n`);
      process.exitCode = 1;
      return;
    }
    throw error;
  }

  const logger = createLogger({ level: config.logLevel });
  try {
    await runMigrations(config, { logger });
  } catch (error) {
    logger.error("db.migrations.boot_failed", {
      errorName: error instanceof Error ? error.name : "UnknownError",
      errorCode: databaseErrorCode(error) ?? "unknown",
    });
    process.exitCode = 1;
  }
}

void main();
