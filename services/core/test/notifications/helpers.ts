import { generateKeyPairSync, randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import {
  createAnalyticsDispatcher,
  type AnalyticsDispatchRecord,
  type AnalyticsDispatcher,
} from "../../src/analytics/index.js";
import type {
  AuthenticatedOwner,
  SessionAuthenticator,
} from "../../src/accounts/auth/types.js";
import { createDatabase } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import {
  accounts,
  accountSessions,
  personalAgents,
  schema,
  type Account,
  type AccountSession,
  type PersonalAgent,
} from "../../src/db/schema.js";
import type { DevicePlatform } from "../../src/notifications/contracts.js";
import {
  createPushDelivery,
  type PushDelivery,
  type PushTransport,
  type PushTransportMessage,
  type PushTransportResult,
} from "../../src/delivery/index.js";
import type { AppEnv } from "../../src/http/context.js";
import { buildErrorResponse, mapError } from "../../src/http/errors.js";
import type { Logger } from "../../src/http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "../../src/http/middleware.js";
import { createNotificationRouter } from "../../src/notifications/notification-router.js";
import {
  createNotificationService,
  type NotificationService,
} from "../../src/notifications/notification-service.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";

export type NotificationsTestDb = NodePgDatabase<typeof schema>;

export interface NotificationsTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: NotificationsTestDb;
  close(): Promise<void>;
}

export async function createNotificationsTestDatabase(): Promise<NotificationsTestDatabase> {
  const temporary = await createTemporaryDatabase();
  await withDatabaseClient(temporary.url, async (client) => {
    await client.query(`ALTER DATABASE ${temporary.name} SET synchronous_commit TO off`);
  });
  await runMigrations({ databaseUrl: temporary.url });
  // Keep the test pool small so the full parallel suite stays well under
  // PostgreSQL's default connection limit.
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

export async function resetNotificationsDatabase(db: NotificationsTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
}

/** Mutable deterministic clock for ordering, pagination, and refresh tests. */
export class TestClock {
  private currentMs: number;

  constructor(initialIso = "2026-12-29T12:00:00.000Z") {
    this.currentMs = new Date(initialIso).getTime();
  }

  now(): Date {
    return new Date(this.currentMs);
  }

  advanceMilliseconds(milliseconds: number): void {
    this.currentMs += milliseconds;
  }

  advanceSeconds(seconds: number): void {
    this.advanceMilliseconds(seconds * 1_000);
  }
}

/**
 * Deterministic Push Notification Service transport double with an optional
 * hook so tests can observe database state at the moment push is attempted.
 * No live network call is made anywhere in this suite.
 */
export class RecordingPushTransport implements PushTransport {
  readonly messages: PushTransportMessage[] = [];
  failure: Error | undefined;
  onSend: ((message: PushTransportMessage) => void | Promise<void>) | undefined;

  async send(message: PushTransportMessage): Promise<PushTransportResult> {
    this.messages.push(message);
    if (this.onSend !== undefined) {
      await this.onSend(message);
    }
    if (this.failure !== undefined) {
      throw this.failure;
    }
    return { messageId: `fake-push-${this.messages.length}` };
  }
}

const { privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2_048,
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});

const testPushConfig = {
  provider: "fcm" as const,
  projectId: "envoy-test",
  clientEmail: "firebase-adminsdk@envoy-test.iam.gserviceaccount.com",
  privateKey,
};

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

export class FakeSessionAuthenticator implements SessionAuthenticator {
  private readonly owners = new Map<string, AuthenticatedOwner>();

  register(token: string, owner: AuthenticatedOwner): void {
    this.owners.set(token, owner);
  }

  async authenticate(accessToken: string): Promise<AuthenticatedOwner> {
    const owner = this.owners.get(accessToken);
    if (owner === undefined) {
      throw new Error("Unknown synthetic access token");
    }
    return owner;
  }
}

export interface TestOwner {
  readonly account: Account;
  readonly personalAgent: PersonalAgent;
  readonly session: AccountSession;
  readonly accessToken: string;
}

