import { randomUUID } from "node:crypto";

import { and, asc, desc, eq, inArray, isNull, or, type SQL } from "drizzle-orm";
import type { ZodType } from "zod";

import {
  accounts,
  actionLogEntries,
  friendGroupMembers,
  friendGroups,
  friendships,
  personalAgents,
  safetyReports,
  threadMessages,
  threadParticipants,
} from "../db/schema.js";
import type { SafetyReport } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import type { NotificationService } from "../notifications/notification-service.js";
import type { NotificationView } from "../notifications/projections.js";
import {
  CreateSafetyReportRequestSchema,
  SafetyReportStatusSchema,
  type CreateSafetyReportRequest,
  type SafetyReportStatus,
} from "./contracts.js";
import { projectSafetyReport, type SafetyReportView } from "./projections.js";
import type { SafetyCaseUpdateContext, SafetyDatabase } from "./types.js";

export interface SafetyServiceDependencies {
  readonly db: SafetyDatabase;
  readonly notificationService: NotificationService;
  readonly clock?: () => Date;
}

interface SafetyCaseUpdateOutcome {
  readonly report: SafetyReport;
  readonly notifications: readonly NotificationView[];
}

function parseInput<T>(schema: ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return result.data;
}

function notFoundTarget(): HttpError {
  return new HttpError(
    404,
    "report_target_not_found",
    "The requested resource was not found.",
  );
}

function notFoundReport(): HttpError {
  return new HttpError(
    404,
    "safety_report_not_found",
    "The requested resource was not found.",
  );
}

function invalidTargets(): HttpError {
  return new HttpError(
    422,
    "invalid_report_target",
    "The report details do not match the selected record. Check them and try again.",
  );
}

function internalError(): HttpError {
  return new HttpError(500, "internal_error", "Something went wrong. Please try again.");
}

function hasAnyTarget(input: CreateSafetyReportRequest): boolean {
  return (
    input.reportedAccountId !== undefined ||
    input.reportedFriendshipId !== undefined ||
    input.reportedPersonalAgentId !== undefined ||
    input.reportedFriendThreadId !== undefined ||
    input.reportedThreadMessageId !== undefined ||
    input.reportedActionLogEntryId !== undefined
  );
}

function summaryForStatus(status: SafetyReportStatus): string {
  switch (status) {
    case "actioned":
      return "Your safety report was reviewed and actioned.";
    case "dismissed":
      return "Your safety report was reviewed and dismissed.";
    case "open":
      return "Your safety report was reopened for review.";
  }
}

function sourceConditionForReport(report: SafetyReport): SQL {
  const conditions: SQL[] = [
    report.reportedAccountId === null
      ? isNull(safetyReports.reportedAccountId)
      : eq(safetyReports.reportedAccountId, report.reportedAccountId),
    report.reportedFriendshipId === null
      ? isNull(safetyReports.reportedFriendshipId)
      : eq(safetyReports.reportedFriendshipId, report.reportedFriendshipId),
    report.reportedPersonalAgentId === null
      ? isNull(safetyReports.reportedPersonalAgentId)
      : eq(safetyReports.reportedPersonalAgentId, report.reportedPersonalAgentId),
    report.reportedFriendThreadId === null
      ? isNull(safetyReports.reportedFriendThreadId)
      : eq(safetyReports.reportedFriendThreadId, report.reportedFriendThreadId),
    report.reportedThreadMessageId === null
      ? isNull(safetyReports.reportedThreadMessageId)
      : eq(safetyReports.reportedThreadMessageId, report.reportedThreadMessageId),
    report.reportedActionLogEntryId === null
      ? isNull(safetyReports.reportedActionLogEntryId)
      : eq(safetyReports.reportedActionLogEntryId, report.reportedActionLogEntryId),
  ];
  const condition = and(...conditions);
  if (condition === undefined) {
    throw internalError();
  }
  return condition;
}

/**
 * Safety reports domain service (FEAT-011, schema.md SafetyReport, C-054).
 *
 * Filing is owner-scoped and validates every supplied target against the
 * acting owner's own visible records without reading unrelated owner
 * sessions. History is visible only to the reporter. Reports against the same
 * source form one handling case represented by their shared target references,
 * so a duplicate report attaches to the same case instead of creating another.
 */
