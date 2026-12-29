import { randomUUID } from "node:crypto";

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
import type { PushDelivery, PushNotificationMessage, PushDeliveryReceipt } from "../../src/delivery/index.js";
import { createFriendsRouter } from "../../src/friends/friends-router.js";
import {
  createFriendsService,
  type FriendsService,
} from "../../src/friends/friends-service.js";
import type { AppEnv } from "../../src/http/context.js";
import { buildErrorResponse, mapError } from "../../src/http/errors.js";
import type { Logger } from "../../src/http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "../../src/http/middleware.js";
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

export type FriendsTestDb = NodePgDatabase<typeof schema>;

export interface FriendsTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: FriendsTestDb;
  close(): Promise<void>;
}

export async function createFriendsTestDatabase(): Promise<FriendsTestDatabase> {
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

export async function resetFriendsDatabase(db: FriendsTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
}

/** Mutable deterministic clock for ordering and source-event keys. */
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

export class RecordingPushDelivery implements PushDelivery {
  readonly messages: PushNotificationMessage[] = [];

  async send(message: PushNotificationMessage): Promise<PushDeliveryReceipt> {
    this.messages.push(message);
    return { provider: "fake", messageId: `fake-push-${this.messages.length}` };
  }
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
  stack: FriendsTestStack,
  overrides: {
    readonly email?: string;
    readonly displayName?: string;
    readonly status?: Account["status"];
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
      status: overrides.status ?? "active",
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
      deviceLabel: "Test phone",
      platform: "ios",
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

export interface FriendsTestStackOptions {
  readonly db: FriendsTestDb;
  readonly clock?: TestClock;
  readonly logger?: Logger;
  readonly analytics?: AnalyticsCapture;
  readonly pushDelivery?: RecordingPushDelivery;
}

export interface FriendsTestStack {
  readonly db: FriendsTestDb;
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly analytics: AnalyticsCapture;
  readonly pushDelivery: RecordingPushDelivery;
  readonly authenticator: FakeSessionAuthenticator;
  readonly notificationService: NotificationService;
  readonly friendsService: FriendsService;
  readonly app: Hono<AppEnv>;
}

export function createFriendsTestStack(
  options: FriendsTestStackOptions,
): FriendsTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const analytics = options.analytics ?? createAnalyticsCapture();
  const pushDelivery = options.pushDelivery ?? new RecordingPushDelivery();
  const authenticator = new FakeSessionAuthenticator();
  const notificationService = createNotificationService({
    db: options.db,
    analytics: analytics.dispatcher,
    pushDelivery,
    logger,
    clock: () => clock.now(),
  });
  const friendsService = createFriendsService({
    db: options.db,
    notificationService,
    analytics: analytics.dispatcher,
    logger,
    clock: () => clock.now(),
  });
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createFriendsRouter({
      friendsService,
      authenticator,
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
  return {
    db: options.db,
    clock,
    logger,
    logs,
    analytics,
    pushDelivery,
    authenticator,
    notificationService,
    friendsService,
    app,
  };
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

export async function inviteViaApi(
  stack: FriendsTestStack,
  inviter: TestOwner,
  email: string,
  correlationId = "corr-invite-1",
): Promise<ApiResponse> {
  return apiRequest(stack.app, "POST", "/friendships", {
    token: inviter.accessToken,
    body: { email },
    correlationId,
  });
}

export async function respondViaApi(
  stack: FriendsTestStack,
  owner: TestOwner,
  friendshipId: string,
  decision: "consent" | "decline" | "withdraw",
  correlationId = "corr-consent-1",
): Promise<ApiResponse> {
  return apiRequest(stack.app, "POST", `/friendships/${friendshipId}/consent`, {
    token: owner.accessToken,
    body: { decision },
    correlationId,
  });
}

export async function makeActiveFriends(
  stack: FriendsTestStack,
  ownerA: TestOwner,
  ownerB: TestOwner,
): Promise<string> {
  const invited = await inviteViaApi(stack, ownerA, ownerB.account.email);
  if (invited.status !== 201) {
    throw new Error(`Expected invite 201, got ${invited.status}: ${invited.text}`);
  }
  const friendshipId = asRecord(asRecord(invited.body)["friendship"])["id"] as string;
  const consent = await respondViaApi(stack, ownerB, friendshipId, "consent");
  if (consent.status !== 200) {
    throw new Error(`Expected consent 200, got ${consent.status}: ${consent.text}`);
  }
  return friendshipId;
}
