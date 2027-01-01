import { randomUUID } from "node:crypto";

import { Hono } from "hono";

import type { SessionAuthenticator } from "../../src/accounts/auth/types.js";
import { queryCurrentLegalDocuments } from "../../src/accounts/legal/legal-service.js";
import {
  createAnalyticsDispatcher,
  type AnalyticsDispatchRecord,
  type AnalyticsDispatcher,
} from "../../src/analytics/index.js";
import {
  accounts,
  accountSessions,
  legalAcceptances,
  personalAgents,
} from "../../src/db/schema.js";
import type { Account, AccountSession, PersonalAgent } from "../../src/db/schema.js";
import type { AppEnv } from "../../src/http/context.js";
import { buildErrorResponse, mapError } from "../../src/http/errors.js";
import type { Logger } from "../../src/http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "../../src/http/middleware.js";
import {
  createProposalDraftStore,
  createSessionsRouter,
  createSessionsService,
  type PostgresProposalDraftStore,
  type OwnerSessionTurnProcessor,
  type SessionTurnResult,
  type SessionsService,
} from "../../src/sessions/index.js";
import {
  apiRequest,
  asRecord,
  createAnalyticsCapture,
  createFriendsTestDatabase,
  FakeSessionAuthenticator,
  resetFriendsDatabase,
  TestClock,
  type AnalyticsCapture,
  type ApiResponse,
  type FriendsTestDatabase,
} from "../friends/helpers.js";
import { captureLogs, type CapturedLogs } from "../helpers.js";
import { withDatabaseClient } from "../database-helpers.js";

export {
  apiRequest,
  asRecord,
  createFriendsTestDatabase,
  createAnalyticsCapture,
  FakeSessionAuthenticator,
  resetFriendsDatabase,
  TestClock,
  type AnalyticsCapture,
  type ApiResponse,
  type FriendsTestDatabase,
};

export interface SessionOwner {
  readonly account: Account;
  readonly accountId: string;
  readonly personalAgent: PersonalAgent;
  readonly personalAgentId: string;
  readonly session: AccountSession;
  readonly sessionId: string;
  readonly accessToken: string;
}
export { captureLogs, type CapturedLogs };
export { withDatabaseClient };

export interface SessionOwnerOptions {
  readonly accountStatus?: Account["status"];
  readonly agentStatus?: PersonalAgent["status"];
  readonly legal?: boolean;
  readonly email?: string;
  readonly displayName?: string;
}

