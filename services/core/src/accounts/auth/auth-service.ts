import {
  createHash,
  randomBytes,
  randomInt,
  randomUUID,
  timingSafeEqual,
} from "node:crypto";

import { and, eq, or, sql } from "drizzle-orm";

import type { AnalyticsDispatcher } from "../../analytics/index.js";
import { databaseErrorCode } from "../../db/client.js";
import { accounts, accountSessions, personalAgents } from "../../db/schema.js";
import type {
  Account,
  AccountSession,
  PersonalAgent,
} from "../../db/schema.js";
import type { EmailDelivery } from "../../delivery/index.js";
import { HttpError } from "../../http/errors.js";
import { createLogger, type Logger } from "../../http/logger.js";
import {
  createNotificationService,
  type NotificationService,
} from "../../notifications/notification-service.js";
import {
  LegalSignupValidationError,
  recordSignupLegalAcceptances,
  type LegalService,
} from "../legal/legal-service.js";
import { emitAccountAnalyticsEvent } from "./analytics.js";
import { InMemoryAuthArtifactStore } from "./artifact-store.js";
import {
  projectAccountSession,
  projectAccountView,
  projectLegalAcceptance,
  projectPersonalAgent,
  type AccountSessionView,
  type AccountView,
  type LegalAcceptanceView,
  type LegalDocumentView,
  type PersonalAgentView,
} from "./projections.js";
import {
  DEFAULT_AUTH_SECURITY_POLICY,
  IdentityAssertionError,
  type AccountRequestContext,
  type AccountsDatabase,
  type AuthArtifactStore,
  type AuthPlatform,
  type AuthSecurityPolicy,
  type AuthenticatedOwner,
  type ContinuationArtifact,
  type IdentityAssertionVerifier,
  type MfaChallengeArtifact,
  type PersonalAgentProvisioner,
  type ProvisioningContext,
  type SessionAuthenticator,
  type SessionCredentialArtifact,
  type VerifiedIdentity,
} from "./types.js";

const EMAIL_PATTERN = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

export interface SessionCredentialsView {
  readonly accessToken: string;
  readonly refreshToken: string;
  readonly expiresAt: string;
  readonly session: AccountSessionView;
}

export interface SignUpResultView {
  readonly account: AccountView;
  readonly personalAgent?: PersonalAgentView;
  readonly legalAcceptances: readonly LegalAcceptanceView[];
  readonly accessToken: string;
  readonly refreshToken: string;
  readonly expiresAt: string;
  readonly session: AccountSessionView;
}

export interface SignInResultView {
  readonly status:
    | "signedIn"
    | "mfaRequired"
    | "legalReacceptanceRequired"
    | "reactivationRequired";
  readonly accessToken?: string;
  readonly refreshToken?: string;
  readonly expiresAt?: string;
  readonly session?: AccountSessionView;
  readonly account?: AccountView;
  readonly personalAgent?: PersonalAgentView;
  readonly mfaChallengeId?: string;
  readonly pendingLegalDocuments?: readonly LegalDocumentView[];
  readonly reacceptanceToken?: string;
  readonly reactivationToken?: string;
}