export class SafetyService {
  private readonly db: SafetyDatabase;
  private readonly notificationService: NotificationService;
  private readonly clock: () => Date;

  constructor(dependencies: SafetyServiceDependencies) {
    this.db = dependencies.db;
    this.notificationService = dependencies.notificationService;
    this.clock = dependencies.clock ?? (() => new Date());
  }

  private async isAccountVisible(
    db: SafetyDatabase,
    reporterAccountId: string,
    targetAccountId: string,
  ): Promise<boolean> {
    if (targetAccountId === reporterAccountId) {
      return true;
    }

    const [sharedFriendship] = await db
      .select({ id: friendships.id })
      .from(friendships)
      .where(
        or(
          and(
            eq(friendships.accountAId, reporterAccountId),
            eq(friendships.accountBId, targetAccountId),
          ),
          and(
            eq(friendships.accountBId, reporterAccountId),
            eq(friendships.accountAId, targetAccountId),
          ),
        ),
      )
      .limit(1);
    if (sharedFriendship !== undefined) {
      return true;
    }

    const reporterThreads = await db
      .select({ friendThreadId: threadParticipants.friendThreadId })
      .from(threadParticipants)
      .where(eq(threadParticipants.accountId, reporterAccountId));
    if (reporterThreads.length > 0) {
      const [sharedThread] = await db
        .select({ id: threadParticipants.id })
        .from(threadParticipants)
        .where(
          and(
            eq(threadParticipants.accountId, targetAccountId),
            inArray(
              threadParticipants.friendThreadId,
              reporterThreads.map((row) => row.friendThreadId),
            ),
          ),
        )
        .limit(1);
      if (sharedThread !== undefined) {
        return true;
      }
    }

    const ownerGroups = await db
      .select({ id: friendGroups.id })
      .from(friendGroups)
      .where(eq(friendGroups.ownerAccountId, reporterAccountId));
    if (ownerGroups.length > 0) {
      const [member] = await db
        .select({ id: friendGroupMembers.id })
        .from(friendGroupMembers)
        .where(
          and(
            eq(friendGroupMembers.memberAccountId, targetAccountId),
            inArray(
              friendGroupMembers.friendGroupId,
              ownerGroups.map((row) => row.id),
            ),
          ),
        )
        .limit(1);
      if (member !== undefined) {
        return true;
      }
    }

    return false;
  }