export async function createSessionOwner(
  stack: SessionsTestStack,
  options: SessionOwnerOptions = {},
): Promise<SessionOwner> {
  const now = stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `acc-${suffix}`;
  const [account] = await stack.db
    .insert(accounts)
    .values({
      id: accountId,
      externalSubjectId: `subject-${suffix}`,
      email: options.email ?? `owner-${suffix}@example.test`,
      emailVerifiedAt: now,
      ageConfirmedAt: now,
      mfaEnabled: false,
      displayName: options.displayName ?? `Owner ${suffix}`,
      status: options.accountStatus ?? "active",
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
      status: options.agentStatus ?? "active",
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

  if (options.legal !== false) {
    const documents = await queryCurrentLegalDocuments(stack.db, now);
    if (documents.length > 0) {
      await stack.db.insert(legalAcceptances).values(
        documents.map((document) => ({
          id: randomUUID(),
          accountId,
          documentType: document.documentType,
          documentVersion: document.version,
          acceptedAt: now,
          createdAt: now,
        })),
      );
    }
  }

  const accessToken = `envoy_at_${randomUUID()}`;
  stack.authenticator.register(accessToken, {
    accountId,
    account: account as Account,
    session: session as AccountSession,
    personalAgent: personalAgent as PersonalAgent,
  });
  return {
    account,
    accountId: account.id,
    personalAgent,
    personalAgentId: personalAgent.id,
    session,
    sessionId: session.id,
    accessToken,
  };
}

export function createDefaultTurnProcessor(): OwnerSessionTurnProcessor {
  return {
    async process(input): Promise<SessionTurnResult> {
      return {
        status: "completed",
        ownerMessage: input.ownerMessage,
      };
    },
  };
}

export interface SessionsTestStackOptions {
  readonly db: FriendsTestDatabase["db"];
  readonly clock?: TestClock;
  readonly logger?: Logger;
  readonly analytics?: AnalyticsCapture;
  readonly processor?: OwnerSessionTurnProcessor;
}

export interface SessionsTestStack {
  readonly db: FriendsTestDatabase["db"];
  readonly clock: TestClock;
  readonly logger: Logger;
  readonly logs: CapturedLogs;
  readonly analytics: AnalyticsCapture;
  readonly authenticator: SessionAuthenticator;
  readonly fastAuthenticator: FakeSessionAuthenticator;
  readonly draftStore: PostgresProposalDraftStore;
  readonly sessionsService: SessionsService;
  readonly processor: OwnerSessionTurnProcessor;
  readonly app: Hono<AppEnv>;
}

export function createSessionsTestStack(
  options: SessionsTestStackOptions,
): SessionsTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const logger = options.logger ?? logs.logger;
  const analytics = options.analytics ?? createAnalyticsCapture();
  const fastAuthenticator = new FakeSessionAuthenticator();
  const draftStore = createProposalDraftStore(options.db, { clock: () => clock.now() });
  const processor = options.processor ?? createDefaultTurnProcessor();
  const sessionsService = createSessionsService({
    db: options.db,
    analytics: analytics.dispatcher,
    logger,
    clock: () => clock.now(),
    turnProcessor: processor,
    proposalDraftStore: draftStore,
  });
  const app = new Hono<AppEnv>();
  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());
  app.route(
    "/",
    createSessionsRouter({
      sessionsService,
      authenticator: fastAuthenticator,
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
    authenticator: fastAuthenticator,
    fastAuthenticator,
    draftStore,
    sessionsService,
    processor,
    app,
  };
}

export interface CreateSessionResponse {
  readonly id: string;
  readonly body: Record<string, unknown>;
}

export async function startSessionViaApi(
  stack: SessionsTestStack,
  owner: SessionOwner,
  options: {
    readonly body?: Record<string, unknown>;
    readonly correlationId?: string;
    readonly token?: string;
  } = {},
): Promise<ApiResponse> {
  return apiRequest(stack.app, "POST", "/owner-sessions", {
    token: options.token ?? owner.accessToken,
    ...(options.body === undefined ? {} : { body: options.body }),
    ...(options.correlationId === undefined
      ? {}
      : { correlationId: options.correlationId }),
  });
}

export async function startSession(
  stack: SessionsTestStack,
  owner: SessionOwner,
  options: { readonly body?: Record<string, unknown>; readonly correlationId?: string } = {},
): Promise<CreateSessionResponse> {
  const response = await startSessionViaApi(stack, owner, options);
  if (response.status !== 201) {
    throw new Error(`Expected 201, got ${response.status}: ${response.text}`);
  }
  const body = asRecord(response.body);
  return { id: body["id"] as string, body };
}

export async function sendOwnerMessageViaApi(
  stack: SessionsTestStack,
  owner: SessionOwner,
  sessionId: string,
  options: {
    readonly body?: unknown;
    readonly rawBody?: string;
    readonly correlationId?: string;
    readonly token?: string;
  } = {},
): Promise<ApiResponse> {
  return apiRequest(
    stack.app,
    "POST",
    `/owner-sessions/${sessionId}/messages`,
    {
      token: options.token ?? owner.accessToken,
      ...(options.body === undefined ? {} : { body: options.body }),
      ...(options.rawBody === undefined ? {} : { rawBody: options.rawBody }),
      ...(options.correlationId === undefined
        ? {}
        : { correlationId: options.correlationId }),
    },
  );
}

export function createDirectAnalyticsCapture(): AnalyticsCapture {
  const records: AnalyticsDispatchRecord[] = [];
  const dispatcher: AnalyticsDispatcher = createAnalyticsDispatcher({
    sink: {
      write(record) {
        records.push(record);
      },
    },
  });
  return { dispatcher, records };
}
