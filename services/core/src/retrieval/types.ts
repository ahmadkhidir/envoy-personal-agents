import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";
import type { OwnerSessionView, SessionMessageView } from "../sessions/contracts.js";

/**
 * Query executor for Retrieval and Session Search. A Drizzle transaction
 * satisfies the same shape so callers can read a consistent snapshot
 * (services/core/AGENTS.md).
 */
export type RetrievalDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Default bounded message window for one session-scoped turn context. */
export const DEFAULT_RETRIEVAL_MAX_MESSAGES = 40;

/** Upper bound for session message and search reads to keep context bounded. */
export const MAX_RETRIEVAL_MAX_MESSAGES = 200;

/** Default match limit for current-session search. */
export const DEFAULT_RETRIEVAL_SEARCH_LIMIT = 50;

/** Active confirmed detail carried across this owner's sessions (FEAT-010, NFR-032). */
export interface RetrievedConfirmedMemory {
  readonly id: string;
  readonly label: string;
  readonly detailText: string;
  readonly confirmedAt: Date;
}

/** OwnerProfile carried into the turn context (schema.md OwnerProfile). */
export interface RetrievedOwnerProfile {
  readonly availabilityText: string;
  readonly preferencesText: string;
  readonly boundariesText: string;
}

/** Owner PolicyRule carried into the turn context (schema.md PolicyRule). */
export interface RetrievedPolicyRule {
  readonly id: string;
  readonly actionCategory: "messaging" | "scheduling" | "dataSharing" | "purchases";
  readonly scopeType: "friend" | "friendGroup" | "allFriends";
  readonly scopeAccountId: string | null;
  readonly scopeFriendGroupId: string | null;
  readonly effect: "allow" | "deny" | "approvalRequired";
}

/** Owner ResponseDesign carried into the turn context (schema.md ResponseDesign). */
export interface RetrievedResponseDesign {
  readonly instructionText: string;
}

/**
 * Session-scoped retrieval result (architecture.md § Component: Retrieval and
 * Session Search; FEAT-003). Contains only the current OwnerSession's messages
 * plus the acting owner's active ConfirmedMemory, OwnerProfile, PolicyRule,
 * and ResponseDesign; no other session or owner's content crosses this
 * boundary.
 */
export interface OwnerSessionRetrievalContext {
  readonly session: OwnerSessionView;
  readonly messages: readonly SessionMessageView[];
  readonly messagesTruncated: boolean;
  readonly confirmedMemories: readonly RetrievedConfirmedMemory[];
  readonly ownerProfile: RetrievedOwnerProfile | null;
  readonly policyRules: readonly RetrievedPolicyRule[];
  readonly responseDesign: RetrievedResponseDesign | null;
}

export interface RetrieveOwnerSessionContextInput {
  readonly accountId: string;
  readonly ownerSessionId: string;
  /** Optional acting agent guard; when supplied it must match the session's agent. */
  readonly personalAgentId?: string;
  readonly maxMessages?: number;
}

export interface SearchCurrentSessionInput {
  readonly accountId: string;
  readonly ownerSessionId: string;
  readonly q?: string;
  readonly limit?: number;
}

export interface RetrievalServiceDependencies {
  readonly db: RetrievalDatabase;
  readonly maxMessages?: number;
}