export interface AuthServiceDependencies {
  readonly db: AccountsDatabase;
  readonly identityVerifier: IdentityAssertionVerifier;
  readonly emailDelivery: EmailDelivery;
  readonly legalService: LegalService;
  readonly provisioner: PersonalAgentProvisioner;
  readonly analytics: AnalyticsDispatcher;
  readonly artifactStore?: AuthArtifactStore;
  readonly notificationService?: NotificationService;
  readonly logger?: Logger;
  readonly clock?: () => Date;
  readonly policy?: Partial<AuthSecurityPolicy>;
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

function generateOpaqueToken(prefix: string): string {
  return `${prefix}${randomBytes(32).toString("base64url")}`;
}

function generateMfaCode(): string {
  return randomInt(0, 1_000_000).toString().padStart(6, "0");
}

function addSeconds(base: Date, seconds: number): Date {
  return new Date(base.getTime() + seconds * 1000);
}

function isUniqueViolation(error: unknown): boolean {
  return databaseErrorCode(error) === "23505";
}

function mapIdentityFailure(error: unknown, mapUnverifiedTo422: boolean): HttpError {
  if (error instanceof IdentityAssertionError) {
    if (error.reason === "email_not_verified" && mapUnverifiedTo422) {
      return new HttpError(
        422,
        "email_not_verified",
        "Verify your email address before creating an account.",
      );
    }
    return new HttpError(
      401,
      "invalid_identity_assertion",
      "The identity assertion is invalid or has expired. Try again.",
    );
  }
  return new HttpError(
    401,
    "invalid_identity_assertion",
    "The identity assertion is invalid or has expired. Try again.",
  );
}

function validateVerifiedIdentity(identity: VerifiedIdentity, now: Date): VerifiedIdentity {
  if (
    identity.externalSubjectId.trim().length === 0 ||
    !EMAIL_PATTERN.test(identity.email.trim())
  ) {
    throw new IdentityAssertionError("invalid");
  }
  if (identity.expiresAt.getTime() <= now.getTime()) {
    throw new IdentityAssertionError("expired");
  }
  if (identity.issuedAt.getTime() > now.getTime() + 5 * 60 * 1000) {
    throw new IdentityAssertionError("invalid");
  }
  return identity;
}

/**
 * Core Service account authentication domain service: identity-assertion
 * verification, sign-up, rotating sign-in state machine (MFA, legal
 * re-acceptance, reactivation), recovery, and session credentials
 * (C-002–C-006, FEAT-001, FEAT-012, FEAT-014, NFR-011, NFR-017).
 */
export class AuthService implements SessionAuthenticator {
  private readonly db: AccountsDatabase;
  private readonly identityVerifier: IdentityAssertionVerifier;
  private readonly emailDelivery: EmailDelivery;
  private readonly legalService: LegalService;
  private readonly provisioner: PersonalAgentProvisioner;
  private readonly analytics: AnalyticsDispatcher;
  private readonly artifactStore: AuthArtifactStore;
  private readonly notificationService: NotificationService;
  private readonly logger: Logger;
  private readonly clock: () => Date;
  private readonly policy: AuthSecurityPolicy;

  constructor(dependencies: AuthServiceDependencies) {
    this.db = dependencies.db;
    this.identityVerifier = dependencies.identityVerifier;
    this.emailDelivery = dependencies.emailDelivery;
    this.legalService = dependencies.legalService;
    this.provisioner = dependencies.provisioner;
    this.analytics = dependencies.analytics;
    this.artifactStore = dependencies.artifactStore ?? new InMemoryAuthArtifactStore();
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
    this.notificationService =
      dependencies.notificationService ??
      createNotificationService({
        db: dependencies.db,
        analytics: dependencies.analytics,
        logger: this.logger,
        clock: this.clock,
      });
    this.policy = { ...DEFAULT_AUTH_SECURITY_POLICY, ...(dependencies.policy ?? {}) };
  }

  private sessionCredentials(
    session: AccountSession,
    now: Date,
  ): {
    readonly accessToken: string;
    readonly refreshToken: string;
    readonly artifact: SessionCredentialArtifact;
    readonly expiresAt: string;
  } {
    const accessToken = generateOpaqueToken("envoy_at_");
    const refreshToken = generateOpaqueToken("envoy_rt_");
    const accessExpiresAt = addSeconds(now, this.policy.accessTokenTtlSeconds);
    const idleExpiresAt = addSeconds(now, this.policy.sessionIdleTtlSeconds);
    const artifact: SessionCredentialArtifact = {
      sessionId: session.id,
      accountId: session.accountId,
      accessTokenHash: hashSecret(accessToken),
      refreshTokenHash: hashSecret(refreshToken),
      accessExpiresAt,
      refreshExpiresAt: idleExpiresAt,
      idleExpiresAt,
      createdAt: now,
      lastUsedAt: now,
      previousRefreshTokenHashes: [],
      revokedAt: null,
    };
    return { accessToken, refreshToken, artifact, expiresAt: accessExpiresAt.toISOString() };
  }

