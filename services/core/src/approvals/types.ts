import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/**
 * Query executor for the approvals module. A Drizzle transaction satisfies
 * the same shape so approval creation and decisions stay atomic
 * (services/core/AGENTS.md).
 */
export type ApprovalsDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Request context for correlation propagation and EVT-012 common properties. */
export interface ApprovalRequestContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}
