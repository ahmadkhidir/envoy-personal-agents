import { randomUUID } from "node:crypto";

import { and, asc, desc, eq, gt, notInArray, or, sql, type SQL } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import { queryCurrentLegalDocuments } from "../accounts/legal/legal-service.js";
import {
  accounts,
  legalAcceptances,
  ownerSessions,
  personalAgents,
  proposalDrafts,
  sessionMessages,
} from "../db/schema.js";
import type { OwnerSession, PersonalAgent } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import { emitSessionAnalyticsEvent } from "./analytics.js";
import {
  SessionTurnResultSchema,
  type CreateOwnerSessionRequest,
  type OwnerSessionView,
  type RenameOwnerSessionRequest,
  type SessionMessageView,
  type SessionTurnResult,
  type SubmitOwnerSessionMessageRequest,
} from "./contracts.js";
import {
  DEFAULT_SESSION_MESSAGE_PAGE_SIZE,
  deriveSessionPreview,
  deriveSessionTitle,
  projectOwnerSession,
  projectSessionMessage,
  type SessionMessagePageView,
} from "./projections.js";
import { PostgresProposalDraftStore } from "./proposal-draft-store.js";
import type {
  OwnerSessionTurnInput,
  ProposalDraftStore,
  SessionsDatabase,
  SessionsRequestContext,
  SessionsServiceDependencies,
} from "./types.js";

function notFoundSession(): HttpError {
  return new HttpError(
    404,
    "owner_session_not_found",
    "The requested resource was not found.",
  );
}

function invalidRequest(): HttpError {
  return new HttpError(400, "invalid_request", "Check the request details and try again.");
}

function internalError(): HttpError {
  return new HttpError(500, "internal_error", "Something went wrong. Please try again.");
}

/**
 * Ensure new activity timestamps strictly advance even under a frozen clock
 * so the newest-activity ordering and chronological message pagination stay
 * deterministic.
 */
function nextTimestampAfter(previous: Date | null | undefined, now: Date): Date {
  if (previous === null || previous === undefined) {
    return now;
  }
  return now.getTime() > previous.getTime() ? now : new Date(previous.getTime() + 1);
}

/** Service-level C-027 message query after route parsing (limit is numeric). */
export interface ListOwnerSessionMessagesInput {
  readonly q?: string | undefined;
  readonly cursor?: string | undefined;
  readonly limit?: number | undefined;
}

const MAX_MESSAGE_PAGE_LIMIT = Number.MAX_SAFE_INTEGER - 1;

function encodeMessageCursor(createdAt: Date, id: string): string {
  return Buffer.from(
    JSON.stringify({ v: 1, createdAt: createdAt.toISOString(), id }),
    "utf8",
  ).toString("base64url");
}

function parseMessageCursor(cursor: string): {
  readonly createdAt: Date;
  readonly id: string;
} | null {
  if (!/^[A-Za-z0-9_-]+$/.test(cursor)) {
    return null;
  }
  try {
    const raw = JSON.parse(
      Buffer.from(cursor, "base64url").toString("utf8"),
    ) as unknown;
    if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
      return null;
    }
    const record = raw as Record<string, unknown>;
    if (
      record["v"] !== 1 ||
      typeof record["createdAt"] !== "string" ||
      typeof record["id"] !== "string" ||
      record["id"].length === 0
    ) {
      return null;
    }
    const createdAt = new Date(record["createdAt"]);
    if (
      Number.isNaN(createdAt.getTime()) ||
      createdAt.toISOString() !== record["createdAt"]
    ) {
      return null;
    }
    return { createdAt, id: record["id"] };
  } catch {
    return null;
  }
}

/**
 * Owner sessions domain service (FEAT-003, C-025–C-027, NFR-030, NFR-046).
 *
 * Every read and write is scoped to the authenticated owner's accountId.
 * Sessions are soft-deleted to status deleted with deletedAt so source links
 * survive while list, search, and retrieval exclude them. Proposal drafts are
 * ephemeral private rows deleted on session close/delete and pruned at expiry.
 */
export class SessionsService {
  private readonly db: SessionsDatabase;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  private readonly clock: () => Date;
  private readonly turnProcessor: SessionsServiceDependencies["turnProcessor"];
  readonly proposalDraftStore: ProposalDraftStore;

  constructor(dependencies: SessionsServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
    this.turnProcessor = dependencies.turnProcessor;
    this.proposalDraftStore =
      dependencies.proposalDraftStore ??
      new PostgresProposalDraftStore(this.db, { clock: this.clock });
  }

