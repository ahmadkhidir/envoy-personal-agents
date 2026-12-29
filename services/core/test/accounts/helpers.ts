import { randomBytes, randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import {
  createAnalyticsDispatcher,
  type AnalyticsDispatchRecord,
  type AnalyticsDispatcher,
} from "../../src/analytics/index.js";
import { createAuthRouter } from "../../src/accounts/auth/auth-router.js";
import {
  AuthService,
  type AuthServiceDependencies,
} from "../../src/accounts/auth/auth-service.js";
import { InMemoryAuthArtifactStore } from "../../src/accounts/auth/artifact-store.js";
import type {
  AuthArtifactStore,
  AuthPlatform,
  AuthSecurityPolicy,
  IdentityAssertionVerifier,
  PersonalAgentProvisioner,
  VerifiedIdentity,
} from "../../src/accounts/auth/types.js";
import { createLegalRouter } from "../../src/accounts/legal/legal-router.js";
import {
  createLegalService,
  type LegalService,
} from "../../src/accounts/legal/legal-service.js";
import { createOnboardingRouter } from "../../src/accounts/onboarding/onboarding-router.js";
import {
  createOnboardingService,
  type OnboardingService,
} from "../../src/accounts/onboarding/onboarding-service.js";
import { createProvisioningRouter } from "../../src/accounts/provisioning/provisioning-router.js";
import {
  createProvisioningService,
  type ProvisioningService,
} from "../../src/accounts/provisioning/provisioning-service.js";
import { createDatabase } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import { schema } from "../../src/db/schema.js";
import {
  DeliveryError,
  type EmailDelivery,
  type EmailDeliveryReceipt,
  type MfaCodeEmailInput,
} from "../../src/delivery/index.js";
import type { AppEnv } from "../../src/http/context.js";
import { buildErrorResponse, mapError } from "../../src/http/errors.js";
import type { Logger } from "../../src/http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "../../src/http/middleware.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";

export type AccountsTestDb = NodePgDatabase<typeof schema>;

export interface AccountsTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: AccountsTestDb;
  close(): Promise<void>;
}

export async function createAccountsTestDatabase(): Promise<AccountsTestDatabase> {
  const temporary = await createTemporaryDatabase();
  // Test-only speed: avoid fsync stalls on temporary databases (no durability needed).
  await withDatabaseClient(temporary.url, async (client) => {
    await client.query(`ALTER DATABASE ${temporary.name} SET synchronous_commit TO off`);
  });
  await runMigrations({ databaseUrl: temporary.url });
  const handle = createDatabase({ databaseUrl: temporary.url });
  return {
    temporary,
    db: handle.db,
    async close(): Promise<void> {
      await handle.close();
      await temporary.drop();
    },
  };
}

export async function resetAccountsDatabase(db: AccountsTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
  await db.execute(
    sql`DELETE FROM legal_documents WHERE id NOT IN ('legal_document_terms_v1', 'legal_document_privacy_v1', 'legal_document_ai_disclosure_v1')`,
  );
}

/** Mutable deterministic clock for expiry, idle timeout, and lockout tests. */
export class TestClock {
  private currentMs: number;

  constructor(initialIso = "2026-12-29T12:00:00.000Z") {
    this.currentMs = new Date(initialIso).getTime();
  }

  now(): Date {
    return new Date(this.currentMs);
  }

  advanceSeconds(seconds: number): void {
    this.currentMs += seconds * 1000;
  }
}

/** Deterministic provider-neutral identity verifier; no live provider calls. */
export class FakeIdentityVerifier implements IdentityAssertionVerifier {
  private readonly entries = new Map<
    string,
    { readonly identity?: VerifiedIdentity; readonly error?: Error }
  >();

  register(assertion: string, identity: VerifiedIdentity): void {
    this.entries.set(assertion, { identity });
  }

  fail(assertion: string, error: Error): void {
    this.entries.set(assertion, { error });
  }

  async verify(assertion: string): Promise<VerifiedIdentity> {
    const entry = this.entries.get(assertion);
    if (entry === undefined) {
      throw new Error("Unknown synthetic assertion");
    }
    if (entry.error !== undefined) {
      throw entry.error;
    }
    if (entry.identity === undefined) {
      throw new Error("Missing synthetic identity");
    }
    return entry.identity;
  }
}

export class FakeAccountEmailDelivery implements EmailDelivery {
  readonly mfaMessages: MfaCodeEmailInput[] = [];
  readonly emailChangeMessages: {
    readonly to: string;
    readonly code: string;
    readonly expiresInMinutes?: number;
  }[] = [];
  failure: DeliveryError | Error | undefined;

  async sendMfaCode(input: MfaCodeEmailInput): Promise<EmailDeliveryReceipt> {
    if (this.failure !== undefined) {
      throw this.failure;
    }
    this.mfaMessages.push(input);
    return {
      provider: "fake",
      kind: "mfa_code",
      messageId: `fake-mfa-${this.mfaMessages.length}`,
    };
  }

