import { randomUUID } from "node:crypto";

import { and, count, desc, eq, inArray, isNotNull, isNull, ne } from "drizzle-orm";
import type { ZodType } from "zod";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import {
  PostgresAuditLogStore,
  type AuditEventType,
  type AuditLogStore,
} from "../audit/index.js";
import {
  accounts,
  approvalRequests,
  connectedAccounts,
  connectedActions,
  friendThreads,
  ownerSessions,
  personalAgents,
  threadParticipants,
} from "../db/schema.js";
import type { ApprovalRequest, ConnectedAction } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import {
  emitApprovalDecidedEvent,
  type ApprovalDecisionAnalytics,
} from "./analytics.js";
import {
  ApprovalDecisionResultSchema,
  ApprovalListResponseSchema,
  ApprovalRequestSchema,
  ApprovalRequestViewSchema,
  ApprovalStatusSchema,
  CreateApprovalRequestInputSchema,
  DecideApprovalRequestSchema,
  type ApprovalDecisionResult,
  type ApprovalListResponse,
  type ApprovalRequestEntity,
  type ApprovalRequestView,
  type ApprovalStatus,
  type CreateApprovalRequestInput,
  type DecideApprovalRequest,
} from "./contracts.js";
import {
  projectApprovalDecisionResult,
  projectApprovalRequest,
  projectApprovalRequestView,
  projectRequester,
} from "./projections.js";
import type {
  ApprovalRequestContext,
  ApprovalsDatabase,
} from "./types.js";

/**
 * NFR-019 requires a tamper-evident private audit record for approval
 * decisions. `src/audit` currently types its event union around privacy
 * exports only; this local cast records the approval event through the same
 * hash-chained store without editing the shared audit module (out of Own).
 */
const APPROVAL_DECISION_AUDIT_EVENT =
  "approval_decision" as unknown as AuditEventType;

export interface ApprovalsServiceDependencies {
  readonly db: ApprovalsDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly auditStore?: AuditLogStore;
  readonly clock?: () => Date;
}

function parseInput<T>(schema: ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return result.data;
}

function parseOutput<T>(schema: ZodType<T>, value: unknown): T {
  const result = schema.safeParse(value);
  if (!result.success) {
    throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
  }
  return result.data;
}

function notFoundApprovalRequest(): HttpError {
  return new HttpError(
    404,
    "approval_request_not_found",
    "The requested resource was not found.",
  );
}

function conflictAlreadyDecided(): HttpError {
  return new HttpError(
    409,
    "approval_already_decided",
    "This approval request has already been decided.",
  );
}

function internalError(): HttpError {
  return new HttpError(500, "internal_error", "Something went wrong. Please try again.");
}

/**
 * Approvals domain service (FEAT-007, schema.md ApprovalRequest and
 * ConnectedAction, C-045, C-046).
 *
 * Owner-scoped reads and decisions only; a decision records approved or denied
 * with decidedAt and never executes a connected action (FEAT-008 is Phase 4).
 */
export class ApprovalsService {
  private readonly db: ApprovalsDatabase;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  /** Private hash-chained audit storage (NFR-019); never part of API responses. */
  readonly auditStore: AuditLogStore;
  private readonly clock: () => Date;

  constructor(dependencies: ApprovalsServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.auditStore =
      dependencies.auditStore ?? new PostgresAuditLogStore(dependencies.db);
    this.clock = dependencies.clock ?? (() => new Date());
  }

  /**
   * C-045: list the acting owner's approval requests, optionally filtered by
   * status, newest first, plus the total pending count for the app-shell badge.
   */
  async listApprovals(
    accountId: string,
    status?: ApprovalStatus,
  ): Promise<ApprovalListResponse> {
    const parsedStatus =
      status === undefined ? undefined : parseInput(ApprovalStatusSchema, status);
    const conditions =
      parsedStatus === undefined
        ? [eq(approvalRequests.accountId, accountId)]
        : [
            eq(approvalRequests.accountId, accountId),
            eq(approvalRequests.status, parsedStatus),
          ];

    const [rows, pendingRows] = await Promise.all([
      this.db
        .select()
        .from(approvalRequests)
        .where(and(...conditions))
        .orderBy(desc(approvalRequests.createdAt), desc(approvalRequests.id)),
      this.db
        .select({ value: count() })
        .from(approvalRequests)
        .where(
          and(
            eq(approvalRequests.accountId, accountId),
            eq(approvalRequests.status, "pending"),
          ),
        ),
    ]);

    const pendingValue = pendingRows[0]?.value;
    const pendingCount =
      typeof pendingValue === "number" ? pendingValue : Number(pendingValue ?? 0);

    const items = await this.buildViews(this.db, accountId, rows);
    return parseOutput(ApprovalListResponseSchema, { items, pendingCount });
  }

