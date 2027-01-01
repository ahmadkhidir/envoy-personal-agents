import { randomUUID } from "node:crypto";

import { createModelGateway, type ModelGateway } from "../../src/model-gateway/index.js";
import {
  createOwnerSessionTurnProcessor,
  type OwnerSessionTurnProcessor,
} from "../../src/orchestrator/index.js";
import {
  createRetrievalService,
  type RetrievalService,
} from "../../src/retrieval/index.js";
import { createProposalDraftStore } from "../../src/sessions/index.js";
import {
  createSessionsTestStack,
  createSessionOwner,
  TestClock,
  type CreateSessionResponse,
  type SessionOwner,
  type SessionsTestStack,
} from "../sessions/helpers.js";
import {
  FakeModelTransport,
  FakeModelUsageStore,
  testModelGatewayConfig,
} from "../model-gateway/helpers.js";
import {
  createFriendsTestDatabase,
  createAnalyticsCapture,
  resetFriendsDatabase,
} from "../friends/helpers.js";
import { captureLogs } from "../helpers.js";
import { accounts, friendships, personalAgents } from "../../src/db/schema.js";
import type { FriendsTestDatabase } from "../friends/helpers.js";

export {
  createFriendsTestDatabase,
  createSessionOwner,
  createSessionsTestStack,
  resetFriendsDatabase,
  captureLogs,
  testModelGatewayConfig,
  TestClock,
};
export type {
  CreateSessionResponse,
  FriendsTestDatabase,
  SessionOwner,
  SessionsTestStack,
};

export interface OrchestratorTestStack extends SessionsTestStack {
  readonly retrieval: RetrievalService;
  readonly transport: FakeModelTransport;
  readonly usageStore: FakeModelUsageStore;
  readonly gateway: ModelGateway;
  readonly orchestrator: OwnerSessionTurnProcessor;
}

export interface OrchestratorStackOptions {
  readonly db: FriendsTestDatabase["db"];
  readonly clock?: TestClock;
  readonly modelEnv?: NodeJS.ProcessEnv;
  readonly maxContextChars?: number;
  readonly maxContextMessages?: number;
}

/** Test stack wiring Sessions, Retrieval, Model Gateway, and the Orchestrator with zero live network. */
export function createOrchestratorTestStack(
  options: OrchestratorStackOptions,
): OrchestratorTestStack {
  const clock = options.clock ?? new TestClock();
  const logs = captureLogs("debug");
  const analytics = createAnalyticsCapture();
  const logger = logs.logger;
  const draftStore = createProposalDraftStore(options.db, {
    clock: () => clock.now(),
  });
  const transport = new FakeModelTransport();
  const usageStore = new FakeModelUsageStore();
  const gateway = createModelGateway({
    config: testModelGatewayConfig(options.modelEnv ?? {}),
    analytics: analytics.dispatcher,
    usageStore,
    transport,
    logger,
    clock: () => clock.now(),
    sleep: async () => undefined,
  });
  const retrieval = createRetrievalService({
    db: options.db,
    ...(options.maxContextMessages === undefined
      ? {}
      : { maxMessages: options.maxContextMessages }),
  });
  const orchestrator = createOwnerSessionTurnProcessor({
    db: options.db,
    modelGateway: gateway,
    analytics: analytics.dispatcher,
    proposalDraftStore: draftStore,
    retrieval,
    logger,
    clock: () => clock.now(),
    ...(options.maxContextChars === undefined
      ? {}
      : { maxContextChars: options.maxContextChars }),
    ...(options.maxContextMessages === undefined
      ? {}
      : { maxContextMessages: options.maxContextMessages }),
  });
  const stack = createSessionsTestStack({
    db: options.db,
    clock,
    logger,
    analytics,
    processor: orchestrator,
  });
  return {
    ...stack,
    retrieval,
    transport,
    usageStore,
    gateway,
    orchestrator,
  };
}

export interface FriendOwner {
  readonly accountId: string;
  readonly personalAgentId: string;
  readonly displayName: string;
}

export interface CreateFriendOptions {
  readonly displayName: string;
  readonly status?: "active" | "pending" | "blocked" | "withdrawn";
  readonly consent?: "consented" | "pending" | "declined" | "withdrawn";
}

/** Create another owner account with a personal agent and friendship to the owner. */
export async function createFriend(
  stack: { readonly db: FriendsTestDatabase["db"]; readonly clock: TestClock },
  ownerAccountId: string,
  options: CreateFriendOptions,
): Promise<FriendOwner> {
  const now = stack.clock.now();
  const suffix = randomUUID().slice(0, 8);
  const accountId = `friend-acc-${suffix}`;
  const personalAgentId = `friend-agent-${suffix}`;
  await stack.db.insert(accounts).values({
    id: accountId,
    externalSubjectId: `subject-${suffix}`,
    email: `friend-${suffix}@example.test`,
    emailVerifiedAt: now,
    ageConfirmedAt: now,
    mfaEnabled: false,
    displayName: options.displayName,
    status: "active",
    locale: "en-US",
    createdAt: now,
    updatedAt: now,
  });
  await stack.db.insert(personalAgents).values({
    id: personalAgentId,
    accountId,
    status: "active",
    createdAt: now,
    updatedAt: now,
  });
  const [accountAId, accountBId] =
    accountId < ownerAccountId ? [accountId, ownerAccountId] : [ownerAccountId, accountId];
  const consent = options.consent ?? "consented";
  const isFriendA = accountAId === accountId;
  await stack.db.insert(friendships).values({
    id: randomUUID(),
    accountAId,
    accountBId,
    accountAConsentStatus: isFriendA ? consent : "consented",
    accountBConsentStatus: isFriendA ? "consented" : consent,
    blockedByAccountId: null,
    status: options.status ?? "active",
    createdAt: now,
    updatedAt: now,
  });
  return { accountId, personalAgentId, displayName: options.displayName };
}
