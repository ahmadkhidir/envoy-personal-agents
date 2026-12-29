import { randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import {
  createAnalyticsDispatcher,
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
  actionLogEntries,
  friendThreads,
  friendships,
  ownerSessions,
  personalAgents,
  schema,
  sessionMessages,
  threadMessages,
  threadParticipants,
  type Account,
  type AccountSession,
  type ActionLogEntry,
  type FriendThread,
  type Friendship,
  type OwnerSession,
  type PersonalAgent,
  type SessionMessage,
  type ThreadMessage,
} from "../../src/db/schema.js";
import type {
  PushDelivery,
  PushDeliveryReceipt,
  PushNotificationMessage,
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
  createNotificationService,
  type NotificationService,
} from "../../src/notifications/notification-service.js";
import { createSafetyRouter } from "../../src/safety/safety-router.js";
import {
  createSafetyService,
  type SafetyService,
} from "../../src/safety/safety-service.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";

export type SafetyTestDb = NodePgDatabase<typeof schema>;

export interface SafetyTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: SafetyTestDb;
  close(): Promise<void>;
}

export async function createSafetyTestDatabase(): Promise<SafetyTestDatabase> {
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

export async function resetSafetyDatabase(db: SafetyTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
}

/** Mutable deterministic clock for newest-first ordering and closure times. */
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
  stack: SafetyTestStack,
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

export async function createFriendshipBetween(
  stack: SafetyTestStack,
  first: TestOwner,
  second: TestOwner,
): Promise<Friendship> {
  const [accountAId, accountBId] =
    first.account.id < second.account.id
      ? [first.account.id, second.account.id]
      : [second.account.id, first.account.id];
  const now = stack.clock.now();
  const [friendship] = await stack.db
    .insert(friendships)
    .values({
      id: `friendship-${randomUUID()}`,
      accountAId,
      accountBId,
      accountAConsentStatus: "consented",
      accountBConsentStatus: "consented",
      blockedByAccountId: null,
      status: "active",
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (friendship === undefined) {
    throw new Error("Failed to create synthetic friendship");
  }
  return friendship;
}

export async function createThreadForOwners(
  stack: SafetyTestStack,
  participants: readonly TestOwner[],
  options: {
    readonly confirmedAt?: Date;
    readonly purpose?: string;
    readonly status?: FriendThread["status"];
  } = {},
): Promise<{ readonly thread: FriendThread; readonly confirmedAt: Date }> {
  const now = stack.clock.now();
  const confirmedAt =
    options.confirmedAt ?? new Date(now.getTime() - 60_000);
  const status = options.status ?? "active";
  const [thread] = await stack.db
    .insert(friendThreads)
    .values({
      id: `thread-${randomUUID()}`,
      purpose: options.purpose ?? "Plan a weekend hike",
      status,
      negotiationStatus: "confirmed",
      closedAt: status === "closed" ? now : null,
      createdAt: confirmedAt,
      updatedAt: now,
    })
    .returning();
  if (thread === undefined) {
    throw new Error("Failed to create synthetic friend thread");
  }

  for (const owner of participants) {
    await stack.db.insert(threadParticipants).values({
      id: `participant-${randomUUID()}`,
      friendThreadId: thread.id,
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      joiningStatus: "confirmed",
      controlMode: "agentActive",
      confirmedAt,
      createdAt: confirmedAt,
      updatedAt: confirmedAt,
    });
  }
  return { thread, confirmedAt };
}

export async function createThreadMessage(
  stack: SafetyTestStack,
  threadId: string,
  sender: TestOwner,
  options: {
    readonly body?: string;
    readonly createdAt?: Date;
    readonly senderKind?: "owner" | "personalAgent";
  } = {},
): Promise<ThreadMessage> {
  const senderKind = options.senderKind ?? "personalAgent";
  const createdAt = options.createdAt ?? stack.clock.now();
  const [message] = await stack.db
    .insert(threadMessages)
    .values({
      id: `message-${randomUUID()}`,
      friendThreadId: threadId,
      senderKind,
      senderAccountId: sender.account.id,
      senderPersonalAgentId:
        senderKind === "personalAgent" ? sender.personalAgent.id : null,
      body: options.body ?? "I can meet at 10:00.",
      createdAt,
    })
    .returning();
  if (message === undefined) {
    throw new Error("Failed to create synthetic thread message");
  }
  return message;
}

export async function createActionLogEntry(
  stack: SafetyTestStack,
  owner: TestOwner,
  overrides: {
    readonly summary?: string;
    readonly friendThreadId?: string;
  } = {},
): Promise<ActionLogEntry> {
  const now = stack.clock.now();
  const [entry] = await stack.db
    .insert(actionLogEntries)
    .values({
      id: `action-${randomUUID()}`,
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      actorKind: "personalAgent",
      friendThreadId: overrides.friendThreadId ?? null,
      summary: overrides.summary ?? "Sent a scheduling email.",
      outcome: "completed",
      undoStatus: "notApplicable",
      createdAt: now,
    })
    .returning();
  if (entry === undefined) {
    throw new Error("Failed to create synthetic action log entry");
  }
  return entry;
}

export async function createOwnerSessionWithMessage(
  stack: SafetyTestStack,
  owner: TestOwner,
  body: string,
): Promise<{ readonly session: OwnerSession; readonly message: SessionMessage }> {
  const now = stack.clock.now();
  const [session] = await stack.db
    .insert(ownerSessions)
    .values({
      id: `owner-session-${randomUUID()}`,
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      title: "Private owner session",
      previewText: body.slice(0, 200),
      status: "active",
      deletedAt: null,
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (session === undefined) {
    throw new Error("Failed to create synthetic owner session");
  }
  const [message] = await stack.db
    .insert(sessionMessages)
    .values({
      id: `session-message-${randomUUID()}`,
      ownerSessionId: session.id,
      senderKind: "personalAgent",
      senderAccountId: owner.account.id,
      senderPersonalAgentId: owner.personalAgent.id,
      body,
      createdAt: now,
    })
    .returning();
  if (message === undefined) {
    throw new Error("Failed to create synthetic session message");
  }
  return { session, message };
}

export interface SafetyTestStackOptions {
  readonly db: SafetyTestDb;
  readonly clock?: TestClock;
  readonly logger?: Logger;
  readonly pushDelivery?: RecordingPushDelivery;
}

export interface SafetyTestStack {
  readonly db: SafetyTestDb;
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly pushDelivery: RecordingPushDelivery;
  readonly authenticator: FakeSessionAuthenticator;
  readonly notificationService: NotificationService;
  readonly safetyService: SafetyService;
  readonly app: Hono<AppEnv>;
}

export function createSafetyTestStack(
  options: SafetyTestStackOptions,
): SafetyTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const pushDelivery = options.pushDelivery ?? new RecordingPushDelivery();
  const analytics: AnalyticsDispatcher = createAnalyticsDispatcher({
    sink: { write() {} },
  });
  const authenticator = new FakeSessionAuthenticator();
  const notificationService = createNotificationService({
    db: options.db,
    analytics,
    pushDelivery,
    logger,
    clock: () => clock.now(),
  });
  const safetyService = createSafetyService({
    db: options.db,
    notificationService,
    clock: () => clock.now(),
  });
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createSafetyRouter({
      safetyService,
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
    pushDelivery,
    authenticator,
    notificationService,
    safetyService,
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

export function postSafetyReport(
  stack: SafetyTestStack,
  owner: TestOwner,
  body: unknown,
  correlationId = "corr-safety-report",
): Promise<ApiResponse> {
  return apiRequest(stack.app, "POST", "/safety-reports", {
    token: owner.accessToken,
    body,
    correlationId,
  });
}

export function listSafetyReports(
  stack: SafetyTestStack,
  owner: TestOwner,
): Promise<ApiResponse> {
  return apiRequest(stack.app, "GET", "/safety-reports", {
    token: owner.accessToken,
    correlationId: "corr-safety-list",
  });
}
