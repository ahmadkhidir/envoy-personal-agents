import { randomUUID } from "node:crypto";

import { desc, eq } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import { legalAcceptances, legalDocuments } from "../../db/schema.js";
import type { LegalAcceptance, LegalDocument } from "../../db/schema.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import {
  emitAccountAnalyticsEvent,
  type AccountAnalyticsContext,
} from "../auth/analytics.js";
import {
  LEGAL_DOCUMENT_TYPE_ORDER,
  projectLegalAcceptance,
  projectLegalDocument,
  type LegalAcceptanceStatusView,
  type LegalAcceptanceView,
  type LegalDocumentView,
} from "../auth/projections.js";
import type { AccountsDatabase } from "../auth/types.js";

export type LegalDocumentType = LegalDocument["documentType"];

export interface SignupLegalAcceptanceInput {
  readonly documentType: LegalDocumentType;
  readonly documentVersion: string;
}

export type LegalSignupValidationReason =
  | "legal_documents_unavailable"
  | "required_acceptance_missing"
  | "document_version_mismatch";

/** Sign-up legal acceptance validation failure mapped to 422 by C-002. */
export class LegalSignupValidationError extends Error {
  readonly reason: LegalSignupValidationReason;

  constructor(reason: LegalSignupValidationReason) {
    super(
      reason === "document_version_mismatch"
        ? "Accept the current published legal document versions."
        : reason === "required_acceptance_missing"
          ? "Accept the Terms, Privacy Policy, and AI disclosure before continuing."
          : "The published legal documents are unavailable.",
    );
    this.name = "LegalSignupValidationError";
    this.reason = reason;
  }
}

export interface AcceptLegalDocumentContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

export interface LegalServiceDependencies {
  readonly db: AccountsDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

function canonicalTypeIndex(type: LegalDocumentType): number {
  const index = LEGAL_DOCUMENT_TYPE_ORDER.indexOf(type);
  return index === -1 ? LEGAL_DOCUMENT_TYPE_ORDER.length : index;
}

function selectCurrentDocuments(
  rows: readonly LegalDocument[],
  now: Date,
  documentType?: LegalDocumentType,
): LegalDocument[] {
  const currentByType = new Map<LegalDocumentType, LegalDocument>();
  for (const row of rows) {
    if (row.effectiveAt.getTime() > now.getTime()) {
      continue;
    }
    if (documentType !== undefined && row.documentType !== documentType) {
      continue;
    }
    const existing = currentByType.get(row.documentType);
    if (existing === undefined) {
      currentByType.set(row.documentType, row);
      continue;
    }
    const rowTime = row.effectiveAt.getTime();
    const existingTime = existing.effectiveAt.getTime();
    if (rowTime > existingTime) {
      currentByType.set(row.documentType, row);
      continue;
    }
    if (rowTime === existingTime && row.createdAt.getTime() > existing.createdAt.getTime()) {
      currentByType.set(row.documentType, row);
    }
  }
  return [...currentByType.values()].sort(
    (left, right) =>
      canonicalTypeIndex(left.documentType) - canonicalTypeIndex(right.documentType),
  );
}

function latestAcceptanceByType(
  rows: readonly LegalAcceptance[],
): Map<LegalDocumentType, LegalAcceptance> {
  const latest = new Map<LegalDocumentType, LegalAcceptance>();
  for (const row of rows) {
    if (!latest.has(row.documentType)) {
      latest.set(row.documentType, row);
    }
  }
  return latest;
}

/**
 * Query the current published legal document versions effective at `now`
 * (schema.md LegalDocument). A current version is the latest effective row
 * per document type.
 */
export async function queryCurrentLegalDocuments(
  executor: AccountsDatabase,
  now: Date,
  documentType?: LegalDocumentType,
): Promise<LegalDocument[]> {
  const rows = await executor.select().from(legalDocuments);
  return selectCurrentDocuments(rows, now, documentType);
}

/**
 * Validate and record the three sign-up LegalAcceptance records inside the
 * account-creation transaction (C-002, FEAT-012). Missing, duplicate, or stale
 * acceptance versions fail the whole transaction so no partial account remains.
 */
export async function recordSignupLegalAcceptances(
  executor: AccountsDatabase,
  accountId: string,
  inputs: readonly SignupLegalAcceptanceInput[],
  now: Date,
): Promise<LegalAcceptance[]> {
  const currentDocs = await queryCurrentLegalDocuments(executor, now);
  const currentByType = new Map<LegalDocumentType, LegalDocument>();
  for (const doc of currentDocs) {
    currentByType.set(doc.documentType, doc);
  }
  for (const type of LEGAL_DOCUMENT_TYPE_ORDER) {
    if (!currentByType.has(type)) {
      throw new LegalSignupValidationError("legal_documents_unavailable");
    }
  }

  const inputByType = new Map<LegalDocumentType, SignupLegalAcceptanceInput>();
  for (const input of inputs) {
    if (inputByType.has(input.documentType)) {
      throw new LegalSignupValidationError("document_version_mismatch");
    }
    inputByType.set(input.documentType, input);
  }
  if (inputByType.size !== LEGAL_DOCUMENT_TYPE_ORDER.length) {
    throw new LegalSignupValidationError("required_acceptance_missing");
  }

  const values = LEGAL_DOCUMENT_TYPE_ORDER.map((type) => {
    const input = inputByType.get(type);
    const current = currentByType.get(type);
    if (input === undefined) {
      throw new LegalSignupValidationError("required_acceptance_missing");
    }
    if (current === undefined) {
      throw new LegalSignupValidationError("legal_documents_unavailable");
    }
    if (input.documentVersion !== current.version) {
      throw new LegalSignupValidationError("document_version_mismatch");
    }
    return {
      id: randomUUID(),
      accountId,
      documentType: type,
      documentVersion: current.version,
      acceptedAt: now,
      createdAt: now,
    };
  });

  const inserted = await executor.insert(legalAcceptances).values(values).returning();
  return inserted.sort(
    (left, right) =>
      canonicalTypeIndex(left.documentType) - canonicalTypeIndex(right.documentType),
  );
}

/**
 * Published legal documents, owner legal acceptance status, and acceptance
 * recording (C-007, C-008, FEAT-014).
 */
export class LegalService {
  private readonly db: AccountsDatabase;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: LegalServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  async listCurrentDocuments(documentType?: LegalDocumentType): Promise<LegalDocumentView[]> {
    const docs = await queryCurrentLegalDocuments(this.db, this.clock(), documentType);
    return docs.map(projectLegalDocument);
  }

