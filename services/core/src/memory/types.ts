import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/**
 * Query executor for the memory module. A Drizzle transaction satisfies the
 * same shape so memory writes can compose inside a caller transaction
 * (services/core/AGENTS.md).
 */
export type MemoryDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;