  private async issueSession(
    account: Account,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
  ): Promise<{
    readonly accessToken: string;
    readonly refreshToken: string;
    readonly expiresAt: string;
    readonly session: AccountSession;
  }> {
    const sessionId = randomUUID();
    const [session] = await this.db
      .insert(accountSessions)
      .values({
        id: sessionId,
        accountId: account.id,
        deviceLabel,
        platform,
        lastActiveAt: now,
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    if (session === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    const credentials = this.sessionCredentials(session, now);
    await this.artifactStore.saveSessionCredentials(credentials.artifact);
    return {
      accessToken: credentials.accessToken,
      refreshToken: credentials.refreshToken,
      expiresAt: credentials.expiresAt,
      session,
    };
  }

  private async issueContinuation(
    kind: ContinuationArtifact["kind"],
    accountId: string,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
  ): Promise<string> {
    const token = generateOpaqueToken("envoy_cont_");
    const artifact: ContinuationArtifact = {
      tokenHash: hashSecret(token),
      kind,
      accountId,
      deviceLabel,
      platform,
      expiresAt: addSeconds(now, this.policy.continuationTokenTtlSeconds),
      createdAt: now,
    };
    await this.artifactStore.saveContinuation(artifact);
    return token;
  }

  private async issueMfaChallenge(
    account: Account,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
    correlationId: string,
  ): Promise<string> {
    const challengeId = randomUUID();
    const code = generateMfaCode();
    const challenge: MfaChallengeArtifact = {
      id: challengeId,
      accountId: account.id,
      codeHash: hashSecret(code),
      deviceLabel,
      platform,
      expiresAt: addSeconds(now, this.policy.mfaCodeTtlSeconds),
      attempts: 0,
      lockedUntil: null,
      createdAt: now,
    };
    await this.artifactStore.saveMfaChallenge(challenge);

    try {
      await this.emailDelivery.sendMfaCode({
        to: account.email,
        code,
        expiresInMinutes: Math.max(1, Math.ceil(this.policy.mfaCodeTtlSeconds / 60)),
      });
    } catch (error) {
      await this.artifactStore.deleteMfaChallenge(challengeId);
      this.logger.child(correlationId).warn("auth.mfa.delivery_failed", {
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      throw new HttpError(
        503,
        "service_unavailable",
        "We could not send your sign-in code. Try again shortly.",
      );
    }
    return challengeId;
  }

  private async findPersonalAgent(accountId: string): Promise<PersonalAgent | null> {
    const [agent] = await this.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, accountId))
      .limit(1);
    return agent ?? null;
  }

  private async signedInResult(
    account: Account,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
  ): Promise<SignInResultView> {
    const issued = await this.issueSession(account, deviceLabel, platform, now);
    const agent = await this.findPersonalAgent(account.id);
    const result: {
      status: "signedIn";
      accessToken: string;
      refreshToken: string;
      expiresAt: string;
      session: AccountSessionView;
      account: AccountView;
      personalAgent?: PersonalAgentView;
    } = {
      status: "signedIn",
      accessToken: issued.accessToken,
      refreshToken: issued.refreshToken,
      expiresAt: issued.expiresAt,
      session: projectAccountSession(issued.session),
      account: projectAccountView(account),
    };
    if (agent !== null) {
      result.personalAgent = projectPersonalAgent(agent);
    }
    return result;
  }

  private async legalRequiredResult(
    accountId: string,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
  ): Promise<SignInResultView | null> {
    const pending = await this.legalService.getPendingLegalDocuments(accountId);
    if (pending.length === 0) {
      return null;
    }
    const token = await this.issueContinuation(
      "legalReacceptance",
      accountId,
      deviceLabel,
      platform,
      now,
    );
    return {
      status: "legalReacceptanceRequired",
      pendingLegalDocuments: pending,
      reacceptanceToken: token,
    };
  }

  /**
   * Continue sign-in after a gate passes: legal re-acceptance gate, then the
   * signed-in result. MFA is evaluated separately before this point.
   */
  private async completeSignInAfterMfa(
    account: Account,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
  ): Promise<SignInResultView> {
    if (account.status === "deactivated") {
      const reactivationToken = await this.issueContinuation(
        "reactivation",
        account.id,
        deviceLabel,
        platform,
        now,
      );
      return { status: "reactivationRequired", reactivationToken };
    }
    if (account.status !== "active") {
      throw new HttpError(404, "account_not_found", "No account is linked to this identity.");
    }
    const legalRequired = await this.legalRequiredResult(
      account.id,
      deviceLabel,
      platform,
      now,
    );
    if (legalRequired !== null) {
      return legalRequired;
    }
    return this.signedInResult(account, deviceLabel, platform, now);
  }

  /**
   * Evaluate the sign-in gate order for a verified active/deactivated owner:
   * reactivation -> MFA -> legal re-acceptance -> signedIn (C-003, C-004).
   */
  private async evaluateSignInState(
    account: Account,
    deviceLabel: string,
    platform: AuthPlatform,
    now: Date,
    correlationId: string,
  ): Promise<SignInResultView> {
    if (account.status === "deactivated") {
      const reactivationToken = await this.issueContinuation(
        "reactivation",
        account.id,
        deviceLabel,
        platform,
        now,
      );
      return { status: "reactivationRequired", reactivationToken };
    }
    if (account.status !== "active") {
      throw new HttpError(404, "account_not_found", "No account is linked to this identity.");
    }
    if (account.mfaEnabled) {
      const mfaChallengeId = await this.issueMfaChallenge(
        account,
        deviceLabel,
        platform,
        now,
        correlationId,
      );
      return { status: "mfaRequired", mfaChallengeId };
    }
    return this.completeSignInAfterMfa(account, deviceLabel, platform, now);
  }

  private async verifyForSignUp(
    assertion: string,
    now: Date,
  ): Promise<VerifiedIdentity> {
    let verified: VerifiedIdentity;
    try {
      verified = await this.identityVerifier.verify(assertion);
      validateVerifiedIdentity(verified, now);
    } catch (error) {
      throw mapIdentityFailure(error, true);
    }
    if (!verified.emailVerified) {
      throw new HttpError(
        422,
        "email_not_verified",
        "Verify your email address before creating an account.",
      );
    }
    return verified;
  }

  private async verifyAssertion(
    assertion: string,
    now: Date,
  ): Promise<VerifiedIdentity> {
    try {
      return validateVerifiedIdentity(await this.identityVerifier.verify(assertion), now);
    } catch (error) {
      throw mapIdentityFailure(error, false);
    }
  }

  async signUp(
    input: {
      readonly identityAssertion: string;
      readonly displayName: string;
      readonly locale: string;
      readonly ageConfirmed: boolean;
      readonly legalAcceptances: readonly {
        readonly documentType: "terms" | "privacy" | "aiDisclosure";
        readonly documentVersion: string;
      }[];
      readonly deviceLabel: string;
      readonly platform: AuthPlatform;
    },
    context: AccountRequestContext,
  ): Promise<SignUpResultView> {
    const now = this.clock();
    const verified = await this.verifyForSignUp(input.identityAssertion, now);

    if (!input.ageConfirmed) {
      throw new HttpError(
        422,
        "age_confirmation_required",
        "You must confirm you are 18 or older to use Envoy.",
      );
    }

    let created: {
      readonly account: Account;
      readonly session: AccountSession;
      readonly legalAcceptances: readonly LegalAcceptanceView[];
    };
    try {
      created = await this.db.transaction(async (tx) => {
        const duplicate = await tx
          .select({ id: accounts.id })
          .from(accounts)
          .where(
            or(
              eq(accounts.externalSubjectId, verified.externalSubjectId),
              sql`lower(${accounts.email}) = ${verified.email.trim().toLowerCase()}`,
            ),
          )
          .limit(1);
        if (duplicate.length > 0) {
          throw new HttpError(
            409,
            "account_exists",
            "An account already exists for this identity. Sign in instead.",
          );
        }

        const accountId = randomUUID();
        const [account] = await tx
          .insert(accounts)
          .values({
            id: accountId,
            externalSubjectId: verified.externalSubjectId,
            email: verified.email.trim(),
            emailVerifiedAt: now,
            ageConfirmedAt: now,
            mfaEnabled: false,
            displayName: input.displayName,
            status: "active",
            locale: input.locale,
            createdAt: now,
            updatedAt: now,
          })
          .returning();
        if (account === undefined) {
          throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
        }

        const legalAcceptances = await recordSignupLegalAcceptances(
          tx,
          accountId,
          input.legalAcceptances,
          now,
        );

        const [session] = await tx
          .insert(accountSessions)
          .values({
            id: randomUUID(),
            accountId,
            deviceLabel: input.deviceLabel,
            platform: input.platform,
            lastActiveAt: now,
            status: "active",
            createdAt: now,
            updatedAt: now,
          })
          .returning();
        if (session === undefined) {
          throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
        }

        return {
          account,
          session,
          legalAcceptances: legalAcceptances.map(projectLegalAcceptance),
        };
      });
    } catch (error) {
      if (error instanceof LegalSignupValidationError) {
        throw new HttpError(
          422,
          "legal_acceptance_required",
          "Accept the current Terms, Privacy Policy, and AI disclosure before creating an account.",
        );
      }
      if (isUniqueViolation(error)) {
        throw new HttpError(
          409,
          "account_exists",
          "An account already exists for this identity. Sign in instead.",
        );
      }
      throw error;
    }

    const credentials = this.sessionCredentials(created.session, now);
    await this.artifactStore.saveSessionCredentials(credentials.artifact);

    let personalAgent: PersonalAgent | null = null;
    const provisioningContext: ProvisioningContext = {
      correlationId: context.correlationId,
      sessionId: created.session.id,
      platform: input.platform,
      locale: input.locale,
    };
    try {
      const provisioned = await this.provisioner.provision(
        created.account.id,
        provisioningContext,
      );
      personalAgent = provisioned.agent;
    } catch (error) {
      // FEAT-012: account creation succeeds and provisioning stays pending
      // with retry through C-010; no duplicate account or partial agent.
      this.logger.child(context.correlationId).warn("account.provisioning_pending", {
        accountId: created.account.id,
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
    }

    const result: {
      account: AccountView;
      personalAgent?: PersonalAgentView;
      legalAcceptances: readonly LegalAcceptanceView[];
      accessToken: string;
      refreshToken: string;
      expiresAt: string;
      session: AccountSessionView;
    } = {
      account: projectAccountView(created.account),
      legalAcceptances: created.legalAcceptances,
      accessToken: credentials.accessToken,
      refreshToken: credentials.refreshToken,
      expiresAt: credentials.expiresAt,
      session: projectAccountSession(created.session),
    };
    if (personalAgent !== null) {
      result.personalAgent = projectPersonalAgent(personalAgent);
    }
    return result;
  }

  async signIn(
    input: {
      readonly identityAssertion: string;
      readonly deviceLabel: string;
      readonly platform: AuthPlatform;
    },
    context: AccountRequestContext,
  ): Promise<SignInResultView> {
    const now = this.clock();
    const verified = await this.verifyAssertion(input.identityAssertion, now);
    await this.revokeExpiredSessions(now);
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.externalSubjectId, verified.externalSubjectId))
      .limit(1);
    if (account === undefined || account.status === "deleted") {
      throw new HttpError(
        404,
        "account_not_found",
        "No account is linked to this identity. Create an account to get started.",
      );
    }
    return this.evaluateSignInState(
      account,
      input.deviceLabel,
      input.platform,
      now,
      context.correlationId,
    );
  }

  private async continueMfa(input: {
    readonly mfaChallengeId: string;
    readonly code: string;
  }): Promise<SignInResultView> {
    const now = this.clock();
    const challenge = await this.artifactStore.getMfaChallenge(
      input.mfaChallengeId,
      now,
    );
    if (challenge === null) {
      throw new HttpError(401, "invalid_mfa_challenge", "That sign-in code is no longer valid.");
    }

    let attempts = challenge.attempts;
    let lockedUntil = challenge.lockedUntil;
    if (lockedUntil !== null && lockedUntil.getTime() <= now.getTime()) {
      attempts = 0;
      lockedUntil = null;
    }
    if (lockedUntil !== null) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((lockedUntil.getTime() - now.getTime()) / 1000),
      );
      throw new HttpError(
        429,
        "mfa_locked",
        "Too many incorrect codes. Wait before trying again.",
        { retryAfterSeconds },
      );
    }
    if (challenge.expiresAt.getTime() <= now.getTime()) {
      await this.artifactStore.deleteMfaChallenge(challenge.id);
      throw new HttpError(401, "invalid_mfa_challenge", "That sign-in code is no longer valid.");
    }

    const suppliedHash = hashSecret(input.code.trim());
    if (!hashesEqual(suppliedHash, challenge.codeHash)) {
      const nextAttempts = attempts + 1;
      if (nextAttempts >= this.policy.mfaMaxAttempts) {
        const nextLock = addSeconds(now, this.policy.mfaLockoutSeconds);
        await this.artifactStore.saveMfaChallengeAttempt(
          challenge.id,
          nextAttempts,
          nextLock,
          now,
        );
        throw new HttpError(
          429,
          "mfa_locked",
          "Too many incorrect codes. Wait before trying again.",
          { retryAfterSeconds: this.policy.mfaLockoutSeconds },
        );
      }
      await this.artifactStore.saveMfaChallengeAttempt(
        challenge.id,
        nextAttempts,
        null,
        now,
      );
      throw new HttpError(
        401,
        "invalid_mfa_code",
        "That code is not correct. Check the code and try again.",
      );
    }

    await this.artifactStore.deleteMfaChallenge(challenge.id);
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, challenge.accountId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(401, "invalid_mfa_challenge", "That sign-in code is no longer valid.");
    }
    return this.completeSignInAfterMfa(
      account,
      challenge.deviceLabel,
      challenge.platform,
      now,
    );
  }