  async sendEmailChangeVerificationCode(input: {
    readonly to: string;
    readonly code: string;
    readonly expiresInMinutes?: number;
  }): Promise<EmailDeliveryReceipt> {
    if (this.failure !== undefined) {
      throw this.failure;
    }
    this.emailChangeMessages.push(input);
    return {
      provider: "fake",
      kind: "email_change_verification_code",
      messageId: `fake-change-${this.emailChangeMessages.length}`,
    };
  }
}

export interface AnalyticsCapture {
  readonly dispatcher: AnalyticsDispatcher;
  readonly records: AnalyticsDispatchRecord[];
}

export function createAnalyticsCapture(): AnalyticsCapture {
  const records: AnalyticsDispatchRecord[] = [];
  const dispatcher = createAnalyticsDispatcher({
    sink: {
      write(record) {
        records.push(record);
      },
    },
  });
  return { dispatcher, records };
}

export interface TestIdentity {
  readonly assertion: string;
  readonly identity: VerifiedIdentity;
}

export function registerTestIdentity(
  verifier: FakeIdentityVerifier,
  clock: TestClock,
  overrides: {
    readonly externalSubjectId?: string;
    readonly email?: string;
    readonly emailVerified?: boolean;
    readonly provider?: string;
  } = {},
): TestIdentity {
  const assertion = `test-assertion-${randomBytes(12).toString("base64url")}`;
  const now = clock.now();
  const identity: VerifiedIdentity = {
    externalSubjectId: overrides.externalSubjectId ?? `subject-${randomUUID()}`,
    email: overrides.email ?? `owner-${randomUUID().slice(0, 8)}@example.test`,
    emailVerified: overrides.emailVerified ?? true,
    provider: overrides.provider ?? "firebase",
    issuedAt: now,
    expiresAt: new Date(now.getTime() + 60 * 60 * 1000),
  };
  verifier.register(assertion, identity);
  return { assertion, identity };
}

export interface AccountsTestStackOptions {
  readonly db: AccountsTestDb;
  readonly clock?: TestClock;
  readonly verifier?: FakeIdentityVerifier;
  readonly emailDelivery?: FakeAccountEmailDelivery;
  readonly analytics?: AnalyticsCapture;
  readonly logger?: Logger;
  readonly artifactStore?: AuthArtifactStore;
  readonly policy?: Partial<AuthSecurityPolicy>;
  readonly provisioner?: PersonalAgentProvisioner;
}

export interface AccountsTestStack {
  readonly db: AccountsTestDb;
  readonly clock: TestClock;
  readonly verifier: FakeIdentityVerifier;
  readonly emailDelivery: FakeAccountEmailDelivery;
  readonly analytics: AnalyticsCapture;
  readonly logs: CapturedLogs;
  readonly artifactStore: AuthArtifactStore;
  readonly legalService: LegalService;
  readonly provisioningService: ProvisioningService;
  readonly authService: AuthService;
  readonly onboardingService: OnboardingService;
  readonly app: Hono<AppEnv>;
}

export function createAccountsTestStack(
  options: AccountsTestStackOptions,
): AccountsTestStack {
  const clock = options.clock ?? new TestClock();
  const verifier = options.verifier ?? new FakeIdentityVerifier();
  const emailDelivery = options.emailDelivery ?? new FakeAccountEmailDelivery();
  const analytics = options.analytics ?? createAnalyticsCapture();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const artifactStore = options.artifactStore ?? new InMemoryAuthArtifactStore();
  const now = () => clock.now();

  const legalService = createLegalService({
    db: options.db,
    analytics: analytics.dispatcher,
    logger,
    clock: now,
  });
  const provisioningService = createProvisioningService({
    db: options.db,
    legalService,
    analytics: analytics.dispatcher,
    logger,
    clock: now,
  });
  const authDependencies: AuthServiceDependencies = {
    db: options.db,
    identityVerifier: verifier,
    emailDelivery,
    legalService,
    provisioner: options.provisioner ?? provisioningService,
    analytics: analytics.dispatcher,
    artifactStore,
    logger,
    clock: now,
    ...(options.policy === undefined ? {} : { policy: options.policy }),
  };
  const authService = new AuthService(authDependencies);
  const onboardingService = createOnboardingService({
    db: options.db,
    legalService,
    analytics: analytics.dispatcher,
    logger,
    clock: now,
  });

  const app = createAccountsTestApp({
    authService,
    legalService,
    provisioningService,
    onboardingService,
    logger,
  });

  return {
    db: options.db,
    clock,
    verifier,
    emailDelivery,
    analytics,
    logs,
    artifactStore,
    legalService,
    provisioningService,
    authService,
    onboardingService,
    app,
  };
}

export interface TestAppDependencies {
  readonly authService: AuthService;
  readonly legalService: LegalService;
  readonly provisioningService: ProvisioningService;
  readonly onboardingService: OnboardingService;
  readonly logger: Logger;
}