  private async latestAcceptances(accountId: string): Promise<LegalAcceptance[]> {
    return this.db
      .select()
      .from(legalAcceptances)
      .where(eq(legalAcceptances.accountId, accountId))
      .orderBy(desc(legalAcceptances.acceptedAt), desc(legalAcceptances.createdAt));
  }

  async getPendingLegalDocuments(accountId: string): Promise<LegalDocumentView[]> {
    const now = this.clock();
    const [currentDocs, acceptances] = await Promise.all([
      queryCurrentLegalDocuments(this.db, now),
      this.latestAcceptances(accountId),
    ]);
    const acceptedVersions = new Set(
      acceptances.map((row) => `${row.documentType}:${row.documentVersion}`),
    );
    return currentDocs
      .filter((doc) => !acceptedVersions.has(`${doc.documentType}:${doc.version}`))
      .map(projectLegalDocument);
  }

  async hasCurrentAcceptances(accountId: string): Promise<boolean> {
    return (await this.getPendingLegalDocuments(accountId)).length === 0;
  }

  async listAcceptanceStatuses(accountId: string): Promise<LegalAcceptanceStatusView[]> {
    const now = this.clock();
    const [currentDocs, acceptances] = await Promise.all([
      queryCurrentLegalDocuments(this.db, now),
      this.latestAcceptances(accountId),
    ]);
    const latest = latestAcceptanceByType(acceptances);
    return LEGAL_DOCUMENT_TYPE_ORDER.map((type) => {
      const current = currentDocs.find((doc) => doc.documentType === type);
      if (current === undefined) {
        throw new Error(`No current published legal document for type ${type}.`);
      }
      const currentAcceptance = acceptances.find(
        (row) => row.documentType === type && row.documentVersion === current.version,
      );
      const accepted = currentAcceptance ?? latest.get(type);
      const status: {
        accepted?: LegalAcceptanceView;
        currentDocument: LegalDocumentView;
        requiresAcceptance: boolean;
      } = {
        currentDocument: projectLegalDocument(current),
        requiresAcceptance: currentAcceptance === undefined,
      };
      if (accepted !== undefined) {
        status.accepted = projectLegalAcceptance(accepted);
      }
      return status;
    });
  }

  /**
   * Record acceptance of the current published version for one document type.
   * A stale version is a 409 conflict so the owner must read the current text
   * (C-008). Emits EVT-022 legal_reacceptance_completed.
   */
  async acceptDocument(
    accountId: string,
    input: { readonly documentType: LegalDocumentType; readonly documentVersion: string },
    context: AcceptLegalDocumentContext,
  ): Promise<LegalAcceptanceView> {
    const now = this.clock();
    const currentDocs = await queryCurrentLegalDocuments(this.db, now, input.documentType);
    const current = currentDocs[0];
    if (current === undefined || current.version !== input.documentVersion) {
      throw new HttpError(
        409,
        "document_version_conflict",
        "The legal document changed. Read and accept the current version.",
      );
    }

    const existing = await this.db
      .select()
      .from(legalAcceptances)
      .where(eq(legalAcceptances.accountId, accountId));
    let acceptance = existing.find(
      (row) =>
        row.documentType === input.documentType &&
        row.documentVersion === input.documentVersion,
    );
    if (acceptance === undefined) {
      const inserted = await this.db
        .insert(legalAcceptances)
        .values({
          id: randomUUID(),
          accountId,
          documentType: input.documentType,
          documentVersion: input.documentVersion,
          acceptedAt: now,
          createdAt: now,
        })
        .onConflictDoNothing({
          target: [
            legalAcceptances.accountId,
            legalAcceptances.documentType,
            legalAcceptances.documentVersion,
          ],
        })
        .returning();
      acceptance = inserted[0];
      if (acceptance === undefined) {
        const rows = await this.db
          .select()
          .from(legalAcceptances)
          .where(eq(legalAcceptances.accountId, accountId));
        acceptance = rows.find(
          (row) =>
            row.documentType === input.documentType &&
            row.documentVersion === input.documentVersion,
        );
      }
    }
    if (acceptance === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }

    const analyticsContext: AccountAnalyticsContext = {
      correlationId: context.correlationId,
      accountId,
      occurredAt: now,
      ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
      ...(context.platform === undefined ? {} : { platform: context.platform }),
      ...(context.locale === undefined ? {} : { locale: context.locale }),
    };
    await emitAccountAnalyticsEvent(
      this.analytics,
      this.logger,
      analyticsContext,
      "legal_reacceptance_completed",
      { accountId, documentType: input.documentType },
    );

    return projectLegalAcceptance(acceptance);
  }
}

export function createLegalService(dependencies: LegalServiceDependencies): LegalService {
  return new LegalService(dependencies);
}
