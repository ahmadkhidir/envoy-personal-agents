import { PgBoss, type Queue } from "pg-boss";
import { z } from "zod";

import type { DatabaseHandle } from "../db/client.js";

/** Queue registered by the Phase 0 worker baseline. */
export const BASELINE_QUEUE_NAME = "baseline";

/** Worker queue for NFR-046 proposal-draft expiry cleanup. */
export const PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME = "proposal-draft-cleanup";

/** Stable idempotency key shared by every proposal-draft cleanup job. */
export const PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY = "proposal-draft-expiry";

/** Recurring cleanup cadence; keeps expired drafts removed within NFR-046. */
export const PROPOSAL_DRAFT_CLEANUP_SCHEDULE = "*/15 * * * *";

/**
 * Exclusive queue with bounded exponential backoff so duplicate scheduler and
 * startup deliveries coalesce to one cleanup effect and transient failures
 * retry a bounded number of times (services/core/AGENTS.md queued state safety).
 */
export const PROPOSAL_DRAFT_CLEANUP_QUEUE_OPTIONS = {
  policy: "exclusive",
  retryLimit: 5,
  retryDelay: 10,
  retryBackoff: true,
  retryDelayMax: 300,
  expireInSeconds: 60,
} as const satisfies Omit<Queue, "name">;

/** Validated payload carried by every proposal-draft cleanup job. */
export const proposalDraftCleanupJobSchema = z
  .object({
    idempotencyKey: z.literal(PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY),
  })
  .strict();

export type ProposalDraftCleanupJobData = z.infer<typeof proposalDraftCleanupJobSchema>;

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

/**
 * Register the proposal-draft cleanup queue and its recurring schedule. The
 * schedule carries the stable idempotency key and catches up once after
 * downtime so expired drafts are still pruned.
 */
export async function registerProposalDraftCleanupQueue(boss: PgBoss): Promise<void> {
  await boss.createQueue(
    PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
    PROPOSAL_DRAFT_CLEANUP_QUEUE_OPTIONS,
  );
  await boss.schedule(
    PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
    PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
    { idempotencyKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY },
    {
      key: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
      singletonKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
      missed: "once",
    },
  );
}

/**
 * Enqueue one idempotent cleanup job. The stable singleton key makes a boot
 * sweep coalesce with an already queued or active cleanup on the exclusive
 * queue, and duplicate delivery stays harmless because pruning is idempotent.
 */
export async function enqueueProposalDraftCleanup(boss: PgBoss): Promise<string | null> {
  return boss.send(
    PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
    { idempotencyKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY },
    { singletonKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY },
  );
}