  /**
   * C-046 GET: read one approval request owned by the acting owner. Another
   * owner's record id returns the same 404 as an unknown id.
   */
  async getApproval(
    accountId: string,
    approvalRequestId: string,
  ): Promise<ApprovalRequestView> {
    const [row] = await this.db
      .select()
      .from(approvalRequests)
      .where(
        and(
          eq(approvalRequests.id, approvalRequestId),
          eq(approvalRequests.accountId, accountId),
        ),
      )
      .limit(1);
    if (row === undefined) {
      throw notFoundApprovalRequest();
    }

    const [view] = await this.buildViews(this.db, accountId, [row]);
    if (view === undefined) {
      throw internalError();
    }
    return parseOutput(ApprovalRequestViewSchema, view);
  }

  /**
   * C-046 PATCH: record approve or deny for the exact pending request with
   * decidedAt. Already decided requests return 409 without double-apply; the
   * update is conditional and row-locked so concurrent decisions cannot both
   * win. Approval covers only this exact request; connected execution stays
   * with FEAT-008.
   */
  async decideApproval(
    accountId: string,
    approvalRequestId: string,
    input: DecideApprovalRequest,
    context: ApprovalRequestContext,
  ): Promise<ApprovalDecisionResult> {
    const parsed = parseInput(DecideApprovalRequestSchema, input);
    const targetStatus = parsed.decision === "approve" ? "approved" : "denied";
    const decidedAt = this.clock();

    const updated = await this.db.transaction(async (tx) => {
      const [existing] = await tx
        .select()
        .from(approvalRequests)
        .where(
          and(
            eq(approvalRequests.id, approvalRequestId),
            eq(approvalRequests.accountId, accountId),
          ),
        )
        .limit(1)
        .for("update");
      if (existing === undefined) {
        throw notFoundApprovalRequest();
      }
      if (existing.status !== "pending") {
        throw conflictAlreadyDecided();
      }

      const [decided] = await tx
        .update(approvalRequests)
        .set({ status: targetStatus, decidedAt })
        .where(
          and(
            eq(approvalRequests.id, approvalRequestId),
            eq(approvalRequests.accountId, accountId),
            eq(approvalRequests.status, "pending"),
          ),
        )
        .returning();
      if (decided === undefined) {
        throw conflictAlreadyDecided();
      }
      return decided;
    });

    const auditInput = {
      eventType: APPROVAL_DECISION_AUDIT_EVENT,
      actor: accountId,
      actorKind: "owner" as const,
      accountId,
      timestamp: decidedAt,
      ...(context.correlationId.length > 0
        ? { correlationId: context.correlationId }
        : {}),
    };
    await this.auditStore.append(auditInput);

    const connectedAction = await this.loadLatestConnectedAction(
      this.db,
      accountId,
      approvalRequestId,
    );
    const result = parseOutput(
      ApprovalDecisionResultSchema,
      projectApprovalDecisionResult(updated, connectedAction),
    );

    const analyticsDecision: ApprovalDecisionAnalytics =
      targetStatus === "approved" ? "approved" : "denied";
    await emitApprovalDecidedEvent(
      this.analytics,
      this.logger,
      {
        ...context,
        accountId,
        occurredAt: decidedAt,
      },
      approvalRequestId,
      analyticsDecision,
    );

    return result;
  }

