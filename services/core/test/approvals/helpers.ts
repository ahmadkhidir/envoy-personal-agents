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
import { createApprovalsRouter } from "../../src/approvals/approvals-router.js";
import {
  createApprovalsService,
  type ApprovalsService,
} from "../../src/approvals/approvals-service.js";
import { createDatabase } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import {
  accounts,
  accountSessions,
  connectedAccounts,
  connectedActions,
  friendThreads,
  ownerSessions,
  personalAgents,
  schema,
  threadParticipants,
  type Account,
  type AccountSession,
  type ConnectedAction,
  type FriendThread,
  type OwnerSession,
  type PersonalAgent,
} from "../../src/db/schema.js";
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

export type ApprovalsTestDb = NodePgDatabase<typeof schema>;

export interface ApprovalsTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: ApprovalsTestDb;
  close(): Promise<void>;
}

export async function createApprovalsTestDatabase(): Promise<ApprovalsTestDatabase> {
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

export async function resetApprovalsDatabase(db: ApprovalsTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
  await db.execute(sql`DELETE FROM private.audit_records`);
}

/** Mutable deterministic clock for ordering and timeout non-expiry checks. */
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
  stack: ApprovalsTestStack,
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

export async function createOwnerSessionFor(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  overrides: {
    readonly title?: string;
    readonly status?: OwnerSession["status"];
  } = {},
): Promise<OwnerSession> {
  const now = stack.clock.now();
  const status = overrides.status ?? "active";
  const [session] = await stack.db
    .insert(ownerSessions)
    .values({
      id: `owner-session-${randomUUID()}`,
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      title: overrides.title ?? "Plan a purchase",
      previewText: "Preview",
      status,
      deletedAt: status === "deleted" ? now : null,
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (session === undefined) {
    throw new Error("Failed to create synthetic owner session");
  }
  return session;
}

export async function createFriendThreadFor(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  overrides: {
    readonly joiningStatus?: "invited" | "confirmed" | "declined" | "left" | "blocked";
    readonly status?: FriendThread["status"];
  } = {},
): Promise<FriendThread> {
  const now = stack.clock.now();
  const status = overrides.status ?? "active";
  const [thread] = await stack.db
    .insert(friendThreads)
    .values({
      id: `thread-${randomUUID()}`,
      purpose: "Book a shared venue",
      status,
      negotiationStatus: "needsApproval",
      closedAt: status === "closed" ? now : null,
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (thread === undefined) {
    throw new Error("Failed to create synthetic friend thread");
  }
  const joiningStatus = overrides.joiningStatus ?? "confirmed";
  await stack.db.insert(threadParticipants).values({
    id: `participant-${randomUUID()}`,
    friendThreadId: thread.id,
    accountId: owner.account.id,
    personalAgentId: owner.personalAgent.id,
    joiningStatus,
    controlMode: "agentActive",
    confirmedAt: joiningStatus === "confirmed" ? now : null,
    createdAt: now,
    updatedAt: now,
  });
  return thread;
}

export async function createConnectedActionFor(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  approvalRequestId: string,
  overrides: {
    readonly actionType?: "emailSend" | "calendarCreate" | "purchase" | "other";
    readonly status?: ConnectedAction["status"];
    readonly resultSummary?: string;
    readonly createdAt?: Date;
  } = {},
): Promise<ConnectedAction> {
  const now = overrides.createdAt ?? stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const [account] = await stack.db
    .insert(connectedAccounts)
    .values({
      id: `connected-${suffix}`,
      accountId: owner.account.id,
      provider: "google",
      providerAccountLabel: "owner@example.test",
      externalAccountId: `external-${suffix}`,
      secretReference: `secret://${suffix}`,
      status: "connected",
      connectedAt: now,
      updatedAt: now,
    })
    .returning();
  if (account === undefined) {
    throw new Error("Failed to create synthetic connected account");
  }
  const actionType = overrides.actionType ?? "other";
  const status = overrides.status ?? "proposed";
  const completedAt =
    status === "executed" || status === "failed" || status === "denied" ? now : null;
  const [action] = await stack.db
    .insert(connectedActions)
    .values({
      id: `action-${suffix}`,
      connectedAccountId: account.id,
      approvalRequestId,
      personalAgentId: owner.personalAgent.id,
      actionType,
      targetSummary: "Exact action target",
      amountMinor: actionType === "purchase" ? 2500 : null,
      amountCurrency: actionType === "purchase" ? "USD" : null,
      idempotencyKey: `idem-${suffix}`,
      status,
      resultSummary: overrides.resultSummary ?? null,
      createdAt: now,
      completedAt,
    })
    .returning();
  if (action === undefined) {
    throw new Error("Failed to create synthetic connected action");
  }
  return action;
}

export interface ApprovalsTestStackOptions {
  readonly db: ApprovalsTestDb;
  readonly clock?: TestClock;
  readonly logger?: Logger;
}

export interface ApprovalsTestStack {
  readonly db: ApprovalsTestDb;
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly analytics: AnalyticsCapture;
  readonly authenticator: FakeSessionAuthenticator;
  readonly approvalsService: ApprovalsService;
  readonly app: Hono<AppEnv>;
}

export function createApprovalsTestStack(
  options: ApprovalsTestStackOptions,
): ApprovalsTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const analytics = createAnalyticsCapture();
  const authenticator = new FakeSessionAuthenticator();
  const approvalsService = createApprovalsService({
    db: options.db,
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
    createApprovalsRouter({
      approvalsService,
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
    authenticator,
    approvalsService,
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

export function listApprovals(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  query = "",
  correlationId = "corr-approvals-list",
): Promise<ApiResponse> {
  return apiRequest(stack.app, "GET", `/approvals${query}`, {
    token: owner.accessToken,
    correlationId,
  });
}

export function getApproval(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  approvalRequestId: string,
  correlationId = "corr-approvals-get",
): Promise<ApiResponse> {
  return apiRequest(
    stack.app,
    "GET",
    `/approvals/${encodeURIComponent(approvalRequestId)}`,
    {
      token: owner.accessToken,
      correlationId,
    },
  );
}

export function decideApprovalRequest(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  approvalRequestId: string,
  body: unknown,
  correlationId = "corr-approvals-decide",
): Promise<ApiResponse> {
  return apiRequest(
    stack.app,
    "PATCH",
    `/approvals/${encodeURIComponent(approvalRequestId)}`,
    {
      token: owner.accessToken,
      body,
      correlationId,
    },
  );
}