  private async continueLegalReacceptance(
    input: {
      readonly reacceptanceToken: string;
      readonly documentType: "terms" | "privacy" | "aiDisclosure";
      readonly documentVersion: string;
    },
    context: AccountRequestContext,
  ): Promise<SignInResultView> {
    const now = this.clock();
    const tokenHash = hashSecret(input.reacceptanceToken);
    const artifact = await this.artifactStore.findContinuation(tokenHash, now);
    if (
      artifact === null ||
      artifact.kind !== "legalReacceptance" ||
      artifact.expiresAt.getTime() <= now.getTime()
    ) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, artifact.accountId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    const currentDocuments = await this.legalService.listCurrentDocuments(input.documentType);
    const current = currentDocuments[0];
    if (current === undefined || current.version !== input.documentVersion) {
      throw new HttpError(
        400,
        "stale_legal_document",
        "The legal document changed. Read and accept the current version.",
      );
    }

    const consumed = await this.artifactStore.consumeContinuation(tokenHash, now);
    if (consumed === null) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    try {
      await this.legalService.acceptDocument(
        consumed.accountId,
        { documentType: input.documentType, documentVersion: input.documentVersion },
        {
          correlationId: context.correlationId,
          platform: consumed.platform,
          locale: account.locale,
        },
      );
    } catch (error) {
      if (error instanceof HttpError && error.status === 409) {
        throw new HttpError(
          400,
          "stale_legal_document",
          "The legal document changed. Read and accept the current version.",
        );
      }
      throw error;
    }

    const pending = await this.legalService.getPendingLegalDocuments(consumed.accountId);
    if (pending.length > 0) {
      const nextToken = await this.issueContinuation(
        "legalReacceptance",
        consumed.accountId,
        consumed.deviceLabel,
        consumed.platform,
        now,
      );
      return {
        status: "legalReacceptanceRequired",
        pendingLegalDocuments: pending,
        reacceptanceToken: nextToken,
      };
    }
    return this.completeSignInAfterMfa(
      account,
      consumed.deviceLabel,
      consumed.platform,
      now,
    );
  }

