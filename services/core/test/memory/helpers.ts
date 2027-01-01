import { randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import type {
  AuthenticatedOwner,
  SessionAuthenticator,
} from "../../src/accounts/auth/types.js";
import { createDatabase } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import {
  accounts,
  accountSessions,
  ownerSessions,
  personalAgents,
  schema,
  type Account,
  type AccountSession,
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
  createMemoryRouter,
  createMemoryService,
  type MemoryService,
} from "../../src/memory/index.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs } from "../helpers.js";

export type MemoryTestDb = NodePgDatabase<typeof schema>;

export interface MemoryTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: MemoryTestDb;
  close(): Promise<void>;
}

export async function createMemoryTestDatabase(): Promise<MemoryTestDatabase> {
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

export async function resetMemoryDatabase(db: MemoryTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
}

/** Deterministic clock for confirmation, correction, and deletion timestamps. */
export class TestClock {
  private currentMs: number;

  constructor(initialIso = "2026-12-29T12:00:00.000Z") {
    this.currentMs = new Date(initialIso).getTime();
  }

  now(): Date {
    return new Date(this.currentMs);
  }

  advanceSeconds(seconds: number): void {
    this.currentMs += seconds * 1_000;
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

export async function createOwner(stack: MemoryTestStack): Promise<TestOwner> {
  const now = stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `acc-${suffix}`;
  const [account] = await stack.db
    .insert(accounts)
    .values({
      id: accountId,
      externalSubjectId: `subject-${suffix}`,
      email: `owner-${suffix}@example.test`,
      emailVerifiedAt: now,
      ageConfirmedAt: now,
      mfaEnabled: false,
      displayName: `Owner ${suffix}`,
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

export async function createOwnerSession(
  stack: MemoryTestStack,
  owner: TestOwner,
): Promise<OwnerSession> {
  const now = stack.clock.now();
  const [session] = await stack.db
    .insert(ownerSessions)
    .values({
      id: `os-${randomUUID()}`,
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      title: "Owner session",
      previewText: "",
      status: "active",
      createdAt: now,
      updatedAt: now,
    })
    .returning();
  if (session === undefined) {
    throw new Error("Failed to create synthetic owner session");
  }
  return session;
}

export interface MemoryTestStackOptions {
  readonly db: MemoryTestDb;
  readonly clock?: TestClock;
}

export interface MemoryTestStack {
  readonly db: MemoryTestDb;
  readonly clock: TestClock;
  readonly logs: ReturnType<typeof captureLogs>;
  readonly authenticator: FakeSessionAuthenticator;
  readonly service: MemoryService;
  readonly app: Hono<AppEnv>;
}

export function createMemoryTestStack(options: MemoryTestStackOptions): MemoryTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const authenticator = new FakeSessionAuthenticator();
  const service = createMemoryService({
    db: options.db,
    clock: () => clock.now(),
  });
  const app = createMemoryTestApp({
    memoryService: service,
    authenticator,
    logger: logs.logger,
  });
  return {
    db: options.db,
    clock,
    logs,
    authenticator,
    service,
    app,
  };
}

export interface MemoryTestAppDependencies {
  readonly memoryService: MemoryService;
  readonly authenticator: SessionAuthenticator;
  readonly logger: Logger;
}

export function createMemoryTestApp(
  dependencies: MemoryTestAppDependencies,
): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(dependencies.logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createMemoryRouter({
      memoryService: dependencies.memoryService,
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
  if (options.body !== undefined) {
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

export function listMemories(
  stack: MemoryTestStack,
  owner: TestOwner,
  query = "",
): Promise<ApiResponse> {
  return apiRequest(stack.app, "GET", `/memories${query}`, {
    token: owner.accessToken,
  });
}

export function postMemory(
  stack: MemoryTestStack,
  owner: TestOwner,
  body: unknown,
): Promise<ApiResponse> {
  return apiRequest(stack.app, "POST", "/memories", {
    token: owner.accessToken,
    body,
  });
}

export function patchMemory(
  stack: MemoryTestStack,
  owner: TestOwner,
  memoryId: string,
  body: unknown,
): Promise<ApiResponse> {
  return apiRequest(stack.app, "PATCH", `/memories/${memoryId}`, {
    token: owner.accessToken,
    body,
  });
}

export function deleteMemory(
  stack: MemoryTestStack,
  owner: TestOwner,
  memoryId: string,
): Promise<ApiResponse> {
  return apiRequest(stack.app, "DELETE", `/memories/${memoryId}`, {
    token: owner.accessToken,
  });
}
