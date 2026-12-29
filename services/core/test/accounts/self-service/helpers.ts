import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import { createAuthRouter } from "../../../src/accounts/auth/auth-router.js";
import type { AuthService } from "../../../src/accounts/auth/auth-service.js";
import { InMemoryAuthArtifactStore } from "../../../src/accounts/auth/artifact-store.js";
import { createLegalRouter } from "../../../src/accounts/legal/legal-router.js";
import type { LegalService } from "../../../src/accounts/legal/legal-service.js";
import { createOnboardingRouter } from "../../../src/accounts/onboarding/onboarding-router.js";
import type { OnboardingService } from "../../../src/accounts/onboarding/onboarding-service.js";
import { createProvisioningRouter } from "../../../src/accounts/provisioning/provisioning-router.js";
import type { ProvisioningService } from "../../../src/accounts/provisioning/provisioning-service.js";
import {
  AccountSettingsService,
} from "../../../src/accounts/self-service/account-settings-service.js";
import {
  InMemoryEmailChangeCodeStore,
} from "../../../src/accounts/self-service/email-change-code-store.js";
import {
  EmailChangeService,
} from "../../../src/accounts/self-service/email-change-service.js";
import {
  OwnerProfileService,
} from "../../../src/accounts/self-service/owner-profile-service.js";
import {
  createSelfServiceRouter,
} from "../../../src/accounts/self-service/self-service-router.js";
import type {
  AuthenticationServiceAccountManager,
} from "../../../src/accounts/self-service/types.js";
import type { AuditLogStore } from "../../../src/audit/index.js";
import { createDatabase } from "../../../src/db/client.js";
import { runMigrations } from "../../../src/db/migrate.js";
import type { schema } from "../../../src/db/schema.js";
import type { AppEnv } from "../../../src/http/context.js";
import { buildErrorResponse, mapError } from "../../../src/http/errors.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "../../../src/http/middleware.js";
import {
  createPrivacyRouter,
} from "../../../src/privacy/privacy-router.js";
import {
  PrivacyService,
} from "../../../src/privacy/privacy-service.js";
import {
  apiRequest,
  asRecord,
  createAccountsTestStack,
  resetAccountsDatabase,
  signUpViaApi,
  type AccountsTestStack,
  type AccountsTestStackOptions,
  type TestIdentity,
} from "../helpers.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../../database-helpers.js";

export type SelfServiceTestDb = NodePgDatabase<typeof schema>;

export interface SelfServiceTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: SelfServiceTestDb;
  close(): Promise<void>;
}

/**
 * Isolated database with a small pool (max 2) so the full parallel Core
 * Service suite stays within PostgreSQL's connection limit.
 */
export async function createSelfServiceTestDatabase(): Promise<SelfServiceTestDatabase> {
  const temporary = await createTemporaryDatabase();
  await withDatabaseClient(temporary.url, async (client) => {
    await client.query(`ALTER DATABASE ${temporary.name} SET synchronous_commit TO off`);
  });
  await runMigrations({ databaseUrl: temporary.url });
  const handle = createDatabase({ databaseUrl: temporary.url }, { max: 2 });
  return {
    temporary,
    db: handle.db,
    async close(): Promise<void> {
      await handle.close();
      await temporary.drop();
    },
  };
}

export class FakeAuthenticationServiceAccountManager
  implements AuthenticationServiceAccountManager
{
  readonly emailCalls: { readonly externalSubjectId: string; readonly email: string }[] = [];
  readonly credentialCalls: {
    readonly externalSubjectId: string;
    readonly newCredential: string;
  }[] = [];
  failure: Error | undefined;

  async updateEmail(input: {
    readonly externalSubjectId: string;
    readonly email: string;
  }): Promise<void> {
    this.emailCalls.push({ externalSubjectId: input.externalSubjectId, email: input.email });
    if (this.failure !== undefined) {
      throw this.failure;
    }
  }

  async updateCredential(input: {
    readonly externalSubjectId: string;
    readonly newCredential: string;
  }): Promise<void> {
    this.credentialCalls.push({
      externalSubjectId: input.externalSubjectId,
      newCredential: input.newCredential,
    });
    if (this.failure !== undefined) {
      throw this.failure;
    }
  }
}

