import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { fileURLToPath } from "node:url";

import { afterEach, describe, expect, it } from "vitest";

import { BASELINE_QUEUE_NAME } from "../src/queue/index.js";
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

describe("pg-boss worker baseline (architecture.md Data Flow Patterns)", () => {
  it(
    "connects, registers the baseline queue, and shuts down gracefully on SIGTERM",
    async () => {
      const database = await createTemporaryDatabase();
      temporaryDatabases.push(database);
      const context = startWorkerProcess(database.url);
      const exited = waitForExit(context.child);

      try {
        const started = await waitForLog(context, "worker.started");
        expect(started).toMatchObject({
          database: database.name,
          queue: BASELINE_QUEUE_NAME,
        });

        const queued = await withDatabaseClient(database.url, async (client) => {
          const result = await client.query<{ name: string }>(
            "SELECT name FROM pgboss.queue WHERE name = $1",
            [BASELINE_QUEUE_NAME],
          );
          return result.rows.map((row) => row.name);
        });
        expect(queued).toEqual([BASELINE_QUEUE_NAME]);

        expect(context.child.kill("SIGTERM")).toBe(true);
        const result = await exited;
        expect(result).toEqual({ code: 0, signal: null });

        await waitForLog(context, "worker.stopped");
        expect(context.logs.map((entry) => entry["event"])).toEqual(
          expect.arrayContaining([
            "worker.started",
            "worker.signal",
            "worker.stopping",
            "worker.stopped",
          ]),
        );
        const password = decodeURIComponent(new URL(database.url).password);
        expect(JSON.stringify(context.logs)).not.toContain(password);
        expect(context.stderr.join("")).toBe("");

        const persisted = await withDatabaseClient(database.url, async (client) => {
          const result = await client.query<{ name: string }>(
            "SELECT name FROM pgboss.queue WHERE name = $1",
            [BASELINE_QUEUE_NAME],
          );
          return result.rows.map((row) => row.name);
        });
        expect(persisted).toEqual([BASELINE_QUEUE_NAME]);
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
