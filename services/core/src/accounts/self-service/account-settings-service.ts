import { and, asc, desc, eq, ne, sql } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import {
  accounts,
  accountSessions,
  deviceRegistrations,
  legalAcceptances,
} from "../../db/schema.js";
import type { Account, AccountSession } from "../../db/schema.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import {
  applyAccountDeletionRetention,
} from "../../privacy/retention.js";
import { queryCurrentLegalDocuments } from "../legal/legal-service.js";
import {
  emitAccountSettingsUpdatedEvent,
  type AccountSettingsAnalyticsContext,
} from "./analytics.js";
import type { UpdateAccountRequest } from "./contracts.js";
import {
  projectAccountSession,
  projectAccountView,
  type AccountSessionView,
  type AccountView,
} from "../auth/projections.js";
import type {
  AuthenticatedOwner,
  AuthArtifactStore,
} from "../auth/types.js";
import type {
  AuthenticationServiceAccountManager,
  EmailChangeCodeStore,
  SelfServiceContext,
  SelfServiceDatabase,
} from "./types.js";
import { AuthenticationServiceError } from "./types.js";

export interface AccountSettingsServiceDependencies {
  readonly db: SelfServiceDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly authAccountManager: AuthenticationServiceAccountManager;
  readonly artifactStore?: AuthArtifactStore;
  readonly emailChangeCodeStore?: EmailChangeCodeStore;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

/**
 * Owner account self-service: account settings, credential change delegation,
 * session review/revocation, deactivation, and deletion (C-011, C-012,
 * C-014, C-015, FEAT-014, NFR-017, NFR-028–NFR-045).
 */
export class AccountSettingsService {
  private readonly db: SelfServiceDatabase;
  private readonly analytics: AnalyticsDispatcher;
  private readonly authAccountManager: AuthenticationServiceAccountManager;
  private readonly artifactStore: AuthArtifactStore | undefined;
  private readonly emailChangeCodeStore: EmailChangeCodeStore | undefined;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: AccountSettingsServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.authAccountManager = dependencies.authAccountManager;
    this.artifactStore = dependencies.artifactStore;
    this.emailChangeCodeStore = dependencies.emailChangeCodeStore;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  private async loadActiveAccount(accountId: string): Promise<Account> {
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(and(eq(accounts.id, accountId), eq(accounts.status, "active")))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }
    return account;
  }

  /**
   * C-011 legal gate: refuse owner account mutations while any current legal
   * document version differs from the owner's latest LegalAcceptance
   * (FEAT-014). Callers must run this before any account, session, or device
   * mutation.
   */
  private async assertLegalGate(
    executor: SelfServiceDatabase,
    accountId: string,
    now: Date,
  ): Promise<void> {
    const [currentDocs, acceptances] = await Promise.all([
      queryCurrentLegalDocuments(executor, now),
      executor
        .select({
          documentType: legalAcceptances.documentType,
          documentVersion: legalAcceptances.documentVersion,
        })
        .from(legalAcceptances)
        .where(eq(legalAcceptances.accountId, accountId))
        .orderBy(
          desc(legalAcceptances.acceptedAt),
          desc(legalAcceptances.createdAt),
          desc(legalAcceptances.id),
        ),
    ]);
    const latestVersionByType = new Map<string, string>();
    for (const acceptance of acceptances) {
      if (!latestVersionByType.has(acceptance.documentType)) {
        latestVersionByType.set(acceptance.documentType, acceptance.documentVersion);
      }
    }
    const stale = currentDocs.some(
      (document) =>
        latestVersionByType.get(document.documentType) !== document.version,
    );
    if (stale) {
      throw new HttpError(
        403,
        "legal_gate_required",
        "Accept the current legal documents before continuing.",
      );
    }
  }