export interface SelfServiceStackOptions extends AccountsTestStackOptions {
  readonly emailChangeCodeGenerator?: () => string;
  readonly emailChangeCodeTtlSeconds?: number;
  readonly auditStore?: AuditLogStore;
}

/** Shared per-file test fixture handed to registered case modules. */
export interface SelfServiceTestContext {
  readonly db: SelfServiceTestDatabase;
  createStack(options?: SelfServiceStackOptions): SelfServiceStack;
}

export interface SelfServiceTestAppDependencies {
  readonly authService: AuthService;
  readonly legalService: LegalService;
  readonly provisioningService: ProvisioningService;
  readonly onboardingService: OnboardingService;
  readonly accountSettingsService: AccountSettingsService;
  readonly emailChangeService: EmailChangeService;
  readonly ownerProfileService: OwnerProfileService;
  readonly privacyService: PrivacyService;
  readonly logger: AccountsTestStack["logs"]["logger"];
}

export function createSelfServiceTestApp(
  dependencies: SelfServiceTestAppDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { logger } = dependencies;

  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route("/", createAuthRouter({ authService: dependencies.authService }));
  app.route(
    "/",
    createLegalRouter({
      legalService: dependencies.legalService,
      authenticator: dependencies.authService,
    }),
  );
  app.route(
    "/",
    createProvisioningRouter({
      provisioningService: dependencies.provisioningService,
      authenticator: dependencies.authService,
    }),
  );
  app.route(
    "/",
    createOnboardingRouter({
      onboardingService: dependencies.onboardingService,
      authenticator: dependencies.authService,
    }),
  );
  app.route(
    "/",
    createSelfServiceRouter({
      accountSettingsService: dependencies.accountSettingsService,
      emailChangeService: dependencies.emailChangeService,
      ownerProfileService: dependencies.ownerProfileService,
      authenticator: dependencies.authService,
    }),
  );
  app.route(
    "/",
    createPrivacyRouter({
      privacyService: dependencies.privacyService,
      authenticator: dependencies.authService,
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

export type SelfServiceStack = Omit<AccountsTestStack, "app"> & {
  readonly app: Hono<AppEnv>;
  readonly authAccountManager: FakeAuthenticationServiceAccountManager;
  readonly emailChangeCodes: InMemoryEmailChangeCodeStore;
  readonly accountSettingsService: AccountSettingsService;
  readonly emailChangeService: EmailChangeService;
  readonly ownerProfileService: OwnerProfileService;
  readonly privacyService: PrivacyService;
};

export function createSelfServiceTestStack(
  options: SelfServiceStackOptions,
): SelfServiceStack {
  const artifactStore = options.artifactStore ?? new InMemoryAuthArtifactStore();
  const base = createAccountsTestStack({ ...options, artifactStore });
  const authAccountManager = new FakeAuthenticationServiceAccountManager();
  const emailChangeCodes = new InMemoryEmailChangeCodeStore();
  const clock = () => base.clock.now();
  const logger = options.logger ?? base.logs.logger;

  const accountSettingsService = new AccountSettingsService({
    db: base.db,
    analytics: base.analytics.dispatcher,
    authAccountManager,
    artifactStore: base.artifactStore,
    emailChangeCodeStore: emailChangeCodes,
    logger,
    clock,
  });
  const emailChangeService = new EmailChangeService({
    db: base.db,
    emailDelivery: base.emailDelivery,
    authAccountManager,
    analytics: base.analytics.dispatcher,
    codeStore: emailChangeCodes,
    logger,
    clock,
    ...(options.emailChangeCodeGenerator === undefined
      ? {}
      : { generateCode: options.emailChangeCodeGenerator }),
    ...(options.emailChangeCodeTtlSeconds === undefined
      ? {}
      : { codeTtlSeconds: options.emailChangeCodeTtlSeconds }),
  });
  const ownerProfileService = new OwnerProfileService({ db: base.db, clock });
  const privacyService = new PrivacyService({
    db: base.db,
    analytics: base.analytics.dispatcher,
    ...(options.auditStore === undefined ? {} : { auditStore: options.auditStore }),
    logger,
    clock,
  });

  const app = createSelfServiceTestApp({
    authService: base.authService,
    legalService: base.legalService,
    provisioningService: base.provisioningService,
    onboardingService: base.onboardingService,
    accountSettingsService,
    emailChangeService,
    ownerProfileService,
    privacyService,
    logger,
  });

  return {
    ...base,
    app,
    authAccountManager,
    emailChangeCodes,
    accountSettingsService,
    emailChangeService,
    ownerProfileService,
    privacyService,
  };
}

/** Reset owner data while keeping seeded legal documents. */
export async function resetSelfServiceDatabase(db: SelfServiceTestDb): Promise<void> {
  await resetAccountsDatabase(db);
  await db.execute(sql`DELETE FROM friend_threads`);
  // Private audit storage is not an owner-scoped product entity (NFR-019).
  await db.execute(sql`DELETE FROM private.audit_records`);
}

export interface SignedUpOwner {
  readonly identity: TestIdentity;
  readonly externalSubjectId: string;
  readonly token: string;
  readonly refreshToken: string;
  readonly accountId: string;
  readonly sessionId: string;
  readonly personalAgentId: string;
  readonly email: string;
  readonly displayName: string;
}

export async function signUpOwner(
  stack: SelfServiceStack,
  overrides: {
    readonly email?: string;
    readonly displayName?: string;
    readonly locale?: string;
    readonly deviceLabel?: string;
    readonly platform?: "ios" | "android";
  } = {},
): Promise<SignedUpOwner> {
  const { identity, response } = await signUpViaApi(stack, overrides);
  if (response.status !== 201) {
    throw new Error(`Sign-up failed with status ${response.status}: ${response.text}`);
  }
  const body = asRecord(response.body);
  const account = asRecord(body.account);
  const session = asRecord(body.session);
  const personalAgent = asRecord(body.personalAgent);
  return {
    identity,
    externalSubjectId: identity.identity.externalSubjectId,
    token: body["accessToken"] as string,
    refreshToken: body["refreshToken"] as string,
    accountId: account["id"] as string,
    sessionId: session["id"] as string,
    personalAgentId: personalAgent["id"] as string,
    email: account["email"] as string,
    displayName: account["displayName"] as string,
  };
}

export async function signInOwner(
  stack: SelfServiceStack,
  identity: TestIdentity,
  overrides: {
    readonly deviceLabel?: string;
    readonly platform?: "ios" | "android";
  } = {},
): Promise<{
  readonly token: string;
  readonly refreshToken: string;
  readonly sessionId: string;
}> {
  const response = await apiRequest(stack.app, "POST", "/auth/sign-in", {
    body: {
      identityAssertion: identity.assertion,
      deviceLabel: overrides.deviceLabel ?? "Second device",
      platform: overrides.platform ?? "android",
    },
  });
  if (response.status !== 200) {
    throw new Error(`Sign-in failed with status ${response.status}: ${response.text}`);
  }
  const body = asRecord(response.body);
  if (body["status"] !== "signedIn") {
    throw new Error(`Unexpected sign-in status ${String(body["status"])}`);
  }
  return {
    token: body["accessToken"] as string,
    refreshToken: body["refreshToken"] as string,
    sessionId: asRecord(body["session"])["id"] as string,
  };
}

export {
  apiRequest,
  asRecord,
  createAccountsTestStack,
};
export type { AccountsTestStack, TestIdentity };
