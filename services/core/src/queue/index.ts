import { PgBoss } from "pg-boss";

import type { DatabaseHandle } from "../db/client.js";

/** Queue registered by the Phase 0 worker baseline; no product jobs are defined yet. */
export const BASELINE_QUEUE_NAME = "baseline";

export interface QueueBossOptions {
  readonly schema?: string;
  readonly supervise?: boolean;
  readonly schedule?: boolean;
}

/**
 * Create pg-boss backed by the Core Service PostgreSQL pool.
 *
 * Sharing the pool keeps the worker on the validated relational-store
 * connection and lets `DatabaseHandle.close()` release every connection after
 * pg-boss has drained.
 */
export function createQueueBoss(
  database: DatabaseHandle,
  options: QueueBossOptions = {},
): PgBoss {
  return new PgBoss({
    db: {
      executeSql: async (text: string, values?: unknown[]) => {
        const result = await database.pool.query(text, values);
        return { rows: result.rows };
      },
    },
    schema: options.schema ?? "pgboss",
    supervise: options.supervise ?? true,
    schedule: options.schedule ?? false,
    migrate: true,
  });
}

/** Register the baseline queue idempotently on worker startup. */
export async function registerBaselineQueue(boss: PgBoss): Promise<void> {
  await boss.createQueue(BASELINE_QUEUE_NAME);
}
