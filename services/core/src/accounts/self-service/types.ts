import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import type { schema } from "../../db/schema.js";

/**
 * Query executor for the owner self-service module. A Drizzle transaction
 * satisfies the same shape so multi-record writes stay atomic
 * (services/core/AGENTS.md).
 */
export type SelfServiceDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** Reason an Authentication Service account synchronization failed. */
export type AuthenticationServiceErrorKind = "rejected" | "unavailable";

/**
 * Safe Authentication Service write failure (FEAT-014, ADR-003). Carries no
 * credential, email address, token, or provider payload.
 */
export class AuthenticationServiceError extends Error {
  readonly kind: AuthenticationServiceErrorKind;

  constructor(kind: AuthenticationServiceErrorKind, message: string) {
    super(message);
    this.name = "AuthenticationServiceError";
    this.kind = kind;
  }
}

/**
 * Provider-neutral Authentication Service account boundary used by account
 * self-service to sync verified email addresses and replace sign-in
 * credentials (FEAT-014, architecture.md § Cross-Cutting Concerns). Envoy
 * stores no credential verifier (NFR-012).
 */
export interface AuthenticationServiceAccountManager {
  /** Sync a Core-verified email address to the Authentication Service. */
  updateEmail(input: {
    readonly externalSubjectId: string;
    readonly email: string;
  }): Promise<void>;
  /** Replace the sign-in credential through the Authentication Service. */
  updateCredential(input: {
    readonly externalSubjectId: string;
    readonly newCredential: string;
  }): Promise<void>;
}

/**
 * Private email-change verification artifact (NFR-048, schema.md Schema
 * Overview). Only a hash of the code is stored; it is never a product entity
 * and never enters an owner export.
 */
export interface EmailChangeCodeArtifact {
  readonly accountId: string;
  readonly pendingEmail: string;
  readonly codeHash: string;
  readonly expiresAt: Date;
  readonly createdAt: Date;
}

/** Private short-lived storage for email-change verification codes (NFR-048). */
export interface EmailChangeCodeStore {
  save(artifact: EmailChangeCodeArtifact): Promise<void>;
  find(accountId: string, now: Date): Promise<EmailChangeCodeArtifact | null>;
  delete(accountId: string): Promise<void>;
}

/** Request-scoped context carried for analytics and structured logs. */
export interface SelfServiceContext {
  readonly correlationId: string;
  readonly sessionId?: string;
  readonly platform?: string;
  readonly locale?: string;
}