  private credentialFailure(error: unknown): HttpError {
    if (error instanceof AuthenticationServiceError && error.kind === "rejected") {
      return new HttpError(
        422,
        "credential_rejected",
        "That sign-in credential was not accepted. Try a different one.",
      );
    }
    return new HttpError(
      503,
      "service_unavailable",
      "We could not update your sign-in credential right now. Try again shortly.",
    );
  }

  /** C-011: read the owner's account settings projection. */
  async getAccount(owner: AuthenticatedOwner): Promise<AccountView> {
    const account = await this.loadActiveAccount(owner.accountId);
    return projectAccountView(account);
  }

  /**
   * C-011: update display name, locale, MFA, spend limit, and optionally the
   * write-only sign-in credential. A credential change is delegated to the
   * Authentication Service first; only on success are the new credential time
   * recorded and every other active session revoked (FEAT-014, NFR-017).
   */
  async updateAccount(
    owner: AuthenticatedOwner,
    input: UpdateAccountRequest,
    context: SelfServiceContext,
  ): Promise<AccountView> {
    const now = this.clock();
    const current = await this.loadActiveAccount(owner.accountId);
    await this.assertLegalGate(this.db, owner.accountId, now);

    const nextDisplayName =
      input.displayName === undefined ? undefined : input.displayName.trim();
    if (nextDisplayName !== undefined && nextDisplayName.length === 0) {
      throw new HttpError(422, "required_value_missing", "Display name cannot be empty.");
    }
    const nextLocale = input.locale === undefined ? undefined : input.locale.trim();
    if (nextLocale !== undefined && nextLocale.length === 0) {
      throw new HttpError(422, "required_value_missing", "Locale cannot be empty.");
    }

    let newCredential: string | undefined;
    if (input.newCredential !== undefined) {
      if (input.newCredential.trim().length === 0) {
        throw new HttpError(
          422,
          "required_value_missing",
          "Enter a new sign-in credential.",
        );
      }
      newCredential = input.newCredential;
    }

    const hasSpendLimit = input.spendLimitMinor !== undefined;
    const hasSpendCurrency = input.spendCurrency !== undefined;
    if (hasSpendLimit !== hasSpendCurrency) {
      throw new HttpError(
        422,
        "spend_limit_incomplete",
        "Enter both a spend limit amount and currency, or clear both.",
      );
    }
    let spend: { readonly limit: number | null; readonly currency: string | null } | undefined;
    if (hasSpendLimit) {
      if (input.spendLimitMinor === undefined || input.spendCurrency === undefined) {
        throw new HttpError(
          422,
          "spend_limit_incomplete",
          "Enter both a spend limit amount and currency, or clear both.",
        );
      }
      const limitIsNull = input.spendLimitMinor === null;
      const currencyIsNull = input.spendCurrency === null;
      if (limitIsNull !== currencyIsNull) {
        throw new HttpError(
          422,
          "spend_limit_incomplete",
          "Enter both a spend limit amount and currency, or clear both.",
        );
      }
      spend = { limit: input.spendLimitMinor, currency: input.spendCurrency };
    }

    if (newCredential !== undefined) {
      try {
        await this.authAccountManager.updateCredential({
          externalSubjectId: current.externalSubjectId,
          newCredential,
        });
      } catch (error) {
        throw this.credentialFailure(error);
      }
    }

    const changes: {
      updatedAt: Date;
      displayName?: string;
      locale?: string;
      mfaEnabled?: boolean;
      spendLimitMinor?: number | null;
      spendCurrency?: string | null;
      credentialUpdatedAt?: Date;
    } = { updatedAt: now };
    const changedFields: string[] = [];

    if (nextDisplayName !== undefined) {
      changes.displayName = nextDisplayName;
      if (nextDisplayName !== current.displayName) {
        changedFields.push("displayName");
      }
    }
    if (nextLocale !== undefined) {
      changes.locale = nextLocale;
      if (nextLocale !== current.locale) {
        changedFields.push("locale");
      }
    }
    if (input.mfaEnabled !== undefined) {
      changes.mfaEnabled = input.mfaEnabled;
      if (input.mfaEnabled !== current.mfaEnabled) {
        changedFields.push("mfaEnabled");
      }
    }
    if (spend !== undefined) {
      changes.spendLimitMinor = spend.limit;
      changes.spendCurrency = spend.currency;
      if (
        current.spendLimitMinor !== spend.limit ||
        current.spendCurrency !== spend.currency
      ) {
        changedFields.push("spendLimit");
      }
    }
    if (newCredential !== undefined) {
      changes.credentialUpdatedAt = now;
    }

    const revokedSessionIds: string[] = [];
    const updated = await this.db.transaction(async (tx) => {
      // Re-check inside the transaction so a newly published version cannot
      // slip in between the pre-check and the account write (C-011).
      await this.assertLegalGate(tx, owner.accountId, now);
      const [row] = await tx
        .update(accounts)
        .set(changes)
        .where(and(eq(accounts.id, owner.accountId), eq(accounts.status, "active")))
        .returning();
      if (row === undefined) {
        throw new HttpError(401, "unauthorized", "Sign in and try again.");
      }
      if (newCredential !== undefined) {
        const revoked = await tx
          .update(accountSessions)
          .set({ status: "revoked", revokedAt: now, updatedAt: now })
          .where(
            and(
              eq(accountSessions.accountId, owner.accountId),
              eq(accountSessions.status, "active"),
              ne(accountSessions.id, owner.session.id),
            ),
          )
          .returning({ id: accountSessions.id });
        for (const session of revoked) {
          revokedSessionIds.push(session.id);
        }
      }
      return row;
    });

    for (const sessionId of revokedSessionIds) {
      await this.artifactStore?.revokeSessionCredentials(sessionId, now);
    }

    const analyticsContext: AccountSettingsAnalyticsContext = {
      correlationId: context.correlationId,
      accountId: updated.id,
      occurredAt: now,
      ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
      ...(context.platform === undefined ? {} : { platform: context.platform }),
      ...(context.locale === undefined ? {} : { locale: context.locale }),
    };
    for (const changedField of changedFields) {
      await emitAccountSettingsUpdatedEvent(
        this.analytics,
        this.logger,
        analyticsContext,
        changedField,
      );
    }

    return projectAccountView(updated);
  }

