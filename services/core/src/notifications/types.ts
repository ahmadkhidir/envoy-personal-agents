import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/**
 * Query executor for the notifications module. A Drizzle transaction
 * satisfies the same shape so a caller can write an invitation and its
 * in-app Notification atomically (services/core/AGENTS.md).
 */
export type NotificationsDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

export interface NotificationTriggerContext {
  readonly correlationId?: string;
}

export interface NotificationReadContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}
