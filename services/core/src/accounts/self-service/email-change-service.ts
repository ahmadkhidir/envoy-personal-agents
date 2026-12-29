import { createHash, randomInt, timingSafeEqual } from "node:crypto";

import { and, eq, ne, sql } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import { databaseErrorCode } from "../../db/client.js";
import { accounts } from "../../db/schema.js";
import type { Account } from "../../db/schema.js";
import type { EmailDelivery } from "../../delivery/index.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import { emitAccountSettingsUpdatedEvent } from "./analytics.js";
import type {
  StartEmailChangeRequest,
  VerifyEmailChangeRequest,
} from "./contracts.js";
import { InMemoryEmailChangeCodeStore } from "./email-change-code-store.js";
import {
  projectAccountView,
  type AccountView,
} from "../auth/projections.js";
import type { AuthenticatedOwner } from "../auth/types.js";
import {
  AuthenticationServiceError,
  type AuthenticationServiceAccountManager,
  type EmailChangeCodeStore,
  type SelfServiceContext,
  type SelfServiceDatabase,
} from "./types.js";

/** Default email-change verification code lifetime in seconds (NFR-048). */
export const DEFAULT_EMAIL_CHANGE_CODE_TTL_SECONDS = 10 * 60;

export interface EmailChangeServiceDependencies {
  readonly db: SelfServiceDatabase;
  readonly emailDelivery: EmailDelivery;
  readonly authAccountManager: AuthenticationServiceAccountManager;
  readonly analytics: AnalyticsDispatcher;
  readonly codeStore?: EmailChangeCodeStore;
  readonly logger?: Logger;
  readonly clock?: () => Date;
  readonly codeTtlSeconds?: number;
  /** Test seam for deterministic codes; production uses a CSPRNG six-digit code. */
  readonly generateCode?: () => string;
}

function hashSecret(value: string): string {
  return createHash("sha256").update(value).digest("hex");
}

function hashesEqual(left: string, right: string): boolean {
  const leftBytes = Buffer.from(left, "hex");
  const rightBytes = Buffer.from(right, "hex");
  if (leftBytes.length !== rightBytes.length) {
    return false;
  }
  return timingSafeEqual(leftBytes, rightBytes);
}

function generateVerificationCode(): string {
  return randomInt(0, 1_000_000).toString().padStart(6, "0");
}

function addSeconds(base: Date, seconds: number): Date {
  return new Date(base.getTime() + seconds * 1000);
}

/**
 * Owner email address change (C-013, FEAT-014). A new address stays pending
 * until a verification code delivered through the Email Delivery Service is
 * confirmed; only then does it replace the account email and sync through the
 * Authentication Service. Verification codes are private short-lived artifacts
 * (NFR-048) stored only as hashes.
 */
export class EmailChangeService {
  private readonly db: SelfServiceDatabase;
  private readonly emailDelivery: EmailDelivery;
  private readonly authAccountManager: AuthenticationServiceAccountManager;
  private readonly analytics: AnalyticsDispatcher;
  private readonly codeStore: EmailChangeCodeStore;
  private readonly logger: Logger;
  private readonly clock: () => Date;
  private readonly codeTtlSeconds: number;
  private readonly generateCode: () => string;

