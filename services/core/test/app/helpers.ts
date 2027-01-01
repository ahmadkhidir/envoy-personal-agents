import { randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import type { Hono } from "hono";

import { InMemoryAuthArtifactStore } from "../../src/accounts/auth/artifact-store.js";
import type { AuthArtifactStore } from "../../src/accounts/auth/types.js";
import { InMemoryEmailChangeCodeStore } from "../../src/accounts/self-service/email-change-code-store.js";
import type { EmailChangeCodeStore } from "../../src/accounts/self-service/types.js";
import { createApp, createCoreServices, type CoreServices } from "../../src/app.js";
import type { AnalyticsDispatcher } from "../../src/analytics/index.js";
import type { ModelGatewayConfig } from "../../src/config/index.js";
import { createDatabase, type DatabaseHandle } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import { schema } from "../../src/db/schema.js";
import type { AppEnv } from "../../src/http/context.js";
import type { Logger } from "../../src/http/logger.js";
import {
  apiRequest,
  asRecord,
  createAnalyticsCapture,
  currentLegalAcceptanceInputs,
  FakeAccountEmailDelivery,
  FakeIdentityVerifier,
  registerTestIdentity,
  TestClock,
  type AnalyticsCapture,
  type ApiRequestOptions,
  type ApiResponse,
  type TestIdentity,
} from "../accounts/helpers.js";
import { FakeAuthenticationServiceAccountManager } from "../accounts/self-service/helpers.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { RecordingPushDelivery } from "../friends/helpers.js";
import {
  FakeModelTransport,
  FakeModelUsageStore,
  testModelGatewayConfig,
} from "../model-gateway/helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";

export { apiRequest, asRecord };
export type { ApiRequestOptions, ApiResponse, TestIdentity };

export type AppTestDb = NodePgDatabase<typeof schema>;

export interface AppTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly handle: DatabaseHandle;
  readonly db: AppTestDb;
  close(): Promise<void>;
}

/** Isolated PostgreSQL 16 database migrated with both Phase 0/1 migrations. */
export async function createAppTestDatabase(): Promise<AppTestDatabase> {
  const temporary = await createTemporaryDatabase();
  await withDatabaseClient(temporary.url, async (client) => {
    await client.query(`ALTER DATABASE ${temporary.name} SET synchronous_commit TO off`);
  });
  await runMigrations({ databaseUrl: temporary.url });
  const handle = createDatabase({ databaseUrl: temporary.url }, { max: 2 });
  return {
    temporary,
    handle,
    db: handle.db,
    async close(): Promise<void> {
      await handle.close();
      await temporary.drop();
    },
  };
}

/** Reset owner data while preserving the versioned legal document seed. */
export async function resetAppDatabase(db: AppTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
  await db.execute(
    sql`DELETE FROM legal_documents WHERE id NOT IN ('legal_document_terms_v1', 'legal_document_privacy_v1', 'legal_document_ai_disclosure_v1')`,
  );
}

export interface AppTestStackOptions {
  readonly db: AppTestDb;
  readonly clock?: TestClock;
  readonly verifier?: FakeIdentityVerifier;
  readonly emailDelivery?: FakeAccountEmailDelivery;
  readonly pushDelivery?: RecordingPushDelivery;
  readonly authAccountManager?: FakeAuthenticationServiceAccountManager;
  readonly artifactStore?: AuthArtifactStore;
  readonly emailChangeCodeStore?: EmailChangeCodeStore;
  readonly logger?: Logger;
  readonly analytics?: AnalyticsCapture;
  readonly modelGatewayConfig?: ModelGatewayConfig;
  readonly modelTransport?: FakeModelTransport;
  readonly modelUsageStore?: FakeModelUsageStore;
}

export interface AppTestStack {
  readonly db: AppTestDb;
  readonly clock: TestClock;
  readonly verifier: FakeIdentityVerifier;
  readonly emailDelivery: FakeAccountEmailDelivery;
  readonly pushDelivery: RecordingPushDelivery;
  readonly authAccountManager: FakeAuthenticationServiceAccountManager;
  readonly analytics: AnalyticsCapture;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly artifactStore: AuthArtifactStore;
  readonly emailChangeCodeStore: EmailChangeCodeStore;
  readonly analyticsDispatcher: AnalyticsDispatcher;
  readonly modelTransport: FakeModelTransport;
  readonly modelUsageStore: FakeModelUsageStore;
  readonly services: CoreServices;
  readonly app: Hono<AppEnv>;
}

