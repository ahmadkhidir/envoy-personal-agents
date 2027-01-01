import { and, asc, desc, eq, sql, type SQL } from "drizzle-orm";

import {
  accounts,
  confirmedMemories,
  ownerProfiles,
  ownerSessions,
  personalAgents,
  policyRules,
  responseDesigns,
  sessionMessages,
} from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import {
  projectOwnerSession,
  projectSessionMessage,
} from "../sessions/projections.js";
import type { SessionMessageView } from "../sessions/contracts.js";
import {
  DEFAULT_RETRIEVAL_MAX_MESSAGES,
  DEFAULT_RETRIEVAL_SEARCH_LIMIT,
  MAX_RETRIEVAL_MAX_MESSAGES,
  type OwnerSessionRetrievalContext,
  type RetrievalDatabase,
  type RetrievalServiceDependencies,
  type RetrieveOwnerSessionContextInput,
  type RetrievedConfirmedMemory,
  type RetrievedOwnerProfile,
  type RetrievedPolicyRule,
  type RetrievedResponseDesign,
  type SearchCurrentSessionInput,
} from "./types.js";

function sessionNotFound(): HttpError {
  return new HttpError(
    404,
    "owner_session_not_found",
    "The requested resource was not found.",
  );
}

function invalidRequest(): HttpError {
  return new HttpError(400, "invalid_request", "Check the request details and try again.");
}

function parseBound(value: number | undefined, fallback: number): number {
  const resolved = value ?? fallback;
  if (!Number.isInteger(resolved) || resolved < 1 || resolved > MAX_RETRIEVAL_MAX_MESSAGES) {
    throw invalidRequest();
  }
  return resolved;
}

/**
 * Retrieval and Session Search (architecture.md § Component: Retrieval and
 * Session Search; FEAT-003, FEAT-010, NFR-032).
 *
 * Every query is scoped to the acting owner and one active OwnerSession.
 * Other sessions, other owners, withdrawn or deleted session content, and
 * deleted ConfirmedMemory never cross this boundary.
 */
export class RetrievalService {
  private readonly db: RetrievalDatabase;
  private readonly defaultMaxMessages: number;

  constructor(dependencies: RetrievalServiceDependencies) {
    this.db = dependencies.db;
    this.defaultMaxMessages = dependencies.maxMessages ?? DEFAULT_RETRIEVAL_MAX_MESSAGES;
  }

  private async loadActiveOwnedSession(
    accountId: string,
    ownerSessionId: string,
    personalAgentId: string | undefined,
  ) {
    const [row] = await this.db
      .select({
        session: ownerSessions,
        accountStatus: accounts.status,
        agentId: personalAgents.id,
        agentStatus: personalAgents.status,
      })
      .from(ownerSessions)
      .innerJoin(accounts, eq(accounts.id, ownerSessions.accountId))
      .innerJoin(
        personalAgents,
        and(
          eq(personalAgents.id, ownerSessions.personalAgentId),
          eq(personalAgents.accountId, ownerSessions.accountId),
        ),
      )
      .where(
        and(
          eq(ownerSessions.id, ownerSessionId),
          eq(ownerSessions.accountId, accountId),
          eq(ownerSessions.status, "active"),
        ),
      )
      .limit(1);

    if (
      row === undefined ||
      row.session.accountId !== accountId ||
      row.session.status !== "active" ||
      (personalAgentId !== undefined && row.session.personalAgentId !== personalAgentId)
    ) {
      throw sessionNotFound();
    }
    if (row.accountStatus !== "active") {
      throw new HttpError(
        403,
        "account_inactive",
        "This account cannot direct its personal agent right now.",
      );
    }
    if (row.agentStatus !== "active") {
      throw new HttpError(
        403,
        "agent_unavailable",
        "Your personal agent is not available right now.",
      );
    }
    return row.session;
  }

