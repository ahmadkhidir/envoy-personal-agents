import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type {
  Account,
  AccountSession,
  schema,
  PersonalAgent,
} from "../../db/schema.js";

/**
 * Query executor for Core Service account modules. Both the pool-backed
 * database and a Drizzle transaction satisfy this shape so multi-record writes
 * can compose inside one transaction (services/core/AGENTS.md).
 */
export type AccountsDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Mobile platforms carried by AccountSession (schema.md AccountSession). */
export type AuthPlatform = "ios" | "android";

/** Verified identity returned by a provider-neutral Authentication Service adapter. */
export interface VerifiedIdentity {
  readonly externalSubjectId: string;
  readonly email: string;
  readonly emailVerified: boolean;
  readonly provider: string;
  readonly issuedAt: Date;
  readonly expiresAt: Date;
}

/**
 * Provider-neutral Authentication Service boundary (architecture.md
 * § Cross-Cutting Concerns, ADR-003). Adapters verify the signed identity
 * assertion and expose only the verified identity claims; Envoy never stores a
 * credential verifier (NFR-012).
 */
export interface IdentityAssertionVerifier {
  verify(assertion: string): Promise<VerifiedIdentity>;
}

/** Reason an identity assertion was refused; carries no token material. */
export type IdentityAssertionFailureReason =
  | "missing"
  | "invalid"
  | "expired"
  | "email_not_verified";

/**
 * Safe identity assertion failure. Messages intentionally exclude the token
 * and any identity claim so callers can map it without leaking data.
 */
export class IdentityAssertionError extends Error {
  readonly reason: IdentityAssertionFailureReason;

  constructor(reason: IdentityAssertionFailureReason) {
    super(
      reason === "expired"
        ? "The identity assertion has expired. Sign in again and retry."
        : reason === "email_not_verified"
          ? "The email address on the identity assertion is not verified."
          : "The identity assertion is missing or invalid.",
    );
    this.name = "IdentityAssertionError";
    this.reason = reason;
  }
}

/** Request-scoped context needed for correlation and analytics common properties. */
export interface AccountRequestContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

/** Private MFA challenge artifact (NFR-048; never exported or a product entity). */
export interface MfaChallengeArtifact {
  readonly id: string;
  readonly accountId: string;
  readonly codeHash: string;
  readonly deviceLabel: string;
  readonly platform: AuthPlatform;
  readonly expiresAt: Date;
  readonly attempts: number;
  readonly lockedUntil: Date | null;
  readonly createdAt: Date;
}

/** Single-use continuation token for legal re-acceptance or reactivation. */
export interface ContinuationArtifact {
  readonly tokenHash: string;
  readonly kind: "legalReacceptance" | "reactivation";
  readonly accountId: string;
  readonly deviceLabel: string;
  readonly platform: AuthPlatform;
  readonly expiresAt: Date;
  readonly createdAt: Date;
}

/** Rotating Core Service session token material stored outside product entities. */
export interface SessionCredentialArtifact {
  readonly sessionId: string;
  readonly accountId: string;
  readonly accessTokenHash: string;
  readonly refreshTokenHash: string;
  readonly accessExpiresAt: Date;
  readonly refreshExpiresAt: Date;
  readonly idleExpiresAt: Date;
  readonly createdAt: Date;
  readonly lastUsedAt: Date;
  readonly previousRefreshTokenHashes: readonly string[];
  readonly revokedAt: Date | null;
}

export interface RefreshTokenLookup {
  readonly record: SessionCredentialArtifact;
  readonly isCurrent: boolean;
}

/**
 * Private authentication artifact storage for MFA challenges, continuation
 * tokens, rotating session token material, and failed-attempt throttles
 * (schema.md Schema Overview, NFR-048). Entries are consumed or purged at
 * expiry; nothing here is a product entity or part of an owner export.
 */
export interface AuthArtifactStore {
  saveMfaChallenge(challenge: MfaChallengeArtifact): Promise<void>;
  getMfaChallenge(id: string, now: Date): Promise<MfaChallengeArtifact | null>;
  saveMfaChallengeAttempt(
    id: string,
    attempts: number,
    lockedUntil: Date | null,
    now: Date,
  ): Promise<void>;
  deleteMfaChallenge(id: string): Promise<void>;

  saveContinuation(artifact: ContinuationArtifact): Promise<void>;
  findContinuation(tokenHash: string, now: Date): Promise<ContinuationArtifact | null>;
  consumeContinuation(tokenHash: string, now: Date): Promise<ContinuationArtifact | null>;

  saveSessionCredentials(artifact: SessionCredentialArtifact): Promise<void>;
  findSessionByAccessTokenHash(
    hash: string,
    now: Date,
  ): Promise<SessionCredentialArtifact | null>;
  findSessionByRefreshTokenHash(hash: string, now: Date): Promise<RefreshTokenLookup | null>;
  updateSessionCredentials(artifact: SessionCredentialArtifact): Promise<void>;
  revokeSessionCredentials(sessionId: string, revokedAt: Date): Promise<void>;
  revokeAllSessionCredentialsForAccount(accountId: string, revokedAt: Date): Promise<void>;
  /** Remove session records past idle/refresh expiry and return them for audit revocation. */
  purgeExpiredSessions(now: Date): Promise<SessionCredentialArtifact[]>;
}

/** Resolved owner request principal derived from a valid Core Service bearer credential. */
export interface AuthenticatedOwner {
  readonly accountId: string;
  readonly account: Account;
  readonly session: AccountSession;
  readonly personalAgent: PersonalAgent | null;
}

export interface SessionAuthenticator {
  authenticate(accessToken: string): Promise<AuthenticatedOwner>;
}

/** Context passed to personal agent provisioning for analytics and correlation. */
export interface ProvisioningContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}

export interface ProvisionedPersonalAgent {
  readonly agent: PersonalAgent;
  readonly created: boolean;
}

/** Idempotent personal agent provisioning boundary used by sign-up and C-010. */
export interface PersonalAgentProvisioner {
  provision(accountId: string, context: ProvisioningContext): Promise<ProvisionedPersonalAgent>;
}

/** Tunable authentication lifetimes and MFA throttling (NFR-017, NFR-048). */
export interface AuthSecurityPolicy {
  readonly accessTokenTtlSeconds: number;
  readonly sessionIdleTtlSeconds: number;
  readonly mfaCodeTtlSeconds: number;
  readonly mfaMaxAttempts: number;
  readonly mfaLockoutSeconds: number;
  readonly continuationTokenTtlSeconds: number;
}

export const DEFAULT_AUTH_SECURITY_POLICY: AuthSecurityPolicy = Object.freeze({
  accessTokenTtlSeconds: 15 * 60,
  // NFR-017: rotating, revocable credentials with 30-day idle expiry (provisional).
  sessionIdleTtlSeconds: 30 * 24 * 60 * 60,
  mfaCodeTtlSeconds: 10 * 60,
  mfaMaxAttempts: 5,
  mfaLockoutSeconds: 5 * 60,
  continuationTokenTtlSeconds: 10 * 60,
});