/**
 * Build the production app composition with deterministic provider doubles so
 * tests exercise the real createApp/createCoreServices wiring without live
 * Firebase, Resend, or FCM calls.
 */
export function createAppTestStack(options: AppTestStackOptions): AppTestStack {
  const clock = options.clock ?? new TestClock();
  const verifier = options.verifier ?? new FakeIdentityVerifier();
  const emailDelivery = options.emailDelivery ?? new FakeAccountEmailDelivery();
  const pushDelivery = options.pushDelivery ?? new RecordingPushDelivery();
  const authAccountManager =
    options.authAccountManager ?? new FakeAuthenticationServiceAccountManager();
  const analytics = options.analytics ?? createAnalyticsCapture();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const artifactStore = options.artifactStore ?? new InMemoryAuthArtifactStore();
  const emailChangeCodeStore =
    options.emailChangeCodeStore ?? new InMemoryEmailChangeCodeStore();
  const modelTransport = options.modelTransport ?? new FakeModelTransport();
  const modelUsageStore = options.modelUsageStore ?? new FakeModelUsageStore();
  const now = () => clock.now();

  const services = createCoreServices({
    db: options.db,
    identityVerifier: verifier,
    emailDelivery,
    pushDelivery,
    authAccountManager,
    analytics: analytics.dispatcher,
    logger,
    modelGatewayConfig: options.modelGatewayConfig ?? testModelGatewayConfig(),
    modelGatewayTransport: modelTransport,
    modelGatewayUsageStore: modelUsageStore,
    clock: now,
    artifactStore,
    emailChangeCodeStore,
  });
  const app = createApp({ logger, services });

  return {
    db: options.db,
    clock,
    verifier,
    emailDelivery,
    pushDelivery,
    authAccountManager,
    analytics,
    logger,
    logs,
    artifactStore,
    emailChangeCodeStore,
    analyticsDispatcher: analytics.dispatcher,
    modelTransport,
    modelUsageStore,
    services,
    app,
  };
}

export interface SignUpAppOwnerOverrides {
  readonly email?: string;
  readonly displayName?: string;
  readonly locale?: string;
  readonly deviceLabel?: string;
  readonly platform?: "ios" | "android";
}

export interface SignedUpAppOwner {
  readonly identity: TestIdentity;
  readonly token: string;
  readonly refreshToken: string;
  readonly accountId: string;
  readonly sessionId: string;
  readonly personalAgentId: string;
  readonly email: string;
  readonly displayName: string;
}

/** Sign up a fresh owner through the public C-002 route. */
export async function signUpOwner(
  stack: AppTestStack,
  overrides: SignUpAppOwnerOverrides = {},
): Promise<SignedUpAppOwner> {
  const suffix = randomUUID().slice(0, 8);
  const identity = registerTestIdentity(stack.verifier, stack.clock, {
    email: overrides.email ?? `owner-${suffix}@example.test`,
  });
  const legalAcceptances = await currentLegalAcceptanceInputs(stack.services.legalService);
  const email = overrides.email ?? `owner-${suffix}@example.test`;
  const displayName = overrides.displayName ?? `Owner ${suffix}`;
  const response = await apiRequest(stack.app, "POST", "/auth/sign-up", {
    body: {
      identityAssertion: identity.assertion,
      displayName,
      locale: overrides.locale ?? "en-US",
      ageConfirmed: true,
      legalAcceptances,
      deviceLabel: overrides.deviceLabel ?? "Test phone",
      platform: overrides.platform ?? "ios",
    },
  });
  if (response.status !== 201) {
    throw new Error(`Sign-up failed with status ${response.status}: ${response.text}`);
  }
  const body = asRecord(response.body);
  const account = asRecord(body["account"]);
  const session = asRecord(body["session"]);
  const personalAgent = asRecord(body["personalAgent"]);
  return {
    identity,
    token: body["accessToken"] as string,
    refreshToken: body["refreshToken"] as string,
    accountId: account["id"] as string,
    sessionId: session["id"] as string,
    personalAgentId: personalAgent["id"] as string,
    email: account["email"] as string,
    displayName: account["displayName"] as string,
  };
}