  /**
   * Return the bounded current-session context for one owner turn.
   * Messages are chronological and limited to the latest `maxMessages`;
   * deleted or foreign sessions return 404.
   */
  async getOwnerSessionContext(
    input: RetrieveOwnerSessionContextInput,
  ): Promise<OwnerSessionRetrievalContext> {
    const maxMessages = parseBound(input.maxMessages, this.defaultMaxMessages);
    const session = await this.loadActiveOwnedSession(
      input.accountId,
      input.ownerSessionId,
      input.personalAgentId,
    );
    const personalAgentId = session.personalAgentId;

    const [messageRows, memoryRows, profileRows, ruleRows, designRows] =
      await Promise.all([
        this.db
          .select()
          .from(sessionMessages)
          .where(
            and(
              eq(sessionMessages.ownerSessionId, session.id),
              eq(sessionMessages.senderAccountId, input.accountId),
            ),
          )
          .orderBy(desc(sessionMessages.createdAt), desc(sessionMessages.id))
          .limit(maxMessages + 1),
        this.db
          .select()
          .from(confirmedMemories)
          .where(
            and(
              eq(confirmedMemories.accountId, input.accountId),
              eq(confirmedMemories.personalAgentId, personalAgentId),
              eq(confirmedMemories.status, "active"),
            ),
          )
          .orderBy(asc(confirmedMemories.confirmedAt), asc(confirmedMemories.id)),
        this.db
          .select()
          .from(ownerProfiles)
          .where(eq(ownerProfiles.accountId, input.accountId))
          .limit(1),
        this.db
          .select()
          .from(policyRules)
          .where(
            and(
              eq(policyRules.accountId, input.accountId),
              eq(policyRules.personalAgentId, personalAgentId),
            ),
          )
          .orderBy(asc(policyRules.createdAt), asc(policyRules.id)),
        this.db
          .select()
          .from(responseDesigns)
          .where(
            and(
              eq(responseDesigns.accountId, input.accountId),
              eq(responseDesigns.personalAgentId, personalAgentId),
            ),
          )
          .limit(1),
      ]);

    const messagesTruncated = messageRows.length > maxMessages;
    const limitedRows = messageRows.slice(0, maxMessages).reverse();

    const confirmedMemoriesView: RetrievedConfirmedMemory[] = memoryRows.map((row) => ({
      id: row.id,
      label: row.label,
      detailText: row.detailText,
      confirmedAt: row.confirmedAt,
    }));
    const profile = profileRows[0];
    const ownerProfile: RetrievedOwnerProfile | null =
      profile === undefined
        ? null
        : {
            availabilityText: profile.availabilityText,
            preferencesText: profile.preferencesText,
            boundariesText: profile.boundariesText,
          };
    const policyRulesView: RetrievedPolicyRule[] = ruleRows.map((row) => ({
      id: row.id,
      actionCategory: row.actionCategory,
      scopeType: row.scopeType,
      scopeAccountId: row.scopeAccountId,
      scopeFriendGroupId: row.scopeFriendGroupId,
      effect: row.effect,
    }));
    const design = designRows[0];
    const responseDesign: RetrievedResponseDesign | null =
      design === undefined ? null : { instructionText: design.instructionText };

    return {
      session: projectOwnerSession(session),
      messages: limitedRows.map(projectSessionMessage),
      messagesTruncated,
      confirmedMemories: confirmedMemoriesView,
      ownerProfile,
      policyRules: policyRulesView,
      responseDesign,
    };
  }

  /** Convenience alias for consumers that name the operation by its component. */
  async retrieveOwnerSessionContext(
    input: RetrieveOwnerSessionContextInput,
  ): Promise<OwnerSessionRetrievalContext> {
    return this.getOwnerSessionContext(input);
  }

  /**
   * Search only the current active OwnerSession's messages (C-027 search,
   * FEAT-003). Deleted, closed, or foreign sessions return 404; another
   * session's messages are never queried.
   */
  async searchCurrentSession(
    input: SearchCurrentSessionInput,
  ): Promise<SessionMessageView[]> {
    const limit = parseBound(input.limit, DEFAULT_RETRIEVAL_SEARCH_LIMIT);
    const session = await this.loadActiveOwnedSession(
      input.accountId,
      input.ownerSessionId,
      undefined,
    );
    const conditions: SQL[] = [
      eq(sessionMessages.ownerSessionId, session.id),
      eq(sessionMessages.senderAccountId, input.accountId),
    ];
    if (input.q !== undefined && input.q.length > 0) {
      conditions.push(
        sql`strpos(lower(${sessionMessages.body}), lower(${input.q})) > 0`,
      );
    }
    const rows = await this.db
      .select()
      .from(sessionMessages)
      .where(and(...conditions))
      .orderBy(asc(sessionMessages.createdAt), asc(sessionMessages.id))
      .limit(limit);
    return rows.map(projectSessionMessage);
  }

  /** Alias matching C-027's session scoped message search wording. */
  async searchOwnerSessionMessages(
    input: SearchCurrentSessionInput,
  ): Promise<SessionMessageView[]> {
    return this.searchCurrentSession(input);
  }
}

export function createRetrievalService(
  dependencies: RetrievalServiceDependencies,
): RetrievalService {
  return new RetrievalService(dependencies);
}
