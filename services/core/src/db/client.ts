import { drizzle, type NodePgDatabase } from "drizzle-orm/node-postgres";
import { Pool, type PoolConfig } from "pg";

import type { AppConfig } from "../config/index.js";
import type { Logger } from "../http/logger.js";
import { schema } from "./schema.js";

/** Validated database settings from `src/config` (NFR-015). */
export type DatabaseConfig = Pick<AppConfig, "databaseUrl">;

/** Non-secret connection metadata safe for structured logs. */
export interface DatabaseTarget {
  readonly host: string;
  readonly port: number;
  readonly database: string;
}

export interface DatabasePoolOptions {
  readonly max?: number;
  readonly idleTimeoutMillis?: number;
  readonly connectionTimeoutMillis?: number;
  readonly keepAlive?: boolean;
  readonly applicationName?: string;
}

export interface CreateDatabaseOptions extends DatabasePoolOptions {
  readonly logger?: Logger;
}

export interface DatabaseHandle {
  readonly pool: Pool;
  readonly db: NodePgDatabase<typeof schema>;
  readonly target: DatabaseTarget;
  close(): Promise<void>;
}

/**
 * Reduce a PostgreSQL URL to non-secret connection metadata.
 *
 * Never returns or logs the username, password, or full connection string
 * (NFR-015, services/core/AGENTS.md secret hygiene).
 */
export function describeDatabaseTarget(databaseUrl: string): DatabaseTarget {
  let parsed: URL;
  try {
    parsed = new URL(databaseUrl);
  } catch {
    throw new Error("Invalid PostgreSQL connection URL.");
  }

  return Object.freeze({
    host: parsed.hostname,
    port: parsed.port === "" ? 5432 : Number.parseInt(parsed.port, 10),
    database: decodeURIComponent(parsed.pathname.replace(/^\/+/, "")),
  });
}

/** Extract a PostgreSQL error code without exposing error messages or parameters. */
export function databaseErrorCode(error: unknown): string | undefined {
  if (typeof error !== "object" || error === null || !("code" in error)) {
    return undefined;
  }
  const code = (error as { readonly code?: unknown }).code;
  return typeof code === "string" ? code : undefined;
}

/** Create a PostgreSQL 16 connection pool from validated configuration. */
export function createDatabasePool(
  config: DatabaseConfig,
  options: DatabasePoolOptions = {},
): Pool {
  describeDatabaseTarget(config.databaseUrl);

  const poolConfig: PoolConfig = {
    connectionString: config.databaseUrl,
    application_name: options.applicationName ?? "envoy-core",
    max: options.max ?? 10,
    // Remote PostgreSQL connection setup can exceed a few seconds after the
    // pool closes an idle connection; keep connections warm and allow the
    // connect latency so the first request after idle does not fail (NFR-001,
    // NFR-008).
    idleTimeoutMillis: options.idleTimeoutMillis ?? 60_000,
    connectionTimeoutMillis: options.connectionTimeoutMillis ?? 15_000,
    keepAlive: options.keepAlive ?? true,
  };

  return new Pool(poolConfig);
}

/**
 * Create the Drizzle database handle shared by the Core Service and workers.
 *
 * Pool-level errors are logged by code and non-secret target only; credentials
 * never enter logs or thrown messages.
 */
export function createDatabase(
  config: DatabaseConfig,
  options: CreateDatabaseOptions = {},
): DatabaseHandle {
  const logger = options.logger;
  const target = describeDatabaseTarget(config.databaseUrl);
  const pool = createDatabasePool(config, options);

  pool.on("error", (error) => {
    logger?.error("db.pool_error", {
      ...target,
      errorCode: databaseErrorCode(error) ?? "unknown",
    });
  });

  const db = drizzle(pool, { schema });
  let closing = false;

  return {
    pool,
    db,
    target,
    async close(): Promise<void> {
      if (closing) {
        return;
      }
      closing = true;
      await pool.end();
      logger?.info("db.closed", { ...target });
    },
  };
}

/** Confirm the relational store is reachable before serving or consuming work. */
export async function checkDatabaseConnection(pool: Pool): Promise<void> {
  await pool.query("SELECT 1");
}
