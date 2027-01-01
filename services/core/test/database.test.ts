import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { afterEach, describe, expect, it } from "vitest";

import { loadConfig } from "../src/config/index.js";
import {
  checkDatabaseConnection,
  createDatabase,
  createDatabasePool,
  describeDatabaseTarget,
} from "../src/db/client.js";
import { runMigrations } from "../src/db/migrate.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "./database-helpers.js";
import { captureLogs, validEnvironment } from "./helpers.js";

const temporaryDatabases: TemporaryDatabase[] = [];

async function freshDatabase(): Promise<TemporaryDatabase> {
  const database = await createTemporaryDatabase();
  temporaryDatabases.push(database);
  return database;
}

function configFor(databaseUrl: string) {
  return loadConfig({ ...validEnvironment, DATABASE_URL: databaseUrl });
}

function secretValue(databaseUrl: string): string {
  const parsed = new URL(databaseUrl);
  return decodeURIComponent(parsed.password);
}

afterEach(async () => {
  while (temporaryDatabases.length > 0) {
    await temporaryDatabases.pop()?.drop();
  }
});

describe("PostgreSQL connection module (NFR-014, NFR-015)", () => {
  it(
    "connects from validated config and keeps credentials out of logs and targets",
    async () => {
      const database = await freshDatabase();
      const config = configFor(database.url);
      const logs = captureLogs();
      const handle = createDatabase(config, { logger: logs.logger });

      try {
        await checkDatabaseConnection(handle.pool);
        const parsed = new URL(database.url);
        expect(handle.target).toEqual({
          host: parsed.hostname,
          port: parsed.port === "" ? 5432 : Number.parseInt(parsed.port, 10),
          database: database.name,
        });
        expect(Object.keys(handle.target).sort()).toEqual(["database", "host", "port"]);
        expect(describeDatabaseTarget(database.url)).toEqual(handle.target);
      } finally {
        await handle.close();
      }

      expect(logs.entries.find((entry) => entry["event"] === "db.closed")).toMatchObject({
        database: database.name,
      });
      const serialized = logs.raw.join("");
      expect(serialized).not.toContain(secretValue(database.url));
      expect(serialized).not.toContain("envoy_dev_password");
    },
    15_000,
  );
});

describe("PostgreSQL pool latency tolerance (NFR-001, NFR-008)", () => {
  it("keeps connections warm and waits for remote PostgreSQL connection setup", async () => {
    const pool = createDatabasePool(
      configFor("postgresql://envoy:secret@db.example.test:5432/envoy"),
    );
    try {
      expect(pool.options.connectionTimeoutMillis).toBe(15_000);
      expect(pool.options.idleTimeoutMillis).toBe(60_000);
      expect(pool.options.keepAlive).toBe(true);
    } finally {
      await pool.end();
    }
  });
});

describe("Drizzle migration harness (schema.md Schema Overview)", () => {
  it(
    "applies the Phase 1 schema migrations to a fresh database and records migration state",
    async () => {
      const database = await freshDatabase();
      const config = configFor(database.url);
      const logs = captureLogs();

      const first = await runMigrations(config, { logger: logs.logger });
      expect(first.target.database).toBe(database.name);
      expect(first.migrations.map((migration) => migration.id)).toEqual([1, 2, 3, 4]);
      for (const migration of first.migrations) {
        expect(migration.hash).toMatch(/^[a-f0-9]{64}$/);
      }
      expect(first.legalDocuments).toHaveLength(3);

      const second = await runMigrations(config, { logger: logs.logger });
      expect(second.migrations).toEqual(first.migrations);
      expect(second.legalDocuments.map((document) => document.id)).toEqual(
        first.legalDocuments.map((document) => document.id),
      );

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
      expect(state.applied).toBe(4);
      expect(state.legalDocuments).toBe(3);
      const appliedLogs = logs.entries.filter(
        (entry) => entry["event"] === "db.migrations.applied",
      );
      expect(appliedLogs).toHaveLength(2);
      expect(appliedLogs[0]).toMatchObject({ applied: 4, legalDocuments: 3 });
      expect(logs.raw.join("")).not.toContain(secretValue(database.url));
    },
    15_000,
  );

  it(
    "rolls back a failing migration so no partial schema or migration record remains",
    async () => {
      const database = await freshDatabase();
      const config = configFor(database.url);
      const migrationsFolder = await mkdtemp(join(tmpdir(), "envoy-failing-migrations-"));

      try {
        await mkdir(join(migrationsFolder, "meta"), { recursive: true });
        await writeFile(
          join(migrationsFolder, "meta", "_journal.json"),
          JSON.stringify({
            version: "7",
            dialect: "postgresql",
            entries: [
              {
                idx: 0,
                version: "7",
                when: 1_798_521_602_573,
                tag: "0000_failing",
                breakpoints: true,
              },
            ],
          }),
        );
        await writeFile(
          join(migrationsFolder, "0000_failing.sql"),
          [
            "CREATE TABLE partial_state (id integer);",
            "--> statement-breakpoint",
            "THIS IS NOT VALID SQL;",
          ].join("\n"),
        );

        const logs = captureLogs();
        await expect(
          runMigrations(config, { migrationsFolder, logger: logs.logger }),
        ).rejects.toThrow();

        const state = await withDatabaseClient(database.url, async (client) => {
          const partial = await client.query<{ relation: string | null }>(
            "SELECT to_regclass('public.partial_state')::text AS relation",
          );
          const migrationTable = await client.query<{ relation: string | null }>(
            "SELECT to_regclass('drizzle.__drizzle_migrations')::text AS relation",
          );

          let applied = 0;
          if (migrationTable.rows[0]?.relation !== null) {
            const count = await client.query<{ count: string }>(
              "SELECT count(*)::text AS count FROM drizzle.__drizzle_migrations",
            );
            applied = Number(count.rows[0]?.count ?? "0");
          }
          return { partial: partial.rows[0]?.relation ?? null, applied };
        });

        expect(state.partial).toBeNull();
        expect(state.applied).toBe(0);
        expect(logs.entries.some((entry) => entry["event"] === "db.migrations.failed")).toBe(true);
        expect(logs.raw.join("")).not.toContain(secretValue(database.url));
      } finally {
        await rm(migrationsFolder, { force: true, recursive: true });
      }
    },
    15_000,
  );
});