  /**
   * Validate every supplied reference exists and is visible to the acting
   * owner, returning the resolved rows needed for cross-reference checks.
   * Foreign and unknown targets share one 404 so existence is not disclosed.
   */
  private async validateTargets(
    db: SafetyDatabase,
    reporterAccountId: string,
    input: CreateSafetyReportRequest,
  ): Promise<void> {
    if (!hasAnyTarget(input)) {
      throw new HttpError(
        422,
        "report_target_required",
        "Choose a message, thread, connection, action, account, or personal agent to report.",
      );
    }

    if (input.reportedAccountId !== undefined) {
      const [account] = await db
        .select({ id: accounts.id })
        .from(accounts)
        .where(eq(accounts.id, input.reportedAccountId))
        .limit(1);
      if (
        account === undefined ||
        !(await this.isAccountVisible(db, reporterAccountId, account.id))
      ) {
        throw notFoundTarget();
      }
    }

    let friendship: typeof friendships.$inferSelect | undefined;
    if (input.reportedFriendshipId !== undefined) {
      const [row] = await db
        .select()
        .from(friendships)
        .where(eq(friendships.id, input.reportedFriendshipId))
        .limit(1);
      if (
        row === undefined ||
        (row.accountAId !== reporterAccountId && row.accountBId !== reporterAccountId)
      ) {
        throw notFoundTarget();
      }
      friendship = row;
    }

    let personalAgent: typeof personalAgents.$inferSelect | undefined;
    if (input.reportedPersonalAgentId !== undefined) {
      const [row] = await db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.id, input.reportedPersonalAgentId))
        .limit(1);
      if (
        row === undefined ||
        !(await this.isAccountVisible(db, reporterAccountId, row.accountId))
      ) {
        throw notFoundTarget();
      }
      personalAgent = row;
    }

    if (input.reportedFriendThreadId !== undefined) {
      const [participant] = await db
        .select({ id: threadParticipants.id })
        .from(threadParticipants)
        .where(
          and(
            eq(threadParticipants.friendThreadId, input.reportedFriendThreadId),
            eq(threadParticipants.accountId, reporterAccountId),
          ),
        )
        .limit(1);
      if (participant === undefined) {
        throw notFoundTarget();
      }
    }

    let threadMessage: typeof threadMessages.$inferSelect | undefined;
    if (input.reportedThreadMessageId !== undefined) {
      const [message] = await db
        .select()
        .from(threadMessages)
        .where(eq(threadMessages.id, input.reportedThreadMessageId))
        .limit(1);
      if (message === undefined) {
        throw notFoundTarget();
      }
      const [participant] = await db
        .select({ confirmedAt: threadParticipants.confirmedAt })
        .from(threadParticipants)
        .where(
          and(
            eq(threadParticipants.friendThreadId, message.friendThreadId),
            eq(threadParticipants.accountId, reporterAccountId),
          ),
        )
        .limit(1);
      if (
        participant === undefined ||
        participant.confirmedAt === null ||
        message.createdAt.getTime() < participant.confirmedAt.getTime()
      ) {
        throw notFoundTarget();
      }
      threadMessage = message;
    }

    if (input.reportedActionLogEntryId !== undefined) {
      const [entry] = await db
        .select({ id: actionLogEntries.id })
        .from(actionLogEntries)
        .where(
          and(
            eq(actionLogEntries.id, input.reportedActionLogEntryId),
            eq(actionLogEntries.accountId, reporterAccountId),
          ),
        )
        .limit(1);
      if (entry === undefined) {
        throw notFoundTarget();
      }
    }

    if (
      input.reportedAccountId !== undefined &&
      friendship !== undefined &&
      friendship.accountAId !== input.reportedAccountId &&
      friendship.accountBId !== input.reportedAccountId
    ) {
      throw invalidTargets();
    }
    if (
      input.reportedAccountId !== undefined &&
      personalAgent !== undefined &&
      personalAgent.accountId !== input.reportedAccountId
    ) {
      throw invalidTargets();
    }
    if (
      input.reportedFriendThreadId !== undefined &&
      threadMessage !== undefined &&
      threadMessage.friendThreadId !== input.reportedFriendThreadId
    ) {
      throw invalidTargets();
    }
    if (
      input.reportedFriendThreadId !== undefined &&
      personalAgent !== undefined
    ) {
      const [agentParticipant] = await db
        .select({ id: threadParticipants.id })
        .from(threadParticipants)
        .where(
          and(
            eq(threadParticipants.friendThreadId, input.reportedFriendThreadId),
            eq(threadParticipants.personalAgentId, personalAgent.id),
          ),
        )
        .limit(1);
      if (agentParticipant === undefined) {
        throw invalidTargets();
      }
    }
  }

  /**
   * C-054 POST: file an open SafetyReport against visible target records.
   * An absent reasonCode is stored as other; no session or unrelated record
   * content enters the row or response.
   */
  async createSafetyReport(
    accountId: string,
    input: CreateSafetyReportRequest,
  ): Promise<SafetyReportView> {
    const parsed = parseInput(CreateSafetyReportRequestSchema, input);
    const now = this.clock();

    return this.db.transaction(async (tx) => {
      await this.validateTargets(tx, accountId, parsed);
      const [inserted] = await tx
        .insert(safetyReports)
        .values({
          id: randomUUID(),
          reporterAccountId: accountId,
          reportedAccountId: parsed.reportedAccountId ?? null,
          reportedFriendshipId: parsed.reportedFriendshipId ?? null,
          reportedPersonalAgentId: parsed.reportedPersonalAgentId ?? null,
          reportedFriendThreadId: parsed.reportedFriendThreadId ?? null,
          reportedThreadMessageId: parsed.reportedThreadMessageId ?? null,
          reportedActionLogEntryId: parsed.reportedActionLogEntryId ?? null,
          reasonCode: parsed.reasonCode ?? "other",
          descriptionText: parsed.descriptionText ?? null,
          status: "open",
          createdAt: now,
          closedAt: null,
        })
        .returning();
      if (inserted === undefined) {
        throw internalError();
      }
      return projectSafetyReport(inserted);
    });
  }

  /** C-054 GET: owner-scoped report history newest first. */
  async listSafetyReports(accountId: string): Promise<readonly SafetyReportView[]> {
    const rows = await this.db
      .select()
      .from(safetyReports)
      .where(eq(safetyReports.reporterAccountId, accountId))
      .orderBy(desc(safetyReports.createdAt), desc(safetyReports.id));
    return rows.map(projectSafetyReport);
  }

  /**
   * Internal handling-case update for the Trust and Safety Handler. Reports
   * that reference the exact same source are one handling case; updating any
   * attached report transitions the whole group coherently and writes one
   * in-app safety Notification per changed report inside the same transaction.
   * Push dispatch happens only after that transaction commits.
   */
  async updateHandlingCaseStatus(
    safetyReportId: string,
    statusInput: SafetyReportStatus,
    context: SafetyCaseUpdateContext = {},
  ): Promise<SafetyReportView> {
    const status = parseInput(SafetyReportStatusSchema, statusInput);
    const now = this.clock();

    const outcome = await this.db.transaction(
      async (tx): Promise<SafetyCaseUpdateOutcome> => {
        const [target] = await tx
          .select()
          .from(safetyReports)
          .where(eq(safetyReports.id, safetyReportId))
          .limit(1)
          .for("update");
        if (target === undefined) {
          throw notFoundReport();
        }

        const sourceCondition = sourceConditionForReport(target);
        const attached = await tx
          .select()
          .from(safetyReports)
          .where(sourceCondition)
          .orderBy(asc(safetyReports.createdAt), asc(safetyReports.id))
          .for("update");
        const changed = attached.filter((row) => row.status !== status);
        if (changed.length === 0) {
          return { report: target, notifications: [] };
        }

        const existingClosedAt =
          attached.find((row) => row.closedAt !== null)?.closedAt ?? null;
        const closedAt = status === "open" ? null : (existingClosedAt ?? now);
        const updated = await tx
          .update(safetyReports)
          .set({ status, closedAt })
          .where(sourceCondition)
          .returning();
        const updatedTarget = updated.find((row) => row.id === target.id);
        if (updatedTarget === undefined) {
          throw internalError();
        }

        const closedKey = closedAt === null ? "open" : String(closedAt.getTime());
        const notifications: NotificationView[] = [];
        for (const row of changed) {
          const written = await this.notificationService.writeNotification(
            {
              accountId: row.reporterAccountId,
              sourceEventId: `safety-report:${row.id}:${status}:${closedKey}`,
              kind: "safety",
              summary: summaryForStatus(status),
              safetyReportId: row.id,
            },
            { db: tx },
          );
          if (written.created) {
            notifications.push(written.notification);
          }
        }

        return { report: updatedTarget, notifications };
      },
    );

    const pushContext =
      context.correlationId === undefined
        ? {}
        : { correlationId: context.correlationId };
    for (const notification of outcome.notifications) {
      await this.notificationService.dispatchNotificationPush(notification, pushContext);
    }
    return projectSafetyReport(outcome.report);
  }

  /** Singular alias matching the report-level transition vocabulary. */
  async updateSafetyReportStatus(
    safetyReportId: string,
    status: SafetyReportStatus,
    context: SafetyCaseUpdateContext = {},
  ): Promise<SafetyReportView> {
    return this.updateHandlingCaseStatus(safetyReportId, status, context);
  }
}

export function createSafetyService(
  dependencies: SafetyServiceDependencies,
): SafetyService {
  return new SafetyService(dependencies);
}