  /**
   * C-011-style agent gate for FEAT-003: active owner account, current legal
   * acceptances, and an active PersonalAgent are required before starting a
   * session or submitting a turn (C-025 POST, C-027 POST, FEAT-001, FEAT-012).
   */
  private async authorizeOwnerAgent(
    accountId: string,
    now: Date,
  ): Promise<PersonalAgent> {
    const [account] = await this.db
      .select({ id: accounts.id, status: accounts.status })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (account === undefined || account.status !== "active") {
      throw new HttpError(
        403,
        "account_inactive",
        "This account cannot direct its personal agent right now.",
      );
    }

    const [currentDocuments, acceptances] = await Promise.all([
      queryCurrentLegalDocuments(this.db, now),
      this.db
        .select({
          documentType: legalAcceptances.documentType,
          documentVersion: legalAcceptances.documentVersion,
        })
        .from(legalAcceptances)
        .where(eq(legalAcceptances.accountId, accountId)),
    ]);
    const acceptedVersions = new Set(
      acceptances.map(
        (acceptance) => `${acceptance.documentType}:${acceptance.documentVersion}`,
      ),
    );
    if (
      currentDocuments.some(
        (document) =>
          !acceptedVersions.has(`${document.documentType}:${document.version}`),
      )
    ) {
      throw new HttpError(
        403,
        "legal_gate_required",
        "Accept the current legal documents before continuing.",
      );
    }

    const [agent] = await this.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, accountId))
      .limit(1);
    if (agent === undefined || agent.status !== "active") {
      throw new HttpError(
        403,
        "agent_unavailable",
        "Your personal agent is not available right now.",
      );
    }
    return agent;
  }

  private async loadOwnerSession(
    accountId: string,
    ownerSessionId: string,
  ): Promise<OwnerSession | undefined> {
    const [session] = await this.db
      .select()
      .from(ownerSessions)
      .where(
        and(
          eq(ownerSessions.id, ownerSessionId),
          eq(ownerSessions.accountId, accountId),
        ),
      )
      .limit(1);
    return session;
  }

  /** C-025 GET: resumable owner sessions, newest activity first. */
  async listOwnerSessions(accountId: string): Promise<OwnerSessionView[]> {
    const rows = await this.db
      .select()
      .from(ownerSessions)
      .where(
        and(
          eq(ownerSessions.accountId, accountId),
          sql`${ownerSessions.status} <> 'deleted'`,
        ),
      )
      .orderBy(desc(ownerSessions.updatedAt), desc(ownerSessions.id));
    return rows.map(projectOwnerSession);
  }

  /** C-025 POST: start a fresh active OwnerSession for the owner's agent. */
  async startOwnerSession(
    accountId: string,
    input: CreateOwnerSessionRequest,
    context: SessionsRequestContext,
  ): Promise<OwnerSessionView> {
    if (input.title !== undefined && input.title.length > 100) {
      throw invalidRequest();
    }
    const now = this.clock();
    const agent = await this.authorizeOwnerAgent(accountId, now);
    const title = (input.title ?? "").trim();
    if (title.length > 100) {
      throw invalidRequest();
    }

    const [created] = await this.db
      .insert(ownerSessions)
      .values({
        id: randomUUID(),
        accountId,
        personalAgentId: agent.id,
        title,
        previewText: "",
        status: "active",
        deletedAt: null,
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    if (created === undefined) {
      throw internalError();
    }

    await emitSessionAnalyticsEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId,
        occurredAt: now,
        ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
        ...(context.platform === undefined ? {} : { platform: context.platform }),
        ...(context.locale === undefined ? {} : { locale: context.locale }),
      },
      "owner_session_started",
      created.id,
    );
    return projectOwnerSession(created);
  }

  /** C-026 GET: return one owner-scoped session, including soft-deleted state. */
  async getOwnerSession(
    accountId: string,
    ownerSessionId: string,
  ): Promise<OwnerSessionView> {
    const session = await this.loadOwnerSession(accountId, ownerSessionId);
    if (session === undefined) {
      throw notFoundSession();
    }
    return projectOwnerSession(session);
  }

  /** C-026 PATCH: save a non-empty title; empty/cleared titles leave it unchanged. */
  async renameOwnerSession(
    accountId: string,
    ownerSessionId: string,
    input: RenameOwnerSessionRequest,
  ): Promise<OwnerSessionView> {
    if (input.title.length > 100) {
      throw invalidRequest();
    }
    const trimmed = input.title.trim();
    if (trimmed.length === 0) {
      throw new HttpError(
        422,
        "required_value_missing",
        "Enter a session title.",
      );
    }
    const now = this.clock();
    const existing = await this.loadOwnerSession(accountId, ownerSessionId);
    if (existing === undefined || existing.status === "deleted") {
      throw notFoundSession();
    }
    const [updated] = await this.db
      .update(ownerSessions)
      .set({
        title: trimmed,
        updatedAt: nextTimestampAfter(existing.updatedAt, now),
      })
      .where(
        and(
          eq(ownerSessions.id, ownerSessionId),
          eq(ownerSessions.accountId, accountId),
          sql`${ownerSessions.status} <> 'deleted'`,
        ),
      )
      .returning();
    if (updated === undefined) {
      throw notFoundSession();
    }
    return projectOwnerSession(updated);
  }

  /**
   * C-026 DELETE: soft-delete the session (status deleted, deletedAt set),
   * hide it from list/search/retrieval, and delete its private proposal drafts
   * immediately (FEAT-003, NFR-030, NFR-046).
   */
  async deleteOwnerSession(
    accountId: string,
    ownerSessionId: string,
  ): Promise<OwnerSessionView> {
    const now = this.clock();
    const result = await this.db.transaction(async (tx) => {
      const [existing] = await tx
        .select()
        .from(ownerSessions)
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
          ),
        )
        .limit(1);
      if (existing === undefined) {
        throw notFoundSession();
      }
      if (existing.status === "deleted") {
        await tx
          .delete(proposalDrafts)
          .where(eq(proposalDrafts.ownerSessionId, ownerSessionId));
        return existing;
      }
      const [updated] = await tx
        .update(ownerSessions)
        .set({
          status: "deleted",
          deletedAt: now,
          updatedAt: nextTimestampAfter(existing.updatedAt, now),
        })
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
            sql`${ownerSessions.status} <> 'deleted'`,
          ),
        )
        .returning();
      if (updated === undefined) {
        const [raced] = await tx
          .select()
          .from(ownerSessions)
          .where(
            and(
              eq(ownerSessions.id, ownerSessionId),
              eq(ownerSessions.accountId, accountId),
            ),
          )
          .limit(1);
        if (raced === undefined) {
          throw notFoundSession();
        }
        await tx
          .delete(proposalDrafts)
          .where(eq(proposalDrafts.ownerSessionId, ownerSessionId));
        return raced;
      }
      await tx
        .delete(proposalDrafts)
        .where(eq(proposalDrafts.ownerSessionId, ownerSessionId));
      return updated;
    });
    return projectOwnerSession(result);
  }

  /**
   * Close a session for later orchestration paths and delete its proposal
   * drafts immediately (FEAT-003, NFR-046). No C-025–C-027 endpoint exposes
   * close; the method exists for the Agent Orchestrator and worker.
   */
  async closeOwnerSession(
    accountId: string,
    ownerSessionId: string,
  ): Promise<OwnerSessionView> {
    const now = this.clock();
    const result = await this.db.transaction(async (tx) => {
      const [existing] = await tx
        .select()
        .from(ownerSessions)
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
          ),
        )
        .limit(1);
      if (existing === undefined || existing.status === "deleted") {
        throw notFoundSession();
      }
      await tx
        .delete(proposalDrafts)
        .where(eq(proposalDrafts.ownerSessionId, ownerSessionId));
      if (existing.status === "closed") {
        return existing;
      }
      const [updated] = await tx
        .update(ownerSessions)
        .set({
          status: "closed",
          updatedAt: nextTimestampAfter(existing.updatedAt, now),
        })
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
            eq(ownerSessions.status, "active"),
          ),
        )
        .returning();
      if (updated === undefined) {
        const [raced] = await tx
          .select()
          .from(ownerSessions)
          .where(
            and(
              eq(ownerSessions.id, ownerSessionId),
              eq(ownerSessions.accountId, accountId),
            ),
          )
          .limit(1);
        if (raced === undefined) {
          throw notFoundSession();
        }
        return raced;
      }
      return updated;
    });
    return projectOwnerSession(result);
  }

  /**
   * C-027 GET: chronological session messages with cursor pagination and
   * current-session-only search. Deleted or foreign sessions are not found.
   */
  async listOwnerSessionMessages(
    accountId: string,
    ownerSessionId: string,
    query: ListOwnerSessionMessagesInput = {},
  ): Promise<SessionMessagePageView> {
    const { q, cursor, limit: requestedLimit } = query;
    const limit = requestedLimit ?? DEFAULT_SESSION_MESSAGE_PAGE_SIZE;
    if (
      !Number.isInteger(limit) ||
      limit < 1 ||
      limit > MAX_MESSAGE_PAGE_LIMIT ||
      (q !== undefined && typeof q !== "string") ||
      (cursor !== undefined && (typeof cursor !== "string" || cursor.length === 0))
    ) {
      throw invalidRequest();
    }

    const session = await this.loadOwnerSession(accountId, ownerSessionId);
    if (session === undefined || session.status === "deleted") {
      throw notFoundSession();
    }

    let parsedCursor: { readonly createdAt: Date; readonly id: string } | undefined;
    if (cursor !== undefined) {
      const decoded = parseMessageCursor(cursor);
      if (decoded === null) {
        throw invalidRequest();
      }
      parsedCursor = decoded;
    }

    const conditions: SQL[] = [eq(sessionMessages.ownerSessionId, ownerSessionId)];
    if (q !== undefined && q.length > 0) {
      conditions.push(
        sql`strpos(lower(${sessionMessages.body}), lower(${q})) > 0`,
      );
    }
    if (parsedCursor !== undefined) {
      const afterCursor = or(
        gt(sessionMessages.createdAt, parsedCursor.createdAt),
        and(
          eq(sessionMessages.createdAt, parsedCursor.createdAt),
          gt(sessionMessages.id, parsedCursor.id),
        ),
      );
      if (afterCursor !== undefined) {
        conditions.push(afterCursor);
      }
    }

    const rows = await this.db
      .select()
      .from(sessionMessages)
      .where(and(...conditions))
      .orderBy(asc(sessionMessages.createdAt), asc(sessionMessages.id))
      .limit(limit + 1);
    const pageRows = rows.slice(0, limit);
    const page: { items: SessionMessageView[]; nextCursor?: string } = {
      items: pageRows.map(projectSessionMessage),
    };
    if (rows.length > limit && pageRows.length > 0) {
      const last = pageRows[pageRows.length - 1];
      if (last !== undefined) {
        page.nextCursor = encodeMessageCursor(last.createdAt, last.id);
      }
    }
    return page;
  }

  /**
   * Persist the owner SessionMessage and restore the prior session state if
   * the delegated turn processor refuses, so a failed request leaves no
   * message, title change, preview change, or proposal draft behind.
   */
  private async rollbackOwnerTurn(
    accountId: string,
    previous: OwnerSession,
    ownerMessageId: string,
    updatedAt: Date,
    preexistingDraftIds: readonly string[],
  ): Promise<void> {
    await this.db.transaction(async (tx) => {
      await tx
        .delete(sessionMessages)
        .where(
          and(
            eq(sessionMessages.id, ownerMessageId),
            eq(sessionMessages.ownerSessionId, previous.id),
          ),
        );
      await tx
        .update(ownerSessions)
        .set({
          title: previous.title,
          previewText: previous.previewText,
          updatedAt: previous.updatedAt,
        })
        .where(
          and(
            eq(ownerSessions.id, previous.id),
            eq(ownerSessions.accountId, accountId),
            eq(ownerSessions.updatedAt, updatedAt),
          ),
        );
      // A failed turn must not leave proposal drafts behind, while drafts
      // created by earlier successful turns stay available until acted on.
      const draftCondition =
        preexistingDraftIds.length === 0
          ? eq(proposalDrafts.ownerSessionId, previous.id)
          : and(
              eq(proposalDrafts.ownerSessionId, previous.id),
              notInArray(proposalDrafts.id, [...preexistingDraftIds]),
            );
      await tx.delete(proposalDrafts).where(draftCondition);
    });
  }

  /**
   * C-027 POST: create the owner SessionMessage, default the session title
   * from the first owner message and preview from the latest message, delegate
   * turn processing through OwnerSessionTurnProcessor, and emit EVT-005.
   * Refusals propagate without leaving proposals behind.
   */
  async submitOwnerSessionMessage(
    accountId: string,
    ownerSessionId: string,
    input: SubmitOwnerSessionMessageRequest,
    context: SessionsRequestContext,
  ): Promise<SessionTurnResult> {
    if (input.body.length > 10000) {
      throw invalidRequest();
    }
    if (input.body.trim().length === 0) {
      throw invalidRequest();
    }

    const session = await this.loadOwnerSession(accountId, ownerSessionId);
    if (session === undefined || session.status !== "active") {
      throw notFoundSession();
    }

    const now = this.clock();
    await this.authorizeOwnerAgent(accountId, now);

    const persisted = await this.db.transaction(async (tx) => {
      const [latestMessage] = await tx
        .select({ createdAt: sessionMessages.createdAt })
        .from(sessionMessages)
        .where(eq(sessionMessages.ownerSessionId, ownerSessionId))
        .orderBy(desc(sessionMessages.createdAt), desc(sessionMessages.id))
        .limit(1);

      const messageCreatedAt = nextTimestampAfter(latestMessage?.createdAt, now);
      const [inserted] = await tx
        .insert(sessionMessages)
        .values({
          id: randomUUID(),
          ownerSessionId,
          senderKind: "owner",
          senderAccountId: accountId,
          senderPersonalAgentId: null,
          body: input.body,
          createdAt: messageCreatedAt,
        })
        .returning();
      if (inserted === undefined) {
        throw internalError();
      }

      const title =
        session.title.trim().length === 0
          ? deriveSessionTitle(input.body)
          : session.title;
      const previewText = deriveSessionPreview(input.body);
      const updatedAt = nextTimestampAfter(session.updatedAt, messageCreatedAt);
      const [updatedSession] = await tx
        .update(ownerSessions)
        .set({ title, previewText, updatedAt })
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
            eq(ownerSessions.status, "active"),
          ),
        )
        .returning();
      if (updatedSession === undefined) {
        throw notFoundSession();
      }
      return { inserted, updatedSession };
    });

    const existingDrafts = await this.db
      .select({ id: proposalDrafts.id })
      .from(proposalDrafts)
      .where(eq(proposalDrafts.ownerSessionId, ownerSessionId));
    const preexistingDraftIds = existingDrafts.map((draft) => draft.id);

    const ownerMessageView = projectSessionMessage(persisted.inserted);
    const turnInput: OwnerSessionTurnInput = {
      accountId,
      ownerSessionId,
      personalAgentId: session.personalAgentId,
      ownerMessage: ownerMessageView,
      correlationId: context.correlationId,
      now,
      ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
      ...(context.platform === undefined ? {} : { platform: context.platform }),
      ...(context.locale === undefined ? {} : { locale: context.locale }),
    };

    let turnResult: SessionTurnResult;
    try {
      const rawResult = await this.turnProcessor.process(turnInput);
      const parsedResult = SessionTurnResultSchema.safeParse(rawResult);
      if (!parsedResult.success) {
        throw internalError();
      }
      turnResult = parsedResult.data;
    } catch (error) {
      await this.rollbackOwnerTurn(
        accountId,
        session,
        persisted.inserted.id,
        persisted.updatedSession.updatedAt,
        preexistingDraftIds,
      );
      if (error instanceof HttpError) {
        throw error;
      }
      throw internalError();
    }

    if (turnResult.agentMessage !== undefined) {
      const agentCreatedAt = new Date(turnResult.agentMessage.createdAt);
      const agentTime = Number.isNaN(agentCreatedAt.getTime()) ? now : agentCreatedAt;
      const previewUpdatedAt = nextTimestampAfter(
        persisted.updatedSession.updatedAt,
        agentTime,
      );
      await this.db
        .update(ownerSessions)
        .set({
          previewText: deriveSessionPreview(turnResult.agentMessage.body),
          updatedAt: previewUpdatedAt,
        })
        .where(
          and(
            eq(ownerSessions.id, ownerSessionId),
            eq(ownerSessions.accountId, accountId),
            eq(ownerSessions.status, "active"),
          ),
        );
    }

    await emitSessionAnalyticsEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId,
        occurredAt: now,
        ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
        ...(context.platform === undefined ? {} : { platform: context.platform }),
        ...(context.locale === undefined ? {} : { locale: context.locale }),
      },
      "owner_session_message_sent",
      ownerSessionId,
    );

    return {
      ...turnResult,
      ownerMessage: ownerMessageView,
    };
  }
}

export function createSessionsService(
  dependencies: SessionsServiceDependencies,
): SessionsService {
  return new SessionsService(dependencies);
}