  constructor(dependencies: EmailChangeServiceDependencies) {
    this.db = dependencies.db;
    this.emailDelivery = dependencies.emailDelivery;
    this.authAccountManager = dependencies.authAccountManager;
    this.analytics = dependencies.analytics;
    this.codeStore = dependencies.codeStore ?? new InMemoryEmailChangeCodeStore();
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
    this.codeTtlSeconds =
      dependencies.codeTtlSeconds ?? DEFAULT_EMAIL_CHANGE_CODE_TTL_SECONDS;
    this.generateCode = dependencies.generateCode ?? generateVerificationCode;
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
   * C-013 POST: save a pending email and send a verification code. Calling
   * again replaces any previous code, so a resent code invalidates the prior
   * one and a changed pending address clears the old pending artifact.
   */
  async startOrResendEmailChange(
    owner: AuthenticatedOwner,
    input: StartEmailChangeRequest,
    context: SelfServiceContext,
  ): Promise<AccountView> {
    const email = input.email.trim();
    const account = await this.loadActiveAccount(owner.accountId);
    if (email.toLowerCase() === account.email.toLowerCase()) {
      throw new HttpError(
        422,
        "email_unchanged",
        "Enter a different email address.",
      );
    }
    const [duplicate] = await this.db
      .select({ id: accounts.id })
      .from(accounts)
      .where(
        and(
          sql`lower(${accounts.email}) = ${email.toLowerCase()}`,
          ne(accounts.id, account.id),
        ),
      )
      .limit(1);
    if (duplicate !== undefined) {
      throw new HttpError(
        422,
        "email_unavailable",
        "That email address cannot be used. Try a different one.",
      );
    }

    const now = this.clock();
    const [updated] = await this.db
      .update(accounts)
      .set({ pendingEmail: email, updatedAt: now })
      .where(and(eq(accounts.id, account.id), eq(accounts.status, "active")))
      .returning();
    if (updated === undefined) {
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }

    const code = this.generateCode();
    await this.codeStore.save({
      accountId: account.id,
      pendingEmail: email,
      codeHash: hashSecret(code),
      expiresAt: addSeconds(now, this.codeTtlSeconds),
      createdAt: now,
    });

    try {
      await this.emailDelivery.sendEmailChangeVerificationCode({
        to: email,
        code,
        expiresInMinutes: Math.max(1, Math.ceil(this.codeTtlSeconds / 60)),
      });
    } catch (error) {
      // Invalidate the unsent code so only a fresh resend can verify; the
      // previous code was already replaced by the new artifact.
      await this.codeStore.delete(account.id);
      this.logger.child(context.correlationId).warn("account.email_change.delivery_failed", {
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      throw new HttpError(
        503,
        "service_unavailable",
        "We could not send your verification code. Try again shortly.",
      );
    }

    return projectAccountView(updated);
  }

  /**
   * C-013 PUT: verify the pending email code, replace the account email,
   * record emailVerifiedAt, clear pendingEmail, and sync the verified address
   * through the Authentication Service. Wrong, expired, or cancelled codes
   * leave the old email and the pending notice unchanged.
   */
  async verifyEmailChange(
    owner: AuthenticatedOwner,
    input: VerifyEmailChangeRequest,
    context: SelfServiceContext,
  ): Promise<AccountView> {
    const now = this.clock();
    const account = await this.loadActiveAccount(owner.accountId);
    if (account.pendingEmail === null) {
      throw new HttpError(
        409,
        "email_change_not_pending",
        "There is no pending email change to verify.",
      );
    }
    const pendingEmail = account.pendingEmail;
    const artifact = await this.codeStore.find(account.id, now);
    if (
      artifact === null ||
      artifact.pendingEmail !== pendingEmail ||
      artifact.expiresAt.getTime() <= now.getTime()
    ) {
      throw new HttpError(
        409,
        "invalid_verification_code",
        "That verification code is no longer valid. Request a new code.",
      );
    }
    const suppliedHash = hashSecret(input.verificationCode.trim());
    if (!hashesEqual(suppliedHash, artifact.codeHash)) {
      throw new HttpError(
        409,
        "invalid_verification_code",
        "That code is not correct. Check the code and try again.",
      );
    }

    try {
      await this.authAccountManager.updateEmail({
        externalSubjectId: account.externalSubjectId,
        email: pendingEmail,
      });
    } catch (error) {
      if (error instanceof AuthenticationServiceError && error.kind === "rejected") {
        throw new HttpError(
          409,
          "email_change_rejected",
          "We could not update that email address. Try a different one.",
        );
      }
      throw new HttpError(
        503,
        "service_unavailable",
        "We could not update your email right now. Try again shortly.",
      );
    }

    let updated: Account | undefined;
    try {
      const rows = await this.db.transaction(async (tx) => {
        const [row] = await tx
          .update(accounts)
          .set({
            email: pendingEmail,
            pendingEmail: null,
            emailVerifiedAt: now,
            updatedAt: now,
          })
          .where(
            and(
              eq(accounts.id, account.id),
              eq(accounts.status, "active"),
              eq(accounts.pendingEmail, pendingEmail),
            ),
          )
          .returning();
        return row;
      });
      updated = rows;
    } catch (error) {
      if (databaseErrorCode(error) === "23505") {
        throw new HttpError(
          409,
          "email_unavailable",
          "That email address is already in use. Try a different one.",
        );
      }
      throw error;
    }
    if (updated === undefined) {
      throw new HttpError(
        409,
        "email_change_not_pending",
        "There is no pending email change to verify.",
      );
    }

    await this.codeStore.delete(account.id);
    await emitAccountSettingsUpdatedEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId: updated.id,
        occurredAt: now,
        ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
        ...(context.platform === undefined ? {} : { platform: context.platform }),
        ...(context.locale === undefined ? {} : { locale: context.locale }),
      },
      "email",
    );
    return projectAccountView(updated);
  }

  /**
   * C-013 DELETE: clear pendingEmail while keeping the verified email; any
   * in-flight verification code is rejected.
   */
  async cancelEmailChange(
    owner: AuthenticatedOwner,
    context: SelfServiceContext,
  ): Promise<AccountView> {
    const account = await this.loadActiveAccount(owner.accountId);
    if (account.pendingEmail === null) {
      await this.codeStore.delete(account.id);
      return projectAccountView(account);
    }
    const now = this.clock();
    const [updated] = await this.db
      .update(accounts)
      .set({ pendingEmail: null, updatedAt: now })
      .where(and(eq(accounts.id, account.id), eq(accounts.status, "active")))
      .returning();
    await this.codeStore.delete(account.id);
    if (updated === undefined) {
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }
    this.logger.child(context.correlationId).info("account.email_change.cancelled", {
      accountId: owner.accountId,
    });
    return projectAccountView(updated);
  }
}

export function createEmailChangeService(
  dependencies: EmailChangeServiceDependencies,
): EmailChangeService {
  return new EmailChangeService(dependencies);
}
