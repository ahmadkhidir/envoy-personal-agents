import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/**
 * Query executor for the friends module. A Drizzle transaction satisfies the
 * same shape so invitation, consent, and notification writes stay atomic
 * (services/core/AGENTS.md).
 */
export type FriendsDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Request context needed for correlation and analytics common properties. */
export interface FriendsRequestContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}
