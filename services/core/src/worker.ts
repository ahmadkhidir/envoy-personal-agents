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
import {
  BASELINE_QUEUE_NAME,
  PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
  PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
  createQueueBoss,
  enqueueProposalDraftCleanup,
  proposalDraftCleanupJobSchema,
  registerBaselineQueue,
  registerProposalDraftCleanupQueue,
} from "./queue/index.js";
import { createProposalDraftStore } from "./sessions/index.js";

export interface StartWorkerOptions {
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

export interface WorkerHandle {
  readonly boss: PgBoss;
  readonly database: DatabaseHandle;
  close(): Promise<void>;
}

/**
 * Boot the pg-boss worker process: connect to the Relational Store, install
 * pg-boss schema if needed, register the baseline and proposal-draft cleanup
 * queues, install the cleanup handler with a stable idempotency key and
 * bounded exponential backoff, and return a handle whose `close()` drains the
 * queue, stops pg-boss gracefully, and releases the pool.
 *
 * Phase 2 C-027 turns are processed synchronously inside the Core Service
 * through the composed OwnerSessionTurnProcessor, so no queued orchestrator
 * step is registered until a later-phase asynchronous step ships.
 */
export async function startWorker(
  config: AppConfig,
  options: StartWorkerOptions = {},
): Promise<WorkerHandle> {
  const logger = options.logger ?? createLogger({ level: config.logLevel });
  const clock = options.clock ?? (() => new Date());
  const database = createDatabase(config, { logger });
  const boss = createQueueBoss(database);
  const proposalDraftStore = createProposalDraftStore(database.db, { clock });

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
    await registerProposalDraftCleanupQueue(boss);
    await boss.work(
      PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
      { pollingIntervalSeconds: 0.5 },
      async (jobs) => {
        let pruned = 0;
        for (const job of jobs) {
          const parsed = proposalDraftCleanupJobSchema.safeParse(job.data);
          if (!parsed.success) {
            const error = new Error("Invalid proposal-draft cleanup job payload.");
            logger.error("worker.job_failed", {
              ...database.target,
              queue: PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
              jobId: job.id,
              errorName: error.name,
            });
            throw error;
          }
          try {
            const prunedCount = await proposalDraftStore.prune(clock());
            pruned += prunedCount;
            logger.info("worker.proposal_drafts_pruned", {
              ...database.target,
              queue: PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
              jobId: job.id,
              idempotencyKey: parsed.data.idempotencyKey,
              pruned: prunedCount,
            });
          } catch (error) {
            logger.error("worker.job_failed", {
              ...database.target,
              queue: PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
              jobId: job.id,
              errorName: error instanceof Error ? error.name : "UnknownError",
              errorCode: databaseErrorCode(error) ?? "unknown",
            });
            throw error;
          }
        }
        return { pruned };
      },
    );
    await enqueueProposalDraftCleanup(boss);
    logger.info("worker.started", {
      ...database.target,
      queue: BASELINE_QUEUE_NAME,
      queues: [BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
      cleanupSchedule: PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
    });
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
      logger.info("worker.stopping", {
        ...database.target,
        queue: BASELINE_QUEUE_NAME,
        queues: [BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
      });
      let drainError: unknown;
      try {
        const drained = await boss.drain({ timeoutSeconds: 25 });
        if (drained.timedOut) {
          logger.warn("worker.drain_timeout", {
            ...database.target,
            processed: drained.processed,
            failed: drained.failed,
          });
        } else {
          logger.info("worker.drained", {
            ...database.target,
            processed: drained.processed,
            failed: drained.failed,
          });
        }
      } catch (error) {
        drainError = error;
      }
      try {
        await boss.stop({ graceful: true, timeout: 5_000 });
      } finally {
        await database.close();
      }
      logger.info("worker.stopped", {
        ...database.target,
        queue: BASELINE_QUEUE_NAME,
        queues: [BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
      });
      if (drainError !== undefined) {
        throw drainError;
      }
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
