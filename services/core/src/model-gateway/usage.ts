import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import { modelUsageRecords, type schema } from "../db/schema.js";
import type { ModelUsageRecordInput } from "./types.js";

/** Query executor for Model Gateway usage persistence; a Drizzle transaction also satisfies it. */
export type ModelGatewayDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Persists one ModelUsageRecord per model step (schema.md ModelUsageRecord). */
export interface ModelUsageStore {
  record(record: ModelUsageRecordInput): Promise<void>;
}

export function createPostgresModelUsageStore(db: ModelGatewayDatabase): ModelUsageStore {
  return {
    async record(record: ModelUsageRecordInput): Promise<void> {
      await db.insert(modelUsageRecords).values({
        id: record.id,
        featureId: record.featureId,
        accountId: record.accountId,
        personalAgentId: record.personalAgentId,
        ownerSessionId: record.ownerSessionId,
        friendThreadId: record.friendThreadId,
        provider: record.provider,
        modelVersion: record.modelVersion,
        inputTokens: record.inputTokens,
        outputTokens: record.outputTokens,
        costMinor: record.costMinor,
        costCurrency: record.costCurrency,
        createdAt: record.createdAt,
      });
    },
  };
}