  /**
   * C-012: deactivate the account, revoke every active session and device
   * registration (deleting push tokens under NFR-044), and stop personal agent
   * actions under FEAT-001. Reactivation happens from Sign In.
   */
  async deactivateAccount(
    owner: AuthenticatedOwner,
    context: SelfServiceContext,
  ): Promise<AccountView> {
    const now = this.clock();
    const updated = await this.db.transaction(async (tx) => {
      const [row] = await tx
        .update(accounts)
        .set({ status: "deactivated", updatedAt: now })
        .where(and(eq(accounts.id, owner.accountId), eq(accounts.status, "active")))
        .returning();
      if (row === undefined) {
        const [current] = await tx
          .select()
          .from(accounts)
          .where(eq(accounts.id, owner.accountId))
          .limit(1);
        if (current?.status === "deactivated") {
          throw new HttpError(
            409,
            "account_already_deactivated",
            "This account is already deactivated.",
          );
        }
        throw new HttpError(
          403,
          "account_inactive",
          "This account cannot be deactivated right now.",
        );
      }

      await tx
        .update(accountSessions)
        .set({ status: "revoked", revokedAt: now, updatedAt: now })
        .where(
          and(
            eq(accountSessions.accountId, owner.accountId),
            eq(accountSessions.status, "active"),
          ),
        );
      await tx
        .update(deviceRegistrations)
        .set({
          status: "revoked",
          pushToken: sql<string>`'revoked:' || ${deviceRegistrations.id}`,
          updatedAt: now,
        })
        .where(
          and(
            eq(deviceRegistrations.accountId, owner.accountId),
            eq(deviceRegistrations.status, "active"),
          ),
        );
      return row;
    });

    await this.artifactStore?.revokeAllSessionCredentialsForAccount(owner.accountId, now);
    await this.emailChangeCodeStore?.delete(owner.accountId);
    this.logger.child(context.correlationId).info("account.deactivated", {
      accountId: owner.accountId,
    });
    return projectAccountView(updated);
  }

