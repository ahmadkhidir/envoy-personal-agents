import { spawn, spawnSync, type ChildProcessWithoutNullStreams } from "node:child_process";
import { createServer } from "node:net";
import { fileURLToPath } from "node:url";

import { afterEach, describe, expect, it } from "vitest";

import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "./database-helpers.js";
import { validEnvironment } from "./helpers.js";

const coreRoot = fileURLToPath(new URL("../", import.meta.url));
const temporaryDatabases: TemporaryDatabase[] = [];

async function findFreePort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const probe = createServer();
    probe.once("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const address = probe.address();
      if (address === null || typeof address === "string") {
        probe.close();
        reject(new Error("Could not allocate a local TCP port."));
        return;
      }
      const { port } = address;
      probe.close((error) => {
        if (error) {
          reject(error);
          return;
        }
        resolve(port);
      });
    });
  });
}

async function freshDatabase(): Promise<TemporaryDatabase> {
  const database = await createTemporaryDatabase();
  temporaryDatabases.push(database);
  return database;
}

function startServerEntrypoint(port: number, databaseUrl: string): {
  readonly child: ChildProcessWithoutNullStreams;
  readonly logs: Record<string, unknown>[];
  readonly stderr: string[];
} {
  const child = spawn(process.execPath, ["--import", "tsx", "src/server.ts"], {
    cwd: coreRoot,
    env: {
      ...validEnvironment,
      NODE_ENV: "test",
      HOST: "127.0.0.1",
      PORT: String(port),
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
  context: ReturnType<typeof startServerEntrypoint>,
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
        `Server exited before ${event}: logs=${JSON.stringify(context.logs)} stderr=${context.stderr.join("")}`,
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

function parseJsonLines(output: string): Record<string, unknown>[] {
  return output
    .split("\n")
    .filter((line) => line.trim() !== "")
    .map((line) => JSON.parse(line) as Record<string, unknown>);
}

afterEach(async () => {
  while (temporaryDatabases.length > 0) {
    await temporaryDatabases.pop()?.drop();
  }
});

describe("Phase 0 gate: Core Service deliverable (C-055, NFR-008, NFR-014, NFR-015)", () => {
  it(
    "boots the server entrypoint with PostgreSQL configuration and serves the C-055 health contract",
    async () => {
      const database = await freshDatabase();
      const port = await findFreePort();
      const context = startServerEntrypoint(port, database.url);
      const exited = waitForExit(context.child);

      try {
        const started = await waitForLog(context, "server.started");
        expect(started).toMatchObject({
          nodeEnv: "test",
          host: "127.0.0.1",
          port,
        });

        for (const path of ["/healthz", "/health"]) {
          const response = await fetch(`http://127.0.0.1:${port}${path}`, {
            headers: { "X-Correlation-Id": `gate-health-${path.slice(1)}` },
          });

          expect(response.status, path).toBe(200);
          expect(response.headers.get("content-type"), path).toContain("application/json");
          expect(await response.json(), path).toEqual({ status: "ok" });
        }

        expect(context.child.kill("SIGTERM")).toBe(true);
        expect(await exited).toEqual({ code: 0, signal: null });
        expect(context.logs.map((entry) => entry["event"])).toEqual(
          expect.arrayContaining(["server.started", "server.stopping", "server.stopped"]),
        );

        const serialized = JSON.stringify(context.logs);
        expect(serialized).not.toContain(decodeURIComponent(new URL(database.url).password));
        expect(context.logs.some((entry) => String(entry["event"]).startsWith("analytics."))).toBe(
          false,
        );
        expect(context.stderr.join("")).toBe("");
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
    "applies the Phase 1 schema migrations through the CLI to a fresh database and records state",
    async () => {
      const database = await freshDatabase();
      const env = {
        ...validEnvironment,
        DATABASE_URL: database.url,
      };

      for (const run of [1, 2]) {
        const result = spawnSync(
          process.execPath,
          ["--import", "tsx", "src/db/migrate-cli.ts"],
          {
            cwd: coreRoot,
            env,
            encoding: "utf8",
            timeout: 30_000,
          },
        );

        expect(result.error, `run ${run}`).toBeUndefined();
        expect(result.status, `run ${run} stderr=${result.stderr}`).toBe(0);
        expect(result.stderr, `run ${run}`).toBe("");

        const logs = parseJsonLines(result.stdout);
        expect(logs.find((entry) => entry["event"] === "db.migrations.applied")).toMatchObject({
          database: database.name,
          applied: 2,
          legalDocuments: 3,
        });
        expect(JSON.stringify(logs)).not.toContain(decodeURIComponent(new URL(database.url).password));
      }

      const state = await withDatabaseClient(database.url, async (client) => {
        const tables = await client.query<{ tablename: string }>(
          "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename",
        );
        const applied = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM drizzle.__drizzle_migrations",
        );
        const legalDocuments = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM legal_documents",
        );
        return {
          tables: tables.rows.map((row) => row.tablename),
          applied: Number(applied.rows[0]?.count ?? "0"),
          legalDocuments: Number(legalDocuments.rows[0]?.count ?? "0"),
        };
      });

      expect(state.tables).toHaveLength(27);
      expect(state.tables).toEqual(
        expect.arrayContaining(["accounts", "legal_documents", "policy_rules"]),
      );
      expect(state.applied).toBe(2);
      expect(state.legalDocuments).toBe(3);
    },
    45_000,
  );
});
