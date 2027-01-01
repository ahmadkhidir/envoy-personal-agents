import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { schema } from "../db/schema.js";
import type { Logger } from "../http/logger.js";
import type { ModelGateway } from "../model-gateway/index.js";
import type { PolicyEngine } from "../policy/index.js";
import type { RetrievalService } from "../retrieval/index.js";
import type { ProposalDraftStore } from "../sessions/types.js";

/**
 * Query executor for the Agent Orchestrator. A Drizzle transaction satisfies
 * the same shape so multi-record writes stay atomic (services/core/AGENTS.md).
 */
export type OrchestratorDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Default bounded turn context size, below the Model Gateway 32k ceiling. */
export const DEFAULT_TURN_CONTEXT_MAX_CHARS = 24_000;

/** Default number of recent current-session messages retrieved for a turn. */
export const DEFAULT_TURN_CONTEXT_MAX_MESSAGES = 40;

/** Active mutual friend eligible to be named in a proposal (FEAT-002, FEAT-004). */
export interface EligibleFriend {
  readonly accountId: string;
  readonly personalAgentId: string;
  readonly displayName: string;
}

/** Existing owner-visible friend thread eligible for an add-participant proposal. */
export interface OwnedFriendThread {
  readonly friendThreadId: string;
  readonly purpose: string;
  readonly status: "pending" | "active";
}

export interface OwnerSessionTurnProcessorDependencies {
  readonly db: OrchestratorDatabase;
  readonly modelGateway: ModelGateway;
  readonly analytics: AnalyticsDispatcher;
  readonly proposalDraftStore: ProposalDraftStore;
  readonly retrieval?: RetrievalService;
  readonly policyEngine?: PolicyEngine;
  readonly logger?: Logger;
  readonly clock?: () => Date;
  readonly maxContextChars?: number;
  readonly maxContextMessages?: number;
}
