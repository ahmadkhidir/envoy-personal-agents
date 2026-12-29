import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/**
 * Query executor for the safety module. A Drizzle transaction satisfies the
 * same shape so report status changes and safety notifications commit
 * atomically (services/core/AGENTS.md).
 */
export type SafetyDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Context carried only for optional push dispatch on safety case updates. */
export interface SafetyCaseUpdateContext {
  readonly correlationId?: string;
}