  /**
   * C-011 DELETE: record account deletion, stop personal agent actions, sign
   * the owner out, revoke sessions and device registrations, and apply the
   * immediate NFR retention obligations (FEAT-014, NFR-028–NFR-045).
   */
  async deleteAccount(
    owner: AuthenticatedOwner,
    context: SelfServiceContext,
  ): Promise<void> {
    const now = this.clock();
    await this.db.transaction(async (tx) => {
      const [current] = await tx
        .select({ status: accounts.status })
        .from(accounts)
        .where(eq(accounts.id, owner.accountId))
        .limit(1);
      if (current?.status !== "active") {
        throw new HttpError(
          403,
          "account_inactive",
          "This account cannot be deleted in its current state.",
        );
      }
      await this.assertLegalGate(tx, owner.accountId, now);
      const [row] = await tx
        .update(accounts)
        .set({ status: "deleted", updatedAt: now })
        .where(and(eq(accounts.id, owner.accountId), eq(accounts.status, "active")))
        .returning({ id: accounts.id });
      if (row === undefined) {
        throw new HttpError(
          403,
          "account_inactive",
          "This account cannot be deleted in its current state.",
        );
      }
      await applyAccountDeletionRetention(tx, owner.accountId, now);
    });

    await this.artifactStore?.revokeAllSessionCredentialsForAccount(owner.accountId, now);
    await this.emailChangeCodeStore?.delete(owner.accountId);
    this.logger.child(context.correlationId).info("account.deleted", {
      accountId: owner.accountId,
    });
  }

  /** C-014: list the owner's AccountSession records, defaulting to active. */
  async listSessions(
    accountId: string,
    query: { readonly status?: AccountSession["status"] } = {},
  ): Promise<AccountSessionView[]> {
    const status = query.status ?? "active";
    const rows = await this.db
      .select()
      .from(accountSessions)
      .where(
        and(
          eq(accountSessions.accountId, accountId),
          eq(accountSessions.status, status),
        ),
      )
      .orderBy(
        desc(accountSessions.lastActiveAt),
        asc(accountSessions.id),
      );
    return rows.map(projectAccountSession);
  }

  /**
   * C-015: revoke one owner-scoped AccountSession. Foreign or unknown ids
   * return 404; an already revoked owned session is returned unchanged.
   */
  async revokeSession(
    owner: AuthenticatedOwner,
    accountSessionId: string,
  ): Promise<AccountSessionView> {
    const now = this.clock();
    const [updated] = await this.db
      .update(accountSessions)
      .set({ status: "revoked", revokedAt: now, updatedAt: now })
      .where(
        and(
          eq(accountSessions.id, accountSessionId),
          eq(accountSessions.accountId, owner.accountId),
          eq(accountSessions.status, "active"),
        ),
      )
      .returning();
    if (updated !== undefined) {
      await this.artifactStore?.revokeSessionCredentials(updated.id, now);
      return projectAccountSession(updated);
    }

    const [existing] = await this.db
      .select()
      .from(accountSessions)
      .where(
        and(
          eq(accountSessions.id, accountSessionId),
          eq(accountSessions.accountId, owner.accountId),
        ),
      )
      .limit(1);
    if (existing === undefined) {
      throw new HttpError(
        404,
        "session_not_found",
        "The requested resource was not found.",
      );
    }
    return projectAccountSession(existing);
  }
}

export function createAccountSettingsService(
  dependencies: AccountSettingsServiceDependencies,
): AccountSettingsService {
  return new AccountSettingsService(dependencies);
}
