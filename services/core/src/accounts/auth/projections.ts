import type {
  Account,
  AccountSession,
  LegalAcceptance,
  LegalDocument,
  PersonalAgent,
} from "../../db/schema.js";

/**
 * Transport projections for the frozen Phase 1 contracts. Dates render as
 * UTC ISO-8601 strings and absent optional fields are omitted rather than
 * serialized as null, matching the emitted JSON schemas.
 */

/** Mobile projection of Account (`.contracts/api/openapi.yaml` AccountView, C-002/C-003). */
export interface AccountView {
  readonly id: string;
  readonly email: string;
  readonly pendingEmail?: string;
  readonly emailVerifiedAt?: string;
  readonly ageConfirmedAt?: string;
  readonly onboardingCompletedAt?: string;
  readonly mfaEnabled: boolean;
  readonly credentialUpdatedAt?: string;
  readonly displayName: string;
  readonly status: Account["status"];
  readonly locale: string;
  readonly spendLimitMinor?: number;
  readonly spendCurrency?: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

/** Mobile projection of Account omitting externalSubjectId (C-002). */
export function projectAccountView(account: Account): AccountView {
  const view: {
    id: string;
    email: string;
    pendingEmail?: string;
    emailVerifiedAt?: string;
    ageConfirmedAt?: string;
    onboardingCompletedAt?: string;
    mfaEnabled: boolean;
    credentialUpdatedAt?: string;
    displayName: string;
    status: Account["status"];
    locale: string;
    spendLimitMinor?: number;
    spendCurrency?: string;
    createdAt: string;
    updatedAt: string;
  } = {
    id: account.id,
    email: account.email,
    mfaEnabled: account.mfaEnabled,
    displayName: account.displayName,
    status: account.status,
    locale: account.locale,
    createdAt: account.createdAt.toISOString(),
    updatedAt: account.updatedAt.toISOString(),
  };
  if (account.pendingEmail !== null) view.pendingEmail = account.pendingEmail;
  if (account.emailVerifiedAt !== null) {
    view.emailVerifiedAt = account.emailVerifiedAt.toISOString();
  }
  if (account.ageConfirmedAt !== null) {
    view.ageConfirmedAt = account.ageConfirmedAt.toISOString();
  }
  if (account.onboardingCompletedAt !== null) {
    view.onboardingCompletedAt = account.onboardingCompletedAt.toISOString();
  }
  if (account.credentialUpdatedAt !== null) {
    view.credentialUpdatedAt = account.credentialUpdatedAt.toISOString();
  }
  if (account.spendLimitMinor !== null && account.spendCurrency !== null) {
    view.spendLimitMinor = account.spendLimitMinor;
    view.spendCurrency = account.spendCurrency;
  }
  return view;
}

/** Transport projection of PersonalAgent (C-010, C-002, C-003). */
export interface PersonalAgentView {
  readonly id: string;
  readonly accountId: string;
  readonly status: PersonalAgent["status"];
  readonly createdAt: string;
  readonly updatedAt: string;
}

export function projectPersonalAgent(agent: PersonalAgent): PersonalAgentView {
  return {
    id: agent.id,
    accountId: agent.accountId,
    status: agent.status,
    createdAt: agent.createdAt.toISOString(),
    updatedAt: agent.updatedAt.toISOString(),
  };
}

/** Transport projection of AccountSession (C-002, C-003, C-006). */
export interface AccountSessionView {
  readonly id: string;
  readonly accountId: string;
  readonly deviceLabel: string;
  readonly platform: AccountSession["platform"];
  readonly lastActiveAt: string;
  readonly status: AccountSession["status"];
  readonly revokedAt?: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

export function projectAccountSession(session: AccountSession): AccountSessionView {
  const view: {
    id: string;
    accountId: string;
    deviceLabel: string;
    platform: AccountSession["platform"];
    lastActiveAt: string;
    status: AccountSession["status"];
    revokedAt?: string;
    createdAt: string;
    updatedAt: string;
  } = {
    id: session.id,
    accountId: session.accountId,
    deviceLabel: session.deviceLabel,
    platform: session.platform,
    lastActiveAt: session.lastActiveAt.toISOString(),
    status: session.status,
    createdAt: session.createdAt.toISOString(),
    updatedAt: session.updatedAt.toISOString(),
  };
  if (session.revokedAt !== null) view.revokedAt = session.revokedAt.toISOString();
  return view;
}

/** Transport projection of LegalDocument (C-007, C-003, C-004). */
export interface LegalDocumentView {
  readonly id: string;
  readonly documentType: LegalDocument["documentType"];
  readonly version: string;
  readonly title: string;
  readonly bodyText: string;
  readonly effectiveAt: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

export function projectLegalDocument(document: LegalDocument): LegalDocumentView {
  return {
    id: document.id,
    documentType: document.documentType,
    version: document.version,
    title: document.title,
    bodyText: document.bodyText,
    effectiveAt: document.effectiveAt.toISOString(),
    createdAt: document.createdAt.toISOString(),
    updatedAt: document.updatedAt.toISOString(),
  };
}

/** Transport projection of LegalAcceptance (C-002, C-004, C-008). */
export interface LegalAcceptanceView {
  readonly id: string;
  readonly accountId: string;
  readonly documentType: LegalAcceptance["documentType"];
  readonly documentVersion: string;
  readonly acceptedAt: string;
  readonly createdAt: string;
}

export function projectLegalAcceptance(acceptance: LegalAcceptance): LegalAcceptanceView {
  return {
    id: acceptance.id,
    accountId: acceptance.accountId,
    documentType: acceptance.documentType,
    documentVersion: acceptance.documentVersion,
    acceptedAt: acceptance.acceptedAt.toISOString(),
    createdAt: acceptance.createdAt.toISOString(),
  };
}

/** Transport read model joining latest acceptance to current document (C-008). */
export interface LegalAcceptanceStatusView {
  readonly accepted?: LegalAcceptanceView;
  readonly currentDocument: LegalDocumentView;
  readonly requiresAcceptance: boolean;
}

export const LEGAL_DOCUMENT_TYPE_ORDER = ["terms", "privacy", "aiDisclosure"] as const;
