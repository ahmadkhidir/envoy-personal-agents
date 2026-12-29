import { randomUUID } from "node:crypto";

import { and, asc, desc, eq } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import {
  PostgresAuditLogStore,
  type AuditLogStore,
} from "../audit/index.js";
import { accounts, privacyRequests } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import { emitPrivacyRequestSubmittedEvent } from "./analytics.js";
import {
  CreatePrivacyRequestRequestSchema,
  type CreatePrivacyRequestRequest,
  type PrivacyRequestType,
} from "./contracts.js";
import { buildPrivacyExport, type PrivacyExportEnvelope } from "./export-builder.js";
import { projectPrivacyRequest, type PrivacyRequestView } from "./projections.js";
import {
  PrivacyExportUnavailableError,
  type PrivacyContext,
  type PrivacyDatabase,
} from "./types.js";

export interface PrivacyServiceDependencies {
  readonly db: PrivacyDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly auditStore?: AuditLogStore;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

export interface PrivacyRequestResult {
  readonly request: PrivacyRequestView;
  /** False when an existing open request of the same type was returned (C-016). */
  readonly created: boolean;
}

export interface PrivacyExportDownload {
  readonly payload: PrivacyExportEnvelope;
  readonly fileName: string;
}

/**
 * Owner privacy requests and completed export delivery (C-016, C-017,
 * FEAT-014, NFR-023, NFR-024, NFR-043). Every read and write is scoped to the
 * acting owner's accountId.
 */
export class PrivacyService {
  private readonly db: PrivacyDatabase;
  private readonly analytics: AnalyticsDispatcher;
  /** Private hash-chained audit storage (NFR-019); never part of the export envelope. */
  readonly auditStore: AuditLogStore;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: PrivacyServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.auditStore = dependencies.auditStore ?? new PostgresAuditLogStore(dependencies.db);
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  /** C-016: list every PrivacyRequest owned by the acting owner, newest first. */
  async listPrivacyRequests(accountId: string): Promise<PrivacyRequestView[]> {
    const rows = await this.db
      .select()
      .from(privacyRequests)
      .where(eq(privacyRequests.accountId, accountId))
      .orderBy(desc(privacyRequests.requestedAt), desc(privacyRequests.id));
    return rows.map(projectPrivacyRequest);
  }

  /**
   * C-016: create an open PrivacyRequest or return the existing open request
   * of the same type. A per-owner row lock serializes concurrent submissions
   * so two simultaneous requests cannot both create a duplicate.
   */
  async createPrivacyRequest(
    accountId: string,
    input: CreatePrivacyRequestRequest,
    context: PrivacyContext,
  ): Promise<PrivacyRequestResult> {
    const parsed = CreatePrivacyRequestRequestSchema.safeParse(input);
    if (!parsed.success) {
      throw new HttpError(400, "invalid_request", "Check the request details and try again.");
    }
    const now = this.clock();

    const outcome = await this.db.transaction(async (tx) => {
      await tx
        .select({ id: accounts.id })
        .from(accounts)
        .where(eq(accounts.id, accountId))
        .for("update");

      const [existing] = await tx
        .select()
        .from(privacyRequests)
        .where(
          and(
            eq(privacyRequests.accountId, accountId),
            eq(privacyRequests.requestType, parsed.data.requestType),
            eq(privacyRequests.status, "open"),
          ),
        )
        .orderBy(asc(privacyRequests.requestedAt), asc(privacyRequests.id))
        .limit(1);
      if (existing !== undefined) {
        return { row: existing, created: false };
      }

      const [inserted] = await tx
        .insert(privacyRequests)
        .values({
          id: randomUUID(),
          accountId,
          requestType: parsed.data.requestType,
          status: "open",
          requestedAt: now,
          updatedAt: now,
        })
        .returning();
      if (inserted === undefined) {
        throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
      }
      return { row: inserted, created: true };
    });

    if (outcome.created) {
      await emitPrivacyRequestSubmittedEvent(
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
        outcome.row.id,
        outcome.row.requestType satisfies PrivacyRequestType,
      );
    }

    return { request: projectPrivacyRequest(outcome.row), created: outcome.created };
  }

  /**
   * C-017: deliver the completed export for an owner-scoped export request as
   * the single UTF-8 JSON file envoy-export-<privacyRequestId>.json. Foreign
   * request ids return 404; a request that is not a completed export or whose
   * export cannot be assembled right now returns 409 without mutating status.
   */
  async downloadPrivacyExport(
    accountId: string,
    privacyRequestId: string,
    context?: PrivacyContext,
  ): Promise<PrivacyExportDownload> {
    const [request] = await this.db
      .select()
      .from(privacyRequests)
      .where(
        and(
          eq(privacyRequests.id, privacyRequestId),
          eq(privacyRequests.accountId, accountId),
        ),
      )
      .limit(1);
    if (request === undefined) {
      throw new HttpError(
        404,
        "privacy_request_not_found",
        "The requested resource was not found.",
      );
    }
    if (request.requestType !== "export" || request.status !== "completed") {
      throw new HttpError(
        409,
        "export_not_ready",
        "This export is not ready to download yet. Try again once it is completed.",
      );
    }

    const now = this.clock();
    let payload: PrivacyExportEnvelope;
    try {
      payload = await this.db.transaction((tx) => buildPrivacyExport(tx, accountId, now));
    } catch (error) {
      if (error instanceof PrivacyExportUnavailableError) {
        throw new HttpError(
          409,
          "export_unavailable",
          "The export is temporarily unavailable. Try again shortly.",
        );
      }
      throw error;
    }

    await this.auditStore.append({
      eventType: "privacy_export_download",
      actor: accountId,
      actorKind: "owner",
      accountId,
      privacyRequestId: request.id,
      timestamp: now,
      ...(context?.correlationId === undefined
        ? {}
        : { correlationId: context.correlationId }),
    });

    return {
      payload,
      fileName: `envoy-export-${request.id}.json`,
    };
  }
}

export function createPrivacyService(dependencies: PrivacyServiceDependencies): PrivacyService {
  return new PrivacyService(dependencies);
}