export function createAccountsTestApp(dependencies: TestAppDependencies): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { authService, logger } = dependencies;

  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route("/", createAuthRouter({ authService }));
  app.route(
    "/",
    createLegalRouter({ legalService: dependencies.legalService, authenticator: authService }),
  );
  app.route(
    "/",
    createProvisioningRouter({
      provisioningService: dependencies.provisioningService,
      authenticator: authService,
    }),
  );
  app.route(
    "/",
    createOnboardingRouter({
      onboardingService: dependencies.onboardingService,
      authenticator: authService,
    }),
  );

  app.onError((error, c) => {
    const mapped = mapError(error);
    const valid = (c.get("correlationValid") as boolean | undefined) ?? false;
    const body = buildErrorResponse(
      mapped,
      valid ? (c.get("correlationId") as string | undefined) : undefined,
    );
    return c.json(body, mapped.status);
  });

  return app;
}

export interface ApiRequestOptions {
  readonly body?: unknown;
  readonly rawBody?: string;
  readonly token?: string;
  readonly correlationId?: string;
}

export interface ApiResponse {
  readonly status: number;
  readonly body: unknown;
  readonly text: string;
  readonly headers: Headers;
}

export async function apiRequest(
  app: Hono<AppEnv>,
  method: string,
  path: string,
  options: ApiRequestOptions = {},
): Promise<ApiResponse> {
  const headers: Record<string, string> = {
    "X-Correlation-Id": options.correlationId ?? `corr-${randomUUID()}`,
  };
  let body: string | undefined;
  if (options.rawBody !== undefined) {
    body = options.rawBody;
    headers["Content-Type"] = "application/json";
  } else if (options.body !== undefined) {
    body = JSON.stringify(options.body);
    headers["Content-Type"] = "application/json";
  }
  if (options.token !== undefined) {
    headers["Authorization"] = `Bearer ${options.token}`;
  }

  const response = await app.request(path, {
    method,
    headers,
    ...(body === undefined ? {} : { body }),
  });
  const text = await response.text();
  let parsed: unknown = undefined;
  if (text.trim().length > 0) {
    try {
      parsed = JSON.parse(text) as unknown;
    } catch {
      parsed = text;
    }
  }
  return { status: response.status, body: parsed, text, headers: response.headers };
}

export interface LegalAcceptanceInput {
  readonly documentType: "terms" | "privacy" | "aiDisclosure";
  readonly documentVersion: string;
}

export async function currentLegalAcceptanceInputs(
  legalService: LegalService,
): Promise<LegalAcceptanceInput[]> {
  const documents = await legalService.listCurrentDocuments();
  return documents.map((document) => ({
    documentType: document.documentType,
    documentVersion: document.version,
  }));
}

export interface SignUpApiOverrides {
  readonly externalSubjectId?: string;
  readonly email?: string;
  readonly emailVerified?: boolean;
  readonly provider?: string;
  readonly displayName?: string;
  readonly locale?: string;
  readonly ageConfirmed?: boolean;
  readonly legalAcceptances?: readonly LegalAcceptanceInput[];
  readonly deviceLabel?: string;
  readonly platform?: AuthPlatform;
  readonly correlationId?: string;
}

export async function signUpViaApi(
  stack: AccountsTestStack,
  overrides: SignUpApiOverrides = {},
): Promise<{
  readonly identity: TestIdentity;
  readonly response: ApiResponse;
  readonly payload: {
    readonly identityAssertion: string;
    readonly displayName: string;
    readonly locale: string;
    readonly ageConfirmed: boolean;
    readonly legalAcceptances: readonly LegalAcceptanceInput[];
    readonly deviceLabel: string;
    readonly platform: AuthPlatform;
  };
}> {
  const identity = registerTestIdentity(stack.verifier, stack.clock, {
    ...(overrides.externalSubjectId === undefined
      ? {}
      : { externalSubjectId: overrides.externalSubjectId }),
    ...(overrides.email === undefined ? {} : { email: overrides.email }),
    ...(overrides.emailVerified === undefined
      ? {}
      : { emailVerified: overrides.emailVerified }),
    ...(overrides.provider === undefined ? {} : { provider: overrides.provider }),
  });
  const legalAcceptances =
    overrides.legalAcceptances ??
    (await currentLegalAcceptanceInputs(stack.legalService));
  const payload = {
    identityAssertion: identity.assertion,
    displayName: overrides.displayName ?? "Maya Owner",
    locale: overrides.locale ?? "en-US",
    ageConfirmed: overrides.ageConfirmed ?? true,
    legalAcceptances,
    deviceLabel: overrides.deviceLabel ?? "Maya's phone",
    platform: overrides.platform ?? ("ios" as const),
  };
  const response = await apiRequest(stack.app, "POST", "/auth/sign-up", {
    body: payload,
    ...(overrides.correlationId === undefined
      ? {}
      : { correlationId: overrides.correlationId }),
  });
  return { identity, response, payload };
}

export function asRecord(value: unknown): Record<string, unknown> {
  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    throw new Error("Expected an object response body.");
  }
  return value as Record<string, unknown>;
}