  /**
   * Internal approval creation for future Policy and Approval Engine
   * consumers (FEAT-007); no HTTP creation contract exists. Persists one
   * pending ApprovalRequest transactionally with exact action details,
   * counterparty, optional amount pair, gate reason, and optional source
   * session or friend thread validated against the owning account.
   */
  async createApprovalRequest(
    accountId: string,
    input: CreateApprovalRequestInput,
    _context: { readonly correlationId?: string } = {},
  ): Promise<ApprovalRequestEntity> {
    const parsed = parseInput(CreateApprovalRequestInputSchema, input);
    const createdAt = this.clock();

    const inserted = await this.db.transaction(async (tx) => {
      const [requester] = await tx
        .select({ id: personalAgents.id })
        .from(personalAgents)
        .where(
          and(
            eq(personalAgents.id, parsed.personalAgentId),
            eq(personalAgents.accountId, accountId),
          ),
        )
        .limit(1);
      if (requester === undefined) {
        throw new HttpError(
          404,
          "approval_requester_not_found",
          "The requesting personal agent was not found for this owner.",
        );
      }

      if (parsed.ownerSessionId !== undefined) {
        const [session] = await tx
          .select({ id: ownerSessions.id })
          .from(ownerSessions)
          .where(
            and(
              eq(ownerSessions.id, parsed.ownerSessionId),
              eq(ownerSessions.accountId, accountId),
              ne(ownerSessions.status, "deleted"),
              isNull(ownerSessions.deletedAt),
            ),
          )
          .limit(1);
        if (session === undefined) {
          throw new HttpError(
            404,
            "approval_source_not_found",
            "The originating owner session was not found for this owner.",
          );
        }
      }

      if (parsed.friendThreadId !== undefined) {
        const [thread] = await tx
          .select({ id: friendThreads.id })
          .from(friendThreads)
          .innerJoin(
            threadParticipants,
            eq(threadParticipants.friendThreadId, friendThreads.id),
          )
          .where(
            and(
              eq(friendThreads.id, parsed.friendThreadId),
              eq(threadParticipants.accountId, accountId),
              eq(threadParticipants.joiningStatus, "confirmed"),
              isNotNull(threadParticipants.confirmedAt),
            ),
          )
          .limit(1);
        if (thread === undefined) {
          throw new HttpError(
            404,
            "approval_source_not_found",
            "The originating friend thread was not found for this owner.",
          );
        }
      }

      const [row] = await tx
        .insert(approvalRequests)
        .values({
          id: randomUUID(),
          accountId,
          personalAgentId: parsed.personalAgentId,
          ownerSessionId: parsed.ownerSessionId ?? null,
          friendThreadId: parsed.friendThreadId ?? null,
          actionCategory: parsed.actionCategory,
          actionType: parsed.actionType,
          actionSummary: parsed.actionSummary,
          counterpartyLabel: parsed.counterpartyLabel,
          amountMinor: parsed.amountMinor ?? null,
          amountCurrency: parsed.amountCurrency ?? null,
          approvalReason: parsed.approvalReason ?? null,
          status: "pending",
          decidedAt: null,
          createdAt,
        })
        .returning();
      if (row === undefined) {
        throw internalError();
      }
      return row;
    });

    return parseOutput(ApprovalRequestSchema, projectApprovalRequest(inserted));
  }

