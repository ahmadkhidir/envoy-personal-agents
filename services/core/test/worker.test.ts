import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { fileURLToPath } from "node:url";

import { afterEach, describe, expect, it } from "vitest";

import { runMigrations } from "../src/db/migrate.js";
import {
  BASELINE_QUEUE_NAME,
  PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
  PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
  PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
} from "../src/queue/index.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "./database-helpers.js";
import { validEnvironment } from "./helpers.js";

const coreRoot = fileURLToPath(new URL("../", import.meta.url));
const temporaryDatabases: TemporaryDatabase[] = [];

function startWorkerProcess(databaseUrl: string): {
  readonly child: ChildProcessWithoutNullStreams;
  readonly logs: Record<string, unknown>[];
  readonly stderr: string[];
} {
  const child = spawn(process.execPath, ["--import", "tsx", "src/worker.ts"], {
    cwd: coreRoot,
    env: {
      ...validEnvironment,
      DATABASE_URL: databaseUrl,
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  const logs: Record<string, unknown>[] = [];
  const stderr: string[] = [];

  let pending = "";
  child.stdout.setEncoding("utf8");
  child.stdout.on("data", (chunk: string) => {
    pending += chunk;
    const lines = pending.split("\n");
    pending = lines.pop() ?? "";
    for (const line of lines) {
      if (line.trim() === "") {
        continue;
      }
      logs.push(JSON.parse(line) as Record<string, unknown>);
    }
  });
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk: string) => {
    stderr.push(chunk);
  });

  return { child, logs, stderr };
}

async function waitForLog(
  context: ReturnType<typeof startWorkerProcess>,
  event: string,
  timeoutMs = 20_000,
): Promise<Record<string, unknown>> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const found = context.logs.find((entry) => entry["event"] === event);
    if (found !== undefined) {
      return found;
    }
    if (context.child.exitCode !== null) {
      throw new Error(
        `Worker exited before ${event}: logs=${JSON.stringify(context.logs)} stderr=${context.stderr.join("")}`,
      );
    }
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
  throw new Error(
    `Timed out waiting for ${event}: logs=${JSON.stringify(context.logs)} stderr=${context.stderr.join("")}`,
  );
}

function waitForExit(child: ChildProcessWithoutNullStreams): Promise<{
  code: number | null;
  signal: NodeJS.Signals | null;
}> {
  return new Promise((resolve) => {
    child.once("exit", (code, signal) => resolve({ code, signal }));
  });
}

afterEach(async () => {
  while (temporaryDatabases.length > 0) {
    await temporaryDatabases.pop()?.drop();
  }
});

