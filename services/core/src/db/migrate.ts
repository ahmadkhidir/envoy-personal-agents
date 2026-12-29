import { fileURLToPath } from "node:url";

import { drizzle } from "drizzle-orm/node-postgres";
import { migrate } from "drizzle-orm/node-postgres/migrator";
import type { PoolClient } from "pg";

import type { Logger } from "../http/logger.js";
import {
  createDatabasePool,
  databaseErrorCode,
  describeDatabaseTarget,
  type DatabaseConfig,
  type DatabaseTarget,
} from "./client.js";
import { seedLegalDocuments, type LegalDocumentSeed } from "./legal-seed.js";
import { schema } from "./schema.js";

const DEFAULT_MIGRATIONS_FOLDER = fileURLToPath(new URL("../../drizzle/", import.meta.url));

// Stable 32-bit key for pg_advisory_lock so concurrent migrators serialize.
const MIGRATION_LOCK_KEY = 0x454e564f;

export interface AppliedMigration {
  readonly id: number;
  readonly hash: string;
  readonly createdAt: number;
}

export interface MigrationResult {
  readonly target: DatabaseTarget;
  readonly migrations: readonly AppliedMigration[];
  readonly legalDocuments: readonly LegalDocumentSeed[];
}

export interface RunMigrationsOptions {
  readonly migrationsFolder?: string;
  readonly logger?: Logger;
}

async function readAppliedMigrations(client: PoolClient): Promise<AppliedMigration[]> {
  const result = await client.query<{ id: number; hash: string; created_at: string }>(
    "SELECT id, hash, created_at FROM drizzle.__drizzle_migrations ORDER BY id ASC",
  );
  return result.rows.map((row) => ({
    id: row.id,
    hash: row.hash,
    createdAt: Number(row.created_at),
  }));
}

/**
 * Apply pending drizzle-kit migrations to the PostgreSQL 16 Relational Store.
 *
 * Drizzle runs each migration batch inside a transaction, so a failing migration
 * rolls back its DDL and migration-state insert together. The advisory lock
 * keeps concurrent Core Service and worker boots from racing migrations.
 */
export async function runMigrations(
  config: DatabaseConfig,
  options: RunMigrationsOptions = {},
): Promise<MigrationResult> {
  const migrationsFolder = options.migrationsFolder ?? DEFAULT_MIGRATIONS_FOLDER;
  const logger = options.logger;
  const target = describeDatabaseTarget(config.databaseUrl);
  const pool = createDatabasePool(config, { max: 1, applicationName: "envoy-migrator" });
  let client: PoolClient | undefined;
  let lockHeld = false;

  try {
    client = await pool.connect();
    await client.query("SELECT pg_advisory_lock($1)", [MIGRATION_LOCK_KEY]);
    lockHeld = true;

    const database = drizzle(client, { schema });
    await migrate(database, {
      migrationsFolder,
      migrationsSchema: "drizzle",
      migrationsTable: "__drizzle_migrations",
    });

    const migrations = await readAppliedMigrations(client);
    const legalDocumentsTable = await client.query<{ relation: string | null }>(
      "SELECT to_regclass('public.legal_documents')::text AS relation",
    );
    const legalDocuments =
      legalDocumentsTable.rows[0]?.relation === null
        ? []
        : await seedLegalDocuments(database);
    logger?.info("db.migrations.applied", {
      ...target,
      applied: migrations.length,
      legalDocuments: legalDocuments.length,
    });
    return { target, migrations, legalDocuments };
  } catch (error) {
    logger?.error("db.migrations.failed", {
      ...target,
      errorName: error instanceof Error ? error.name : "UnknownError",
      errorCode: databaseErrorCode(error) ?? "unknown",
    });
    throw error;
  } finally {
    if (client !== undefined) {
      if (lockHeld) {
        try {
          await client.query("SELECT pg_advisory_unlock($1)", [MIGRATION_LOCK_KEY]);
        } catch {
          // Losing the connection releases the session advisory lock.
        }
      }
      client.release();
    }
    await pool.end();
  }
}
