import { randomUUID } from "node:crypto";

import { sql } from "drizzle-orm";
import type { NodePgDatabase } from "drizzle-orm/node-postgres";
import { Hono } from "hono";

import type {
  AuthenticatedOwner,
  SessionAuthenticator,
} from "../../src/accounts/auth/types.js";
import {
  createControlsRouter,
} from "../../src/controls/controls-router.js";
import {
  createControlsService,
  type ControlsService,
} from "../../src/controls/controls-service.js";
import { createDatabase } from "../../src/db/client.js";
import { runMigrations } from "../../src/db/migrate.js";
import {
  accounts,
  accountSessions,
  friendGroupMembers,
  friendGroups,
  personalAgents,
  schema,
  type Account,
  type AccountSession,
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
  createPolicyEngine,
  type PolicyEngine,
} from "../../src/policy/policy-engine.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";

export type ControlsTestDb = NodePgDatabase<typeof schema>;

export interface ControlsTestDatabase {
  readonly temporary: TemporaryDatabase;
  readonly db: ControlsTestDb;
  close(): Promise<void>;
}

export async function createControlsTestDatabase(): Promise<ControlsTestDatabase> {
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

export async function resetControlsDatabase(db: ControlsTestDb): Promise<void> {
  await db.execute(sql`DELETE FROM accounts`);
}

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

export interface CreateOwnerOverrides {
  readonly email?: string;
  readonly displayName?: string;
  readonly status?: Account["status"];
  readonly spendLimitMinor?: number | null;
  readonly spendCurrency?: string | null;
  readonly personalAgentStatus?: PersonalAgent["status"];
}

export async function createOwner(
  stack: ControlsTestStack,
  overrides: CreateOwnerOverrides = {},
): Promise<TestOwner> {
  const now = stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `acc-${suffix}`;
  const spendLimitMinor = overrides.spendLimitMinor ?? null;
  const spendCurrency = overrides.spendCurrency ?? null;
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
      spendLimitMinor,
      spendCurrency,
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
      status: overrides.personalAgentStatus ?? "active",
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

export async function createFriendGroupFixture(
  stack: ControlsTestStack,
  owner: TestOwner,
  name = "Close friends",
): Promise<string> {
  const now = stack.clock.now();
  const id = `group-${randomUUID().slice(0, 8)}`;
  await stack.db.insert(friendGroups).values({
    id,
    ownerAccountId: owner.account.id,
    name,
    createdAt: now,
    updatedAt: now,
  });
  return id;
}

export async function addGroupMemberFixture(
  stack: ControlsTestStack,
  friendGroupId: string,
  memberAccountId: string,
): Promise<void> {
  await stack.db.insert(friendGroupMembers).values({
    id: `member-${randomUUID().slice(0, 8)}`,
    friendGroupId,
    memberAccountId,
    createdAt: stack.clock.now(),
  });
}

export interface ControlsTestStackOptions {
  readonly db: ControlsTestDb;
  readonly clock?: TestClock;
  readonly logger?: Logger;
}

export interface ControlsTestStack {
  readonly db: ControlsTestDb;
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly authenticator: FakeSessionAuthenticator;
  readonly controlsService: ControlsService;
  readonly policyEngine: PolicyEngine;
  readonly app: Hono<AppEnv>;
}

export function createControlsTestStack(
  options: ControlsTestStackOptions,
): ControlsTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const authenticator = new FakeSessionAuthenticator();
  const controlsService = createControlsService({
    db: options.db,
    clock: () => clock.now(),
  });
  const policyEngine = createPolicyEngine({
    db: options.db,
    clock: () => clock.now(),
  });
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createControlsRouter({
      controlsService,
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
    authenticator,
    controlsService,
    policyEngine,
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