describe("pg-boss worker composition (architecture.md Data Flow Patterns, NFR-046)", () => {
  it(
    "connects, registers the baseline and proposal-draft cleanup queues, and shuts down gracefully on SIGTERM",
    async () => {
      const database = await createTemporaryDatabase();
      temporaryDatabases.push(database);
      await runMigrations({ databaseUrl: database.url });
      const context = startWorkerProcess(database.url);
      const exited = waitForExit(context.child);

      try {
        const started = await waitForLog(context, "worker.started");
        expect(started).toMatchObject({
          database: database.name,
          queue: BASELINE_QUEUE_NAME,
          queues: [BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
          cleanupSchedule: PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
        });

        const queued = await withDatabaseClient(database.url, async (client) => {
          const result = await client.query<{ name: string }>(
            "SELECT name FROM pgboss.queue WHERE name = ANY($1) ORDER BY name",
            [[BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME]],
          );
          return result.rows.map((row) => row.name);
        });
        expect(queued).toEqual([BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME].sort());

        expect(context.child.kill("SIGTERM")).toBe(true);
        const result = await exited;
        expect(result).toEqual({ code: 0, signal: null });

        await waitForLog(context, "worker.stopped");
        expect(context.logs.map((entry) => entry["event"])).toEqual(
          expect.arrayContaining([
            "worker.started",
            "worker.signal",
            "worker.stopping",
            "worker.drained",
            "worker.stopped",
          ]),
        );
        const password = decodeURIComponent(new URL(database.url).password);
        expect(JSON.stringify(context.logs)).not.toContain(password);
        expect(context.stderr.join("")).toBe("");

        const persisted = await withDatabaseClient(database.url, async (client) => {
          const result = await client.query<{ name: string }>(
            "SELECT name FROM pgboss.queue WHERE name = ANY($1) ORDER BY name",
            [[BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME]],
          );
          return result.rows.map((row) => row.name);
        });
        expect(persisted).toEqual([BASELINE_QUEUE_NAME, PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME].sort());
      } finally {
        if (context.child.exitCode === null) {
          context.child.kill("SIGKILL");
          await exited;
        }
      }
    },
    30_000,
  );

  it(
    "prunes expired proposal drafts with stable idempotency keys and bounded backoff retries",
    async () => {
      const database = await createTemporaryDatabase();
      temporaryDatabases.push(database);
      await runMigrations({ databaseUrl: database.url });

      const now = new Date();
      const expiredCreatedAt = new Date(now.getTime() - 25 * 60 * 60 * 1000);
      const expiredAt = new Date(expiredCreatedAt.getTime() + 24 * 60 * 60 * 1000);
      const freshCreatedAt = new Date(now.getTime() - 60 * 60 * 1000);
      const freshExpiresAt = new Date(freshCreatedAt.getTime() + 24 * 60 * 60 * 1000);

      await withDatabaseClient(database.url, async (client) => {
        await client.query(
          `INSERT INTO accounts (id, external_subject_id, email, display_name, locale, status)
           VALUES ($1, $2, $3, $4, $5, 'active')`,
          ["acc-worker", "subject-worker", "worker@example.test", "Worker Owner", "en-US"],
        );
        await client.query(
          `INSERT INTO personal_agents (id, account_id, status) VALUES ($1, $2, 'active')`,
          ["agent-worker", "acc-worker"],
        );
        await client.query(
          `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title, status)
           VALUES ($1, $2, $3, '', 'active')`,
          ["session-worker", "acc-worker", "agent-worker"],
        );
        await client.query(
          `INSERT INTO private.proposal_drafts
             (id, account_id, owner_session_id, kind, payload, created_at, expires_at)
           VALUES ($1, $2, $3, 'friendThread', '{}'::jsonb, $4, $5)`,
          [
            "draft-expired",
            "acc-worker",
            "session-worker",
            expiredCreatedAt,
            expiredAt,
          ],
        );
        await client.query(
          `INSERT INTO private.proposal_drafts
             (id, account_id, owner_session_id, kind, payload, created_at, expires_at)
           VALUES ($1, $2, $3, 'addParticipant', '{}'::jsonb, $4, $5)`,
          [
            "draft-fresh",
            "acc-worker",
            "session-worker",
            freshCreatedAt,
            freshExpiresAt,
          ],
        );
      });

      const context = startWorkerProcess(database.url);
      const exited = waitForExit(context.child);
      try {
        await waitForLog(context, "worker.started");
        const prunedLog = await waitForLog(context, "worker.proposal_drafts_pruned");
        expect(prunedLog).toMatchObject({
          queue: PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME,
          idempotencyKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
          pruned: 1,
        });

        const remaining = await withDatabaseClient(database.url, async (client) => {
          const drafts = await client.query<{ id: string }>(
            "SELECT id FROM private.proposal_drafts ORDER BY id",
          );
          const queue = await client.query<{
            policy: string;
            retry_limit: number;
            retry_delay: number;
            retry_backoff: boolean;
            retry_delay_max: number;
            expire_seconds: number;
          }>(
            `SELECT policy, retry_limit, retry_delay, retry_backoff, retry_delay_max, expire_seconds
               FROM pgboss.queue WHERE name = $1`,
            [PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
          );
          const schedule = await client.query<{
            key: string;
            cron: string;
            options: Record<string, unknown>;
          }>(
            "SELECT key, cron, options FROM pgboss.schedule WHERE name = $1",
            [PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
          );
          const jobs = await client.query<{
            singleton_key: string;
            data: Record<string, unknown>;
          }>(
            `SELECT singleton_key, data FROM pgboss.job
              WHERE name = $1 ORDER BY created_on DESC LIMIT 1`,
            [PROPOSAL_DRAFT_CLEANUP_QUEUE_NAME],
          );
          return { drafts: drafts.rows, queue: queue.rows, schedule: schedule.rows, jobs: jobs.rows };
        });

        expect(remaining.drafts.map((draft) => draft.id)).toEqual(["draft-fresh"]);
        expect(remaining.queue).toEqual([
          {
            policy: "exclusive",
            retry_limit: 5,
            retry_delay: 10,
            retry_backoff: true,
            retry_delay_max: 300,
            expire_seconds: 60,
          },
        ]);
        expect(remaining.schedule).toHaveLength(1);
        expect(remaining.schedule[0]).toMatchObject({
          key: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
          cron: PROPOSAL_DRAFT_CLEANUP_SCHEDULE,
        });
        expect(remaining.schedule[0]?.options).toMatchObject({
          singletonKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
          missed: "once",
        });
        expect(remaining.jobs).toHaveLength(1);
        expect(remaining.jobs[0]).toMatchObject({
          singleton_key: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY,
          data: { idempotencyKey: PROPOSAL_DRAFT_CLEANUP_IDEMPOTENCY_KEY },
        });

        expect(context.child.kill("SIGTERM")).toBe(true);
        expect(await exited).toEqual({ code: 0, signal: null });
        expect(context.stderr.join("")).toBe("");
        expect(JSON.stringify(context.logs)).not.toContain(
          decodeURIComponent(new URL(database.url).password),
        );
      } finally {
        if (context.child.exitCode === null) {
          context.child.kill("SIGKILL");
          await exited;
        }
      }
    },
    30_000,
  );
});