export async function createOwner(
  stack: NotificationsTestStack,
  overrides: {
    readonly email?: string;
    readonly displayName?: string;
    readonly platform?: DevicePlatform;
    readonly deviceLabel?: string;
  } = {},
): Promise<TestOwner> {
  const now = stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `acc-${suffix}`;
  const [account] = await stack.db
    .insert(accounts)
    .values({
      id: accountId,
      externalSubjectId: `subject-${suffix}`,
      email: overrides.email ?? `owner-${suffix}@example.test`,
      emailVerifiedAt: now,
      ageConfirmedAt: now,
      mfaEnabled: false,
      displayName: overrides.displayName ?? `Owner ${suffix}`,
      status: "active",
      locale: "en-US",
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (account === undefined) {
    throw new Error("Failed to create synthetic owner account");
  }

  const [personalAgent] = await stack.db
    .insert(personalAgents)
    .values({
      id: `agent-${suffix}`,
      accountId,
      status: "active",
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (personalAgent === undefined) {
    throw new Error("Failed to create synthetic personal agent");
  }

  const [session] = await stack.db
    .insert(accountSessions)
    .values({
      id: `session-${suffix}`,
      accountId,
      deviceLabel: overrides.deviceLabel ?? "Test phone",
      platform: overrides.platform ?? "ios",
      lastActiveAt: now,
      status: "active",
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (session === undefined) {
    throw new Error("Failed to create synthetic account session");
  }

  const accessToken = `envoy_at_${randomUUID()}`;
  stack.authenticator.register(accessToken, {
    accountId,
    account,
    session,
    personalAgent,
  });
  return { account, personalAgent, session, accessToken };
}

export interface NotificationsTestStackOptions {
  readonly db: NotificationsTestDb;
  readonly clock?: TestClock;
  readonly logger?: Logger;
  readonly analytics?: AnalyticsCapture;
  readonly pushTransport?: RecordingPushTransport;
  readonly pushDelivery?: PushDelivery;
}

export interface NotificationsTestStack {
  readonly db: NotificationsTestDb;
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly analytics: AnalyticsCapture;
  readonly pushTransport: RecordingPushTransport;
  readonly pushDelivery: PushDelivery;
  readonly authenticator: FakeSessionAuthenticator;
  readonly service: NotificationService;
  readonly app: Hono<AppEnv>;
}

export function createNotificationsTestStack(
  options: NotificationsTestStackOptions,
): NotificationsTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const analytics = options.analytics ?? createAnalyticsCapture();
  const pushTransport = options.pushTransport ?? new RecordingPushTransport();
  const pushDelivery =
    options.pushDelivery ??
    createPushDelivery(testPushConfig, {
      transport: pushTransport,
      logger,
    });
  const authenticator = new FakeSessionAuthenticator();
  const service = createNotificationService({
    db: options.db,
    analytics: analytics.dispatcher,
    pushDelivery,
    logger,
    clock: () => clock.now(),
  });
  const app = createNotificationsTestApp({
    notificationService: service,
    authenticator,
    logger,
  });
  return {
    db: options.db,
    clock,
    logger,
    logs,
    analytics,
    pushTransport,
    pushDelivery,
    authenticator,
    service,
    app,
  };
}

export interface NotificationsTestAppDependencies {
  readonly notificationService: NotificationService;
  readonly authenticator: SessionAuthenticator;
  readonly logger: Logger;
}

export function createNotificationsTestApp(
  dependencies: NotificationsTestAppDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(dependencies.logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createNotificationRouter({
      notificationService: dependencies.notificationService,
      authenticator: dependencies.authenticator,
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
  let parsed: unknown;
  if (text.trim().length > 0) {
    try {
      parsed = JSON.parse(text) as unknown;
    } catch {
      parsed = text;
    }
  }
  return { status: response.status, body: parsed, text, headers: response.headers };
}

export function asRecord(value: unknown): Record<string, unknown> {
  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    throw new Error("Expected an object response body.");
  }
  return value as Record<string, unknown>;
}