  /**
   * Resolve C-045/C-046 projection context for a set of owner-scoped rows:
   * requester labels, whether each linked source remains available to the
   * owner, and the latest owner-scoped ConnectedAction per request.
   */
  private async buildViews(
    db: ApprovalsDatabase,
    accountId: string,
    rows: readonly ApprovalRequest[],
  ): Promise<ApprovalRequestView[]> {
    if (rows.length === 0) {
      return [];
    }

    const requestIds = rows.map((row) => row.id);
    const agentIds = [...new Set(rows.map((row) => row.personalAgentId))];
    const sessionIds = [
      ...new Set(
        rows.flatMap((row) =>
          row.ownerSessionId === null ? [] : [row.ownerSessionId],
        ),
      ),
    ];
    const threadIds = [
      ...new Set(
        rows.flatMap((row) =>
          row.friendThreadId === null ? [] : [row.friendThreadId],
        ),
      ),
    ];

    const [requesterRows, sessionRows, threadRows, actionRows] =
      await Promise.all([
        db
          .select({
            personalAgentId: personalAgents.id,
            accountId: accounts.id,
            ownerDisplayName: accounts.displayName,
          })
          .from(personalAgents)
          .innerJoin(accounts, eq(accounts.id, personalAgents.accountId))
          .where(
            and(
              inArray(personalAgents.id, agentIds),
              eq(personalAgents.accountId, accountId),
            ),
          ),
        sessionIds.length === 0
          ? Promise.resolve([])
          : db
              .select({ id: ownerSessions.id })
              .from(ownerSessions)
              .where(
                and(
                  inArray(ownerSessions.id, sessionIds),
                  eq(ownerSessions.accountId, accountId),
                  ne(ownerSessions.status, "deleted"),
                  isNull(ownerSessions.deletedAt),
                ),
              ),
        threadIds.length === 0
          ? Promise.resolve([])
          : db
              .select({ id: friendThreads.id })
              .from(friendThreads)
              .innerJoin(
                threadParticipants,
                eq(threadParticipants.friendThreadId, friendThreads.id),
              )
              .where(
                and(
                  inArray(friendThreads.id, threadIds),
                  eq(threadParticipants.accountId, accountId),
                  eq(threadParticipants.joiningStatus, "confirmed"),
                  isNotNull(threadParticipants.confirmedAt),
                ),
              ),
        db
          .select({ action: connectedActions })
          .from(connectedActions)
          .innerJoin(
            connectedAccounts,
            eq(connectedAccounts.id, connectedActions.connectedAccountId),
          )
          .where(
            and(
              inArray(connectedActions.approvalRequestId, requestIds),
              eq(connectedAccounts.accountId, accountId),
            ),
          )
          .orderBy(desc(connectedActions.createdAt), desc(connectedActions.id)),
      ]);

    const requesters = new Map(
      requesterRows.map((row) => [row.personalAgentId, row] as const),
    );
    const availableSessions = new Set(sessionRows.map((row) => row.id));
    const availableThreads = new Set(threadRows.map((row) => row.id));
    const latestActions = new Map<string, ConnectedAction>();
    for (const { action } of actionRows) {
      if (
        action.approvalRequestId !== null &&
        !latestActions.has(action.approvalRequestId)
      ) {
        latestActions.set(action.approvalRequestId, action);
      }
    }

    return rows.map((row) => {
      const requesterRow = requesters.get(row.personalAgentId);
      if (requesterRow === undefined) {
        throw internalError();
      }
      const requester = projectRequester(
        requesterRow.personalAgentId,
        requesterRow.accountId,
        requesterRow.ownerDisplayName,
      );

      const hasSource =
        row.ownerSessionId !== null || row.friendThreadId !== null;
      let sourceAvailable = hasSource;
      if (
        row.ownerSessionId !== null &&
        !availableSessions.has(row.ownerSessionId)
      ) {
        sourceAvailable = false;
      }
      if (
        row.friendThreadId !== null &&
        !availableThreads.has(row.friendThreadId)
      ) {
        sourceAvailable = false;
      }

      return projectApprovalRequestView(
        row,
        requester,
        sourceAvailable,
        latestActions.get(row.id),
      );
    });
  }

  private async loadLatestConnectedAction(
    db: ApprovalsDatabase,
    accountId: string,
    approvalRequestId: string,
  ): Promise<ConnectedAction | undefined> {
    const [row] = await db
      .select({ action: connectedActions })
      .from(connectedActions)
      .innerJoin(
        connectedAccounts,
        eq(connectedAccounts.id, connectedActions.connectedAccountId),
      )
      .where(
        and(
          eq(connectedActions.approvalRequestId, approvalRequestId),
          eq(connectedAccounts.accountId, accountId),
        ),
      )
      .orderBy(desc(connectedActions.createdAt), desc(connectedActions.id))
      .limit(1);
    return row?.action;
  }
}

export function createApprovalsService(
  dependencies: ApprovalsServiceDependencies,
): ApprovalsService {
  return new ApprovalsService(dependencies);
}

/** Singular alias matching the ApprovalRequest domain vocabulary. */
export const createApprovalService = createApprovalsService;
export type ApprovalService = ApprovalsService;
