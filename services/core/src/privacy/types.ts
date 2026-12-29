import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";

/** Query executor for the privacy module; a Drizzle transaction also satisfies it. */
export type PrivacyDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Request-scoped context for privacy analytics and logs. */
export interface PrivacyContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

/** Raised when an owner's export payload cannot be assembled right now (C-017). */
export class PrivacyExportUnavailableError extends Error {
  constructor() {
    super("The export is temporarily unavailable. Try again shortly.");
    this.name = "PrivacyExportUnavailableError";
  }
}
