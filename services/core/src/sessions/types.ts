import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../db/schema.js";
import type { AnalyticsDispatcher } from "../analytics/index.js";
import type { Logger } from "../http/logger.js";
import type { SessionMessageView, SessionTurnResult } from "./contracts.js";

/**
 * Query executor for the owner-sessions module. A Drizzle transaction
 * satisfies the same shape so multi-record writes stay atomic
 * (services/core/AGENTS.md).
 */
export type SessionsDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Request context needed for correlation and analytics common properties. */
export interface SessionsRequestContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

/** Proposal draft kinds stored by the private NFR-046 draft store. */
export type ProposalDraftKind = "friendThread" | "addParticipant";

/**
 * Ephemeral proposal draft (FEAT-003, NFR-046). Never a persisted product
 * entity or part of the C-017 owner export.
 */
export interface ProposalDraft {
  readonly proposalId: string;
  readonly accountId: string;
  readonly ownerSessionId: string;
  readonly kind: ProposalDraftKind;
  readonly payload: Readonly<Record<string, unknown>>;
  readonly createdAt: Date;
  readonly expiresAt: Date;
}

export interface CreateProposalDraftInput {
  readonly accountId: string;
  readonly ownerSessionId: string;
  readonly kind: ProposalDraftKind;
  readonly payload: Readonly<Record<string, unknown>>;
  readonly now?: Date;
}

/**
 * Private proposal-draft lifecycle (FEAT-003, FEAT-004, NFR-046).
 *
 * `consume` and `cancel` are one-use: the row is deleted in the same
 * statement that returns it. `get`, `consume`, and `cancel` refuse expired
 * drafts; `deleteForSession` runs when a source session closes or is deleted;
 * `pruneExpired` is the worker cleanup hook.
 */
export interface ProposalDraftStore {
  create(input: CreateProposalDraftInput): Promise<ProposalDraft>;
  get(
    proposalId: string,
    accountId: string,
    now?: Date,
  ): Promise<ProposalDraft | null>;
  consume(proposalId: string, accountId: string, now?: Date): Promise<ProposalDraft | null>;
  cancel(proposalId: string, accountId: string, now?: Date): Promise<boolean>;
  deleteForSession(ownerSessionId: string): Promise<number>;
  pruneExpired(now?: Date): Promise<number>;
  prune(now?: Date): Promise<number>;
}

/**
 * Input handed to the Agent Orchestrator turn processor after C-027 POST has
 * persisted the owner SessionMessage and defaulted the session title/preview.
 * The processor owns the model call, agent message persistence, and any
 * proposal draft creation through the shared proposal draft store.
 */
export interface OwnerSessionTurnInput {
  readonly accountId: string;
  readonly ownerSessionId: string;
  readonly personalAgentId: string;
  readonly ownerMessage: SessionMessageView;
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
  readonly now: Date;
}

/**
 * Agent Orchestrator boundary consumed by C-027 POST (FEAT-003). Returns a
 * contract-valid SessionTurnResult; refuses with HttpError (400/403/404/409)
 * without leaving proposals behind when the turn cannot run.
 */
export interface OwnerSessionTurnProcessor {
  process(input: OwnerSessionTurnInput): Promise<SessionTurnResult>;
}

export interface SessionsServiceDependencies {
  readonly db: SessionsDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly clock?: () => Date;
  readonly turnProcessor: OwnerSessionTurnProcessor;
  readonly proposalDraftStore?: ProposalDraftStore;
}