  private async continueReactivation(
    input: { readonly reactivationToken: string },
    context: AccountRequestContext,
  ): Promise<SignInResultView> {
    const now = this.clock();
    const tokenHash = hashSecret(input.reactivationToken);
    const artifact = await this.artifactStore.findContinuation(tokenHash, now);
    if (
      artifact === null ||
      artifact.kind !== "reactivation" ||
      artifact.expiresAt.getTime() <= now.getTime()
    ) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }
    const consumed = await this.artifactStore.consumeContinuation(tokenHash, now);
    if (consumed === null) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    const [existing] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, consumed.accountId))
      .limit(1);
    if (existing === undefined || existing.status !== "deactivated") {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    const [reactivated] = await this.db
      .update(accounts)
      .set({ status: "active", updatedAt: now })
      .where(and(eq(accounts.id, consumed.accountId), eq(accounts.status, "deactivated")))
      .returning();
    if (reactivated === undefined) {
      throw new HttpError(401, "invalid_continuation_token", "That step has expired. Sign in again.");
    }

    await this.db
      .update(accountSessions)
      .set({ status: "revoked", revokedAt: now, updatedAt: now })
      .where(
        and(
          eq(accountSessions.accountId, consumed.accountId),
          eq(accountSessions.status, "active"),
        ),
      );
    await this.artifactStore.revokeAllSessionCredentialsForAccount(consumed.accountId, now);

    await emitAccountAnalyticsEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId: reactivated.id,
        occurredAt: now,
        platform: consumed.platform,
        locale: reactivated.locale,
      },
      "account_reactivated",
      { accountId: reactivated.id },
    );

    return this.evaluateSignInState(
      reactivated,
      consumed.deviceLabel,
      consumed.platform,
      now,
      context.correlationId,
    );
  }

  async continueSignIn(
    input:
      | { readonly step: "mfa"; readonly mfaChallengeId: string; readonly code: string }
      | {
          readonly step: "legalReacceptance";
          readonly reacceptanceToken: string;
          readonly documentType: "terms" | "privacy" | "aiDisclosure";
          readonly documentVersion: string;
        }
      | { readonly step: "reactivation"; readonly reactivationToken: string },
    context: AccountRequestContext,
  ): Promise<SignInResultView> {
    switch (input.step) {
      case "mfa":
        return this.continueMfa(input);
      case "legalReacceptance":
        return this.continueLegalReacceptance(input, context);
      case "reactivation":
        return this.continueReactivation(input, context);
      default: {
        const exhaustive: never = input;
        return exhaustive;
      }
    }
  }

  async completeRecovery(
    input: { readonly identityAssertion: string },
    context: AccountRequestContext,
  ): Promise<void> {
    const now = this.clock();
    const verified = await this.verifyAssertion(input.identityAssertion, now);
    await this.revokeExpiredSessions(now);
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.externalSubjectId, verified.externalSubjectId))
      .limit(1);
    if (account === undefined) {
      throw new HttpError(404, "account_not_found", "No account matches this identity.");
    }
    if (account.status === "deleted") {
      throw new HttpError(
        409,
        "account_state_conflict",
        "This account cannot complete recovery in its current state.",
      );
    }

    await this.db.transaction(async (tx) => {
      await tx
        .update(accountSessions)
        .set({ status: "revoked", revokedAt: now, updatedAt: now })
        .where(
          and(eq(accountSessions.accountId, account.id), eq(accountSessions.status, "active")),
        );
      // FEAT-014, NFR-044: revoke every device registration and delete push tokens now.
      await this.notificationService.revokeAllDevicesForAccount(account.id, { db: tx });
    });
    await this.artifactStore.revokeAllSessionCredentialsForAccount(account.id, now);

    await emitAccountAnalyticsEvent(
      this.analytics,
      this.logger,
      {
        correlationId: context.correlationId,
        accountId: account.id,
        occurredAt: now,
        locale: account.locale,
      },
      "account_recovery_completed",
      { accountId: account.id },
    );
  }

  async rotateSession(
    input: { readonly refreshToken: string },
    context: AccountRequestContext,
  ): Promise<SessionCredentialsView> {
    const now = this.clock();
    await this.revokeExpiredSessions(now);
    if (input.refreshToken.trim().length === 0) {
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }
    const hash = hashSecret(input.refreshToken);
    const lookup = await this.artifactStore.findSessionByRefreshTokenHash(hash, now);
    if (lookup === null) {
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }
    const { record, isCurrent } = lookup;
    if (!isCurrent || record.revokedAt !== null) {
      this.logger.child(context.correlationId).warn("auth.session.reuse_rejected", {
        accountSessionId: record.sessionId,
      });
      await this.revokeSessionRowAndCredentials(record.sessionId, now);
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }
    if (
      record.idleExpiresAt.getTime() <= now.getTime() ||
      record.refreshExpiresAt.getTime() <= now.getTime()
    ) {
      await this.revokeSessionRowAndCredentials(record.sessionId, now);
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }

    const [session] = await this.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, record.sessionId))
      .limit(1);
    if (session === undefined || session.status !== "active") {
      await this.artifactStore.revokeSessionCredentials(record.sessionId, now);
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, record.accountId))
      .limit(1);
    if (account === undefined || account.status !== "active") {
      await this.revokeSessionRowAndCredentials(record.sessionId, now);
      throw new HttpError(401, "invalid_refresh_token", "Your session has ended. Sign in again.");
    }

    const accessToken = generateOpaqueToken("envoy_at_");
    const refreshToken = generateOpaqueToken("envoy_rt_");
    const accessExpiresAt = addSeconds(now, this.policy.accessTokenTtlSeconds);
    const idleExpiresAt = addSeconds(now, this.policy.sessionIdleTtlSeconds);
    const rotated: SessionCredentialArtifact = {
      ...record,
      accessTokenHash: hashSecret(accessToken),
      refreshTokenHash: hashSecret(refreshToken),
      accessExpiresAt,
      refreshExpiresAt: idleExpiresAt,
      idleExpiresAt,
      lastUsedAt: now,
      previousRefreshTokenHashes: [...record.previousRefreshTokenHashes, record.refreshTokenHash],
      revokedAt: null,
    };
    await this.artifactStore.updateSessionCredentials(rotated);
    const [updatedSession] = await this.db
      .update(accountSessions)
      .set({ lastActiveAt: now, updatedAt: now })
      .where(eq(accountSessions.id, session.id))
      .returning();
    if (updatedSession === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }

    return {
      accessToken,
      refreshToken,
      expiresAt: accessExpiresAt.toISOString(),
      session: projectAccountSession(updatedSession),
    };
  }

  private async revokeSessionRowAndCredentials(sessionId: string, now: Date): Promise<void> {
    await this.db
      .update(accountSessions)
      .set({ status: "revoked", revokedAt: now, updatedAt: now })
      .where(and(eq(accountSessions.id, sessionId), eq(accountSessions.status, "active")));
    await this.artifactStore.revokeSessionCredentials(sessionId, now);
  }

  private async revokeExpiredSessions(now: Date): Promise<void> {
    const expired = await this.artifactStore.purgeExpiredSessions(now);
    for (const session of expired) {
      const expiredAt = new Date(
        Math.max(session.idleExpiresAt.getTime(), session.refreshExpiresAt.getTime()),
      );
      await this.db
        .update(accountSessions)
        .set({ status: "revoked", revokedAt: expiredAt, updatedAt: now })
        .where(
          and(eq(accountSessions.id, session.sessionId), eq(accountSessions.status, "active")),
        );
    }
  }

  async signOut(
    owner: AuthenticatedOwner,
    input: { readonly deviceRegistrationId?: string },
  ): Promise<void> {
    const now = this.clock();
    await this.db.transaction(async (tx) => {
      await tx
        .update(accountSessions)
        .set({ status: "revoked", revokedAt: now, updatedAt: now })
        .where(eq(accountSessions.id, owner.session.id));
      // FEAT-013, NFR-044: the supplied device registration loses its push token now.
      await this.notificationService.revokeDeviceForSignOut(
        owner.accountId,
        input.deviceRegistrationId,
        { db: tx },
      );
    });
    await this.artifactStore.revokeSessionCredentials(owner.session.id, now);
  }

  /**
   * Resolve a bearer access credential to its owner principal and slide the
   * 30-day idle expiry (NFR-017). Revoked, missing, or expired credentials
   * always fail with 401.
   */
  async authenticate(accessToken: string): Promise<AuthenticatedOwner> {
    const now = this.clock();
    if (typeof accessToken !== "string" || accessToken.trim().length === 0) {
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }
    await this.revokeExpiredSessions(now);
    const record = await this.artifactStore.findSessionByAccessTokenHash(
      hashSecret(accessToken),
      now,
    );
    if (
      record === null ||
      record.revokedAt !== null ||
      record.accessExpiresAt.getTime() <= now.getTime()
    ) {
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }
    if (record.idleExpiresAt.getTime() <= now.getTime()) {
      await this.revokeSessionRowAndCredentials(record.sessionId, now);
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }

    const [session] = await this.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.id, record.sessionId))
      .limit(1);
    if (
      session === undefined ||
      session.status !== "active" ||
      session.accountId !== record.accountId
    ) {
      await this.artifactStore.revokeSessionCredentials(record.sessionId, now);
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }
    const [account] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, record.accountId))
      .limit(1);
    if (account === undefined || account.status !== "active") {
      await this.revokeSessionRowAndCredentials(record.sessionId, now);
      throw new HttpError(401, "unauthorized", "Sign in and try again.");
    }

    const idleExpiresAt = addSeconds(now, this.policy.sessionIdleTtlSeconds);
    await this.artifactStore.updateSessionCredentials({
      ...record,
      lastUsedAt: now,
      idleExpiresAt,
      refreshExpiresAt: idleExpiresAt,
    });
    const [updatedSession] = await this.db
      .update(accountSessions)
      .set({ lastActiveAt: now, updatedAt: now })
      .where(eq(accountSessions.id, session.id))
      .returning();
    const personalAgent = await this.findPersonalAgent(account.id);
    return {
      accountId: account.id,
      account,
      session: updatedSession ?? session,
      personalAgent,
    };
  }
}

export function createAuthService(dependencies: AuthServiceDependencies): AuthService {
  return new AuthService(dependencies);
}
