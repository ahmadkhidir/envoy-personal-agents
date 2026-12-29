import { pathToFileURL } from "node:url";

import type { PgBoss } from "pg-boss";

import { ConfigError, loadConfig, type AppConfig } from "./config/index.js";
import {
  checkDatabaseConnection,
  createDatabase,
  databaseErrorCode,
  type DatabaseHandle,
} from "./db/client.js";
import { createLogger, type Logger } from "./http/logger.js";
import { BASELINE_QUEUE_NAME, createQueueBoss, registerBaselineQueue } from "./queue/index.js";

export interface StartWorkerOptions {
  readonly logger?: Logger;
}

export interface WorkerHandle {
  readonly boss: PgBoss;
  readonly database: DatabaseHandle;
  close(): Promise<void>;
}

/**
 * Boot the pg-boss worker process: connect to the Relational Store, install
 * pg-boss schema if needed, register the baseline queue, and return a handle
 * whose `close()` drains and stops pg-boss before releasing the pool.
 */
export async function startWorker(
  config: AppConfig,
  options: StartWorkerOptions = {},
): Promise<WorkerHandle> {
  const logger = options.logger ?? createLogger({ level: config.logLevel });
  const database = createDatabase(config, { logger });
  const boss = createQueueBoss(database);

  boss.on("error", (error) => {
    logger.error("worker.queue_error", {
      ...database.target,
      errorName: error.name,
      errorCode: databaseErrorCode(error) ?? "unknown",
    });
  });

  try {
    await checkDatabaseConnection(database.pool);
    await boss.start();
    await registerBaselineQueue(boss);
    logger.info("worker.started", { ...database.target, queue: BASELINE_QUEUE_NAME });
  } catch (error) {
    logger.error("worker.start_failed", {
      ...database.target,
      errorName: error instanceof Error ? error.name : "UnknownError",
      errorCode: databaseErrorCode(error) ?? "unknown",
    });
    await boss.stop({ graceful: false, timeout: 1_000 }).catch(() => undefined);
    await database.close().catch(() => undefined);
    throw error;
  }

  let closing = false;
  return {
    boss,
    database,
    async close(): Promise<void> {
      if (closing) {
        return;
      }
      closing = true;
      logger.info("worker.stopping", { ...database.target, queue: BASELINE_QUEUE_NAME });
      try {
        await boss.stop({ graceful: true, timeout: 30_000 });
      } finally {
        await database.close();
      }
      logger.info("worker.stopped", { ...database.target, queue: BASELINE_QUEUE_NAME });
    },
  };
}

function isMainModule(): boolean {
  const entry = process.argv[1];
  return entry !== undefined && import.meta.url === pathToFileURL(entry).href;
}

function boot(): void {
  let config: AppConfig;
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

  void startWorker(config, { logger })
    .then((running) => {
      let stopping = false;
      const shutdown = (signal: NodeJS.Signals): void => {
        if (stopping) {
          return;
        }
        stopping = true;
        logger.info("worker.signal", { signal });
        running
          .close()
          .then(() => {
            process.exit(0);
          })
          .catch((error: unknown) => {
            logger.error("worker.stop_failed", {
              errorName: error instanceof Error ? error.name : "UnknownError",
            });
            process.exit(1);
          });
      };

      process.once("SIGINT", () => shutdown("SIGINT"));
      process.once("SIGTERM", () => shutdown("SIGTERM"));
    })
    .catch(() => {
      process.exitCode = 1;
    });
}

if (isMainModule()) {
  boot();
}
