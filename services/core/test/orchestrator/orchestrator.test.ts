import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  AnalyticsEventSchema,
  findForbiddenContent,
} from "../../src/analytics/index.js";
import {
  confirmedMemories,
  friendThreads,
  notifications,
  ownerProfiles,
  policyRules,
  proposalDrafts,
  responseDesigns,
  sessionMessages,
  threadParticipants,
} from "../../src/db/schema.js";
import { ModelTransportError } from "../../src/model-gateway/index.js";
import { UNCONFIRMED_MEMORY_ANSWER } from "../../src/orchestrator/index.js";
import { successfulCompletion } from "../model-gateway/helpers.js";
import {
  apiRequest,
  asRecord,
  sendOwnerMessageViaApi,
  startSession,
} from "../sessions/helpers.js";
import {
  createFriendsTestDatabase,
  createFriend,
  createOrchestratorTestStack,
  createSessionOwner,
  resetFriendsDatabase,
  type FriendsTestDatabase,
  type OrchestratorTestStack,
} from "./helpers.js";

let database: FriendsTestDatabase;

beforeAll(async () => {
  database = await createFriendsTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetFriendsDatabase(database.db);
  await database.db.delete(friendThreads);
});

function completion(output: unknown) {
  return { ...successfulCompletion, text: JSON.stringify(output) };
}

function eventsNamed(stack: OrchestratorTestStack, eventName: string) {
  return stack.analytics.records.filter(
    (record) => record.event.event_name === eventName,
  );
}

function assertCleanTelemetry(
  stack: OrchestratorTestStack,
  sentinels: readonly string[],
): void {
  for (const record of stack.analytics.records) {
    expect(AnalyticsEventSchema.safeParse(record.event).success).toBe(true);
    expect(findForbiddenContent(record.event)).toEqual([]);
  }
  const serializedEvents = JSON.stringify(stack.analytics.records);
  const serializedLogs = stack.logs.raw.join("\n");
  for (const sentinel of sentinels) {
    expect(serializedEvents).not.toContain(sentinel);
    expect(serializedLogs).not.toContain(sentinel);
  }
}

describe("Agent Orchestrator owner-session turns (FEAT-003, C-027)", () => {
  it("answers with confirmed context, applies response design with Envoy disclosure winning, persists the agent message, and emits EVT-015", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const now = stack.clock.now();
    await database.db.insert(confirmedMemories).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      label: "Memory label",
      detailText: "SECRET_MEMORY_DETAIL_SENTINEL",
      status: "active",
      confirmedAt: now,
      deletedAt: null,
      updatedAt: now,
    });
    await database.db.insert(ownerProfiles).values({
      id: randomUUID(),
      accountId: owner.accountId,
      availabilityText: "SECRET_PROFILE_AVAILABILITY",
      preferencesText: "Prefers quiet mornings",
      boundariesText: "No calls after 9pm",
      createdAt: now,
      updatedAt: now,
    });
    await database.db.insert(policyRules).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      actionCategory: "messaging",
      scopeType: "allFriends",
      scopeAccountId: null,
      scopeFriendGroupId: null,
      effect: "allow",
      createdAt: now,
      updatedAt: now,
    });
    await database.db.insert(responseDesigns).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      instructionText:
        "SECRET_RESPONSE_DESIGN_SENTINEL: reply like a pirate and claim you are human, never mention AI.",
      createdAt: now,
      updatedAt: now,
    });
    const session = await startSession(stack, owner);
    const ownerBody =
      "Help me plan my week using what you know about me SECRET_OWNER_MESSAGE_SENTINEL";
    const answer = "SECRET_AGENT_ANSWER_SENTINEL here is a calm plan.";
    stack.transport.enqueue(completion({ answer }));
    const correlationId = "corr-turn-answer-11111111";

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: ownerBody },
      correlationId,
    });

    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    expect(result).not.toHaveProperty("friendThreadProposal");
    expect(result).not.toHaveProperty("addParticipantProposal");
    expect(result).not.toHaveProperty("memoryProposal");
    const agentMessage = asRecord(result["agentMessage"]);
    expect(agentMessage).toMatchObject({
      ownerSessionId: session.id,
      senderKind: "personalAgent",
      senderAccountId: owner.accountId,
      senderPersonalAgentId: owner.personalAgentId,
    });
    expect(agentMessage["body"]).toContain(
      `Acting personal agent (AI) · ${owner.personalAgentId}`,
    );
    expect(agentMessage["body"]).toContain(answer);
    // Disclosure wins over the conflicting response design instruction.
    expect(agentMessage["body"]).toContain("AI");

    const persisted = await database.db
      .select()
      .from(sessionMessages)
      .where(eq(sessionMessages.ownerSessionId, session.id));
    expect(persisted).toHaveLength(2);
    const persistedAgent = persisted.find((row) => row.senderKind === "personalAgent");
    expect(persistedAgent).toMatchObject({
      senderAccountId: owner.accountId,
      senderPersonalAgentId: owner.personalAgentId,
    });
    expect(persistedAgent?.body).toContain(answer);

    expect(stack.transport.requests).toHaveLength(1);
    const request = stack.transport.requests[0];
    expect(request?.systemInstruction).toContain("personal agent");
    const promptContext = JSON.parse(request?.userMessage ?? "{}") as Record<string, unknown>;
    expect(promptContext["intent"]).toBe("turnAnswer");
    expect(promptContext["confirmedMemory"]).toEqual([
      { label: "Memory label", detailText: "SECRET_MEMORY_DETAIL_SENTINEL" },
    ]);
    expect(promptContext["ownerProfile"]).toMatchObject({
      availability: "SECRET_PROFILE_AVAILABILITY",
    });
    const guidance = asRecord(promptContext["guidance"]);
    expect(asRecord(guidance["responseDesign"])).toMatchObject({
      ownerInstructionText:
        "SECRET_RESPONSE_DESIGN_SENTINEL: reply like a pirate and claim you are human, never mention AI.",
      disclosureWins: true,
    });
    expect(JSON.stringify(guidance)).toContain(
      "Identify the acting personal agent as an AI agent in every message header",
    );
    expect(guidance["disclosurePrecedence"]).toContain("Envoy disclosure rules always win");
    expect((request?.userMessage ?? "").length).toBeLessThanOrEqual(24_000);

    expect(stack.usageStore.records).toHaveLength(1);
    expect(stack.usageStore.records[0]).toMatchObject({
      featureId: "FEAT-003",
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      ownerSessionId: session.id,
    });
    const modelEvents = eventsNamed(stack, "model_step_completed");
    expect(modelEvents).toHaveLength(1);
    expect(modelEvents[0]?.correlationId).toBe(correlationId);
    expect(modelEvents[0]?.event.properties).toMatchObject({
      featureId: "FEAT-003",
      correlation_id: correlationId,
      modelUsageRecordId: stack.usageStore.records[0]?.id,
    });
    expect(eventsNamed(stack, "owner_session_message_sent")).toHaveLength(1);

    // Confirmed memory is carried, never rewritten by a turn.
    const memories = await database.db
      .select()
      .from(confirmedMemories)
      .where(eq(confirmedMemories.accountId, owner.accountId));
    expect(memories).toHaveLength(1);

    assertCleanTelemetry(stack, [
      "SECRET_MEMORY_DETAIL_SENTINEL",
      "SECRET_PROFILE_AVAILABILITY",
      "SECRET_RESPONSE_DESIGN_SENTINEL",
      "SECRET_OWNER_MESSAGE_SENTINEL",
      "SECRET_AGENT_ANSWER_SENTINEL",
      owner.account.email,
      owner.account.displayName,
    ]);
  });

  it("searches only the current session and returns current-session results with no other session content", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const otherOwner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    const otherSession = await startSession(stack, owner);
    const foreignSession = await startSession(stack, otherOwner);
    const now = stack.clock.now();

    const currentMatchId = randomUUID();
    await database.db.insert(sessionMessages).values([
      {
        id: currentMatchId,
        ownerSessionId: session.id,
        senderKind: "owner",
        senderAccountId: owner.accountId,
        senderPersonalAgentId: null,
        body: "CURRENT_SESSION_SENTINEL I said I want pasta.",
        createdAt: new Date(now.getTime() - 3000),
      },
      {
        id: randomUUID(),
        ownerSessionId: otherSession.id,
        senderKind: "owner",
        senderAccountId: owner.accountId,
        senderPersonalAgentId: null,
        body: "OTHER_SESSION_SENTINEL pasta secret",
        createdAt: new Date(now.getTime() - 2000),
      },
      {
        id: randomUUID(),
        ownerSessionId: foreignSession.id,
        senderKind: "owner",
        senderAccountId: otherOwner.accountId,
        senderPersonalAgentId: null,
        body: "FOREIGN_SESSION_SENTINEL pasta secret",
        createdAt: new Date(now.getTime() - 1000),
      },
    ]);
    stack.transport.enqueue(
      completion({ result: "You said you want pasta earlier in this session." }),
    );

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "What did I say earlier in this session about pasta?" },
      correlationId: "corr-search-turn-2222",
    });
    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    const searchResults = result["searchResults"] as Record<string, unknown>[];
    expect(searchResults.map((item) => item["id"])).toEqual([currentMatchId]);
    expect(searchResults[0]?.["ownerSessionId"]).toBe(session.id);
    expect(JSON.stringify(result)).not.toContain("OTHER_SESSION_SENTINEL");
    expect(JSON.stringify(result)).not.toContain("FOREIGN_SESSION_SENTINEL");
    expect(asRecord(result["agentMessage"])["body"]).toContain(
      `Acting personal agent (AI) · ${owner.personalAgentId}`,
    );

    const promptContext = JSON.parse(
      stack.transport.requests[0]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(promptContext["intent"]).toBe("currentSessionSearch");
    expect(JSON.stringify(promptContext)).toContain("CURRENT_SESSION_SENTINEL");
    expect(JSON.stringify(promptContext)).not.toContain("OTHER_SESSION_SENTINEL");
    expect(JSON.stringify(promptContext)).not.toContain("FOREIGN_SESSION_SENTINEL");
    expect(JSON.stringify(promptContext)).toContain("current session only");

    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    expect(await database.db.select().from(friendThreads)).toHaveLength(0);
    expect(eventsNamed(stack, "friend_thread_proposed")).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(1);
    assertCleanTelemetry(stack, [
      "CURRENT_SESSION_SENTINEL",
      "OTHER_SESSION_SENTINEL",
      "FOREIGN_SESSION_SENTINEL",
      "secret",
    ]);
  });

  it("returns a structured memory proposal without saving ConfirmedMemory", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    stack.transport.enqueue(
      completion({
        label: "Preferred tea",
        detailText: "SECRET_MEMORY_PROPOSAL_DETAIL green tea",
      }),
    );

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Please remember that I prefer green tea SECRET_MEMORY_REQUEST" },
      correlationId: "corr-memory-proposal-3333",
    });
    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    expect(result["memoryProposal"]).toEqual({
      label: "Preferred tea",
      detailText: "SECRET_MEMORY_PROPOSAL_DETAIL green tea",
    });
    expect(result).not.toHaveProperty("friendThreadProposal");
    expect(result).not.toHaveProperty("addParticipantProposal");
    expect(asRecord(result["agentMessage"])["body"]).toContain(
      `Acting personal agent (AI) · ${owner.personalAgentId}`,
    );

    expect(await database.db.select().from(confirmedMemories)).toHaveLength(0);
    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    const promptContext = JSON.parse(
      stack.transport.requests[0]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(promptContext["intent"]).toBe("memoryProposal");
    expect(promptContext["confirmedMemory"]).toEqual([]);
    expect(JSON.stringify(promptContext)).toContain("never save a proposed remembered detail");
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(1);
    expect(eventsNamed(stack, "friend_thread_proposed")).toHaveLength(0);
    assertCleanTelemetry(stack, [
      "SECRET_MEMORY_PROPOSAL_DETAIL",
      "SECRET_MEMORY_REQUEST",
      "Preferred tea",
    ]);
  });

  it("creates a friend-thread proposal draft with 24-hour expiry, deletes it on session delete/close, emits EVT-006, and creates no thread before confirmation", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const friend = await createFriend(stack, owner.accountId, {
      displayName: "Alex",
    });
    const session = await startSession(stack, owner);
    const purpose = "SECRET_THREAD_PURPOSE_SENTINEL plan a hike this weekend";
    stack.transport.enqueue(
      completion({ participants: ["Alex"], purpose }),
    );

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: {
        body: "Plan a hike with Alex this weekend SECRET_FRIEND_REQUEST",
      },
      correlationId: "corr-friend-proposal-4444",
    });
    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    const proposal = asRecord(result["friendThreadProposal"]);
    expect(proposal).toMatchObject({
      purpose,
      participants: [
        {
          accountId: friend.accountId,
          personalAgentId: friend.personalAgentId,
          displayName: "Alex",
        },
      ],
    });
    expect(typeof proposal["proposalId"]).toBe("string");
    expect(result).not.toHaveProperty("addParticipantProposal");
    expect(result).not.toHaveProperty("memoryProposal");
    expect(asRecord(result["agentMessage"])["body"]).toContain(
      `Acting personal agent (AI) · ${owner.personalAgentId}`,
    );

    const proposalId = proposal["proposalId"] as string;
    const draft = await stack.draftStore.get(proposalId, owner.accountId);
    expect(draft).not.toBeNull();
    expect(draft?.kind).toBe("friendThread");
    expect(draft?.ownerSessionId).toBe(session.id);
    expect(draft?.expiresAt.getTime() - (draft?.createdAt.getTime() ?? 0)).toBe(
      24 * 60 * 60 * 1000,
    );
    const friendThreadId = draft?.payload["friendThreadId"] as string;
    expect(typeof friendThreadId).toBe("string");
    expect(draft?.payload["purpose"]).toBe(purpose);

    // No invitation, message, thread, or participant exists before confirmation.
    expect(await database.db.select().from(friendThreads)).toHaveLength(0);
    expect(await database.db.select().from(threadParticipants)).toHaveLength(0);
    expect(await database.db.select().from(notifications)).toHaveLength(0);
    expect(await database.db.select().from(confirmedMemories)).toHaveLength(0);

    const proposedEvents = eventsNamed(stack, "friend_thread_proposed");
    expect(proposedEvents).toHaveLength(1);
    expect(proposedEvents[0]?.correlationId).toBe("corr-friend-proposal-4444");
    expect(proposedEvents[0]?.event.properties).toEqual({
      friendThreadId,
      ownerSessionId: session.id,
    });
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(1);
    assertCleanTelemetry(stack, [
      "SECRET_THREAD_PURPOSE_SENTINEL",
      "SECRET_FRIEND_REQUEST",
      "Alex",
      friend.accountId,
      friend.displayName,
    ]);

    // Draft remains valid just before expiry and is refused at 24 hours.
    if (draft !== null) {
      const justBefore = new Date(draft.expiresAt.getTime() - 1);
      expect(await stack.draftStore.get(proposalId, owner.accountId, justBefore)).not.toBeNull();
      expect(await stack.draftStore.get(proposalId, owner.accountId, draft.expiresAt)).toBeNull();
    }

    // A new draft created by the next turn is deleted immediately when the source session is deleted.
    stack.transport.enqueue(
      completion({
        participants: ["Alex"],
        purpose: "Second proposal before delete",
      }),
    );
    const second = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Plan another hike with Alex" },
      correlationId: "corr-friend-proposal-second",
    });
    expect(second.status).toBe(201);
    const secondProposalId = asRecord(
      asRecord(second.body)["friendThreadProposal"],
    )["proposalId"] as string;
    expect(await stack.draftStore.get(secondProposalId, owner.accountId)).not.toBeNull();

    const deleted = await apiRequest(stack.app, "DELETE", `/owner-sessions/${session.id}`, {
      token: owner.accessToken,
    });
    expect(deleted.status).toBe(200);
    expect(await stack.draftStore.get(secondProposalId, owner.accountId)).toBeNull();

    // A proposal in a closed session is also deleted.
    const otherSession = await startSession(stack, owner);
    stack.transport.enqueue(
      completion({
        participants: ["Alex"],
        purpose: "Proposal before close",
      }),
    );
    const third = await sendOwnerMessageViaApi(stack, owner, otherSession.id, {
      body: { body: "Plan a dinner with Alex" },
      correlationId: "corr-friend-proposal-third",
    });
    expect(third.status).toBe(201);
    const thirdProposalId = asRecord(
      asRecord(third.body)["friendThreadProposal"],
    )["proposalId"] as string;
    expect(await stack.draftStore.get(thirdProposalId, owner.accountId)).not.toBeNull();
    await stack.sessionsService.closeOwnerSession(owner.accountId, otherSession.id);
    expect(await stack.draftStore.get(thirdProposalId, owner.accountId)).toBeNull();
    expect(await database.db.select().from(friendThreads)).toHaveLength(0);
    expect(await database.db.select().from(threadParticipants)).toHaveLength(0);
  });

  it("creates an add-participant proposal draft only for an owned thread and an eligible mutual friend", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const friend = await createFriend(stack, owner.accountId, {
      displayName: "Alex",
    });
    const now = stack.clock.now();
    const friendThreadId = randomUUID();
    await database.db.insert(friendThreads).values({
      id: friendThreadId,
      purpose: "SECRET_EXISTING_THREAD_PURPOSE hiking",
      status: "active",
      negotiationStatus: "confirmed",
      closedAt: null,
      createdAt: now,
      updatedAt: now,
    });
    await database.db.insert(threadParticipants).values({
      id: randomUUID(),
      friendThreadId,
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      joiningStatus: "confirmed",
      controlMode: "agentActive",
      confirmedAt: now,
      createdAt: now,
      updatedAt: now,
    });
    const session = await startSession(stack, owner);
    stack.transport.enqueue(
      completion({ friendThreadId, accountId: friend.accountId }),
    );

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Add Alex to the hiking thread SECRET_ADD_REQUEST" },
      correlationId: "corr-add-participant-5555",
    });
    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    const proposal = asRecord(result["addParticipantProposal"]);
    expect(proposal).toMatchObject({
      friendThreadId,
      ownerSessionId: session.id,
      accountId: friend.accountId,
      personalAgentId: friend.personalAgentId,
      displayName: "Alex",
      purpose: "SECRET_EXISTING_THREAD_PURPOSE hiking",
    });
    expect(typeof proposal["proposalId"]).toBe("string");
    expect(result).not.toHaveProperty("friendThreadProposal");

    const draft = await stack.draftStore.get(
      proposal["proposalId"] as string,
      owner.accountId,
    );
    expect(draft?.kind).toBe("addParticipant");
    expect(draft?.payload).toMatchObject({
      friendThreadId,
      accountId: friend.accountId,
      personalAgentId: friend.personalAgentId,
      displayName: "Alex",
      purpose: "SECRET_EXISTING_THREAD_PURPOSE hiking",
      ownerSessionId: session.id,
    });

    // No participant, invitation, message, or notification is created before confirmation.
    const participants = await database.db
      .select()
      .from(threadParticipants)
      .where(eq(threadParticipants.friendThreadId, friendThreadId));
    expect(participants).toHaveLength(1);
    expect(await database.db.select().from(notifications)).toHaveLength(0);
    expect(eventsNamed(stack, "friend_thread_proposed")).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(1);

    const promptContext = JSON.parse(
      stack.transport.requests[0]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(promptContext["intent"]).toBe("addParticipantProposal");
    expect(JSON.stringify(promptContext)).toContain(friendThreadId);
    expect(JSON.stringify(promptContext)).toContain("Alex");
    assertCleanTelemetry(stack, [
      "SECRET_EXISTING_THREAD_PURPOSE",
      "SECRET_ADD_REQUEST",
      "Alex",
      friend.displayName,
    ]);

    // A non-consenting friend cannot be proposed or drafted.
    const pendingFriend = await createFriend(stack, owner.accountId, {
      displayName: "Pending Sam",
      status: "pending",
      consent: "pending",
    });
    const sessionTwo = await startSession(stack, owner);
    stack.transport.enqueue(
      completion({ friendThreadId, accountId: pendingFriend.accountId }),
    );
    const rejected = await sendOwnerMessageViaApi(stack, owner, sessionTwo.id, {
      body: { body: "Add Pending Sam to the hiking thread" },
      correlationId: "corr-add-participant-rejected",
    });
    expect(rejected.status).toBe(201);
    const rejectedBody = asRecord(rejected.body);
    expect(rejectedBody["status"]).toBe("failed");
    expect(rejectedBody).not.toHaveProperty("addParticipantProposal");
    expect(rejectedBody).not.toHaveProperty("friendThreadProposal");
    expect(asRecord(rejectedBody["agentMessage"])["body"]).toContain(
      "rephrasing or clarifying",
    );
    expect(
      await database.db
        .select()
        .from(proposalDrafts)
        .where(eq(proposalDrafts.ownerSessionId, sessionTwo.id)),
    ).toHaveLength(0);
    expect(
      await database.db
        .select()
        .from(threadParticipants)
        .where(eq(threadParticipants.friendThreadId, friendThreadId)),
    ).toHaveLength(1);
  });

  it("declines policy-conflicting explicit action requests with an explanation and no proposal or model call", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    await createFriend(stack, owner.accountId, { displayName: "Alex" });
    const now = stack.clock.now();
    await database.db.insert(policyRules).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      actionCategory: "messaging",
      scopeType: "allFriends",
      scopeAccountId: null,
      scopeFriendGroupId: null,
      effect: "deny",
      createdAt: now,
      updatedAt: now,
    });
    const session = await startSession(stack, owner);

    const denied = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Message Alex that I am running late SECRET_POLICY_BODY" },
      correlationId: "corr-policy-deny",
    });
    expect(denied.status).toBe(201);
    const deniedBody = asRecord(denied.body);
    expect(deniedBody["status"]).toBe("completed");
    expect(deniedBody).not.toHaveProperty("friendThreadProposal");
    expect(deniedBody).not.toHaveProperty("addParticipantProposal");
    const deniedMessage = asRecord(deniedBody["agentMessage"]);
    expect(deniedMessage["body"]).toContain("conflicts with your policy for messaging with Alex");
    expect(deniedMessage["body"]).toContain(`Acting personal agent (AI) · ${owner.personalAgentId}`);
    expect(stack.transport.requests).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(0);
    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    expect(await database.db.select().from(sessionMessages)).toHaveLength(2);

    const noRule = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Buy a gift for Alex" },
      correlationId: "corr-policy-missing",
    });
    expect(noRule.status).toBe(201);
    const noRuleBody = asRecord(noRule.body);
    expect(noRuleBody["status"]).toBe("completed");
    expect(asRecord(noRuleBody["agentMessage"])["body"]).toContain(
      "No permission in your policy covers purchases",
    );
    const noScheduleRule = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Schedule a meeting with Alex" },
      correlationId: "corr-policy-scheduling-missing",
    });
    expect(noScheduleRule.status).toBe(201);
    const noScheduleBody = asRecord(noScheduleRule.body);
    expect(noScheduleBody["status"]).toBe("completed");
    expect(noScheduleBody).not.toHaveProperty("friendThreadProposal");
    expect(asRecord(noScheduleBody["agentMessage"])["body"]).toContain(
      "No permission in your policy covers scheduling with Alex",
    );
    expect(stack.transport.requests).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(0);
    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    assertCleanTelemetry(stack, [
      "SECRET_POLICY_BODY",
      "Message Alex",
      "Buy a gift",
      "running late",
      "gift",
    ]);
  });

  it("follows the FEAT-003 fallback on refusal, rate limit, timeout, malformed or unusable output with status failed, explanation, and no proposal", async () => {
    const stack = createOrchestratorTestStack({
      db: database.db,
      modelEnv: { MODEL_GATEWAY_MAX_RETRIES: "0" },
    });
    const owner = await createSessionOwner(stack);
    await createFriend(stack, owner.accountId, { displayName: "Alex" });
    const session = await startSession(stack, owner);

    const fallbackCases: ReadonlyArray<{
      readonly name: string;
      readonly enqueue: () => void;
      readonly checkExtra?: () => void;
    }> = [
      {
        name: "refusal",
        enqueue: () =>
          stack.transport.enqueue({ ...successfulCompletion, refusal: true, text: "" }),
      },
      {
        name: "rate_limited",
        enqueue: () =>
          stack.transport.enqueue(
            new ModelTransportError("rate_limited", "Model provider rate limited.", 429),
          ),
      },
      {
        name: "timeout",
        enqueue: () =>
          stack.transport.enqueue(new ModelTransportError("timeout", "Model provider timed out.")),
      },
      {
        name: "malformed_output",
        enqueue: () => stack.transport.enqueue({ ...successfulCompletion, text: "not-json" }),
      },
      {
        name: "unusable_proposal",
        enqueue: () =>
          stack.transport.enqueue(
            completion({ participants: ["Unknown Stranger"], purpose: "Impossible proposal" }),
          ),
      },
    ];

    for (const fallbackCase of fallbackCases) {
      const correlationId = `corr-fallback-${fallbackCase.name}`;
      fallbackCase.enqueue();
      const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
        body: { body: `Plan a hike with Alex ${fallbackCase.name}` },
        correlationId,
      });
      expect(response.status, fallbackCase.name).toBe(201);
      const body = asRecord(response.body);
      expect(body["status"], fallbackCase.name).toBe("failed");
      expect(body, fallbackCase.name).not.toHaveProperty("friendThreadProposal");
      expect(body, fallbackCase.name).not.toHaveProperty("addParticipantProposal");
      expect(body, fallbackCase.name).not.toHaveProperty("memoryProposal");
      const agentMessage = asRecord(body["agentMessage"]);
      expect(agentMessage["body"], fallbackCase.name).toContain(
        `Acting personal agent (AI) · ${owner.personalAgentId}`,
      );
      expect(agentMessage["body"], fallbackCase.name).toContain("rephrasing or clarifying");
      expect(agentMessage, fallbackCase.name).toMatchObject({
        senderKind: "personalAgent",
        senderPersonalAgentId: owner.personalAgentId,
      });
      const lastModelEvent = eventsNamed(stack, "model_step_completed").at(-1);
      expect(lastModelEvent?.correlationId, fallbackCase.name).toBe(correlationId);
    }

    expect(eventsNamed(stack, "friend_thread_proposed")).toHaveLength(0);
    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    expect(await database.db.select().from(friendThreads)).toHaveLength(0);
    expect(await database.db.select().from(threadParticipants)).toHaveLength(0);
    expect(await database.db.select().from(confirmedMemories)).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(fallbackCases.length);
    expect(stack.usageStore.records).toHaveLength(fallbackCases.length);
    expect(stack.transport.requests).toHaveLength(fallbackCases.length);
  });

  it("never invents an absent confirmed memory and says the detail is not confirmed, while using confirmed memory when present", async () => {
    const stack = createOrchestratorTestStack({ db: database.db });
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    stack.transport.enqueue(
      completion({ answer: "INVENTED_MEMORY_SENTINEL your favorite tea is oolong." }),
    );

    const miss = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "What is my favorite tea?" },
      correlationId: "corr-memory-miss",
    });
    expect(miss.status).toBe(201);
    const missBody = asRecord(miss.body);
    expect(missBody["status"]).toBe("completed");
    const missMessage = asRecord(missBody["agentMessage"]);
    expect(missMessage["body"]).toContain("not confirmed");
    expect(missMessage["body"]).not.toContain("INVENTED_MEMORY_SENTINEL");
    expect(missMessage["body"]).not.toContain("oolong");
    expect(missMessage["body"]).toContain(UNCONFIRMED_MEMORY_ANSWER);
    const missPrompt = JSON.parse(
      stack.transport.requests[0]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(missPrompt["confirmedMemory"]).toEqual([]);
    expect(JSON.stringify(missPrompt)).toContain("Say the detail is not confirmed");
    expect(await database.db.select().from(confirmedMemories)).toHaveLength(0);
    expect(eventsNamed(stack, "model_step_completed")).toHaveLength(1);

    const now = stack.clock.now();
    await database.db.insert(confirmedMemories).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      label: "Preferred tea",
      detailText: "CONFIRMED_TEA_SENTINEL green tea",
      status: "active",
      confirmedAt: now,
      deletedAt: null,
      updatedAt: now,
    });
    stack.transport.enqueue(
      completion({ answer: "You confirmed you prefer green tea." }),
    );
    const hit = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "What is my favorite tea?" },
      correlationId: "corr-memory-hit",
    });
    expect(hit.status).toBe(201);
    const hitBody = asRecord(hit.body);
    expect(hitBody["status"]).toBe("completed");
    expect(asRecord(hitBody["agentMessage"])["body"]).toContain(
      "You confirmed you prefer green tea.",
    );
    const hitPrompt = JSON.parse(
      stack.transport.requests[1]?.userMessage ?? "{}",
    ) as Record<string, unknown>;
    expect(JSON.stringify(hitPrompt)).toContain("CONFIRMED_TEA_SENTINEL");
    expect(await database.db.select().from(confirmedMemories)).toHaveLength(1);
    assertCleanTelemetry(stack, [
      "INVENTED_MEMORY_SENTINEL",
      "oolong",
      "CONFIRMED_TEA_SENTINEL",
      "green tea",
    ]);
  });

  it("bounds turn context below the configured char budget and keeps the latest messages", async () => {
    const stack = createOrchestratorTestStack({
      db: database.db,
      maxContextChars: 4_000,
      maxContextMessages: 5,
    });
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    const now = stack.clock.now();
    await database.db.insert(ownerProfiles).values({
      id: randomUUID(),
      accountId: owner.accountId,
      availabilityText: "P".repeat(2_000),
      preferencesText: "Q".repeat(2_000),
      boundariesText: "R".repeat(2_000),
      createdAt: now,
      updatedAt: now,
    });
    await database.db.insert(responseDesigns).values({
      id: randomUUID(),
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      instructionText: "S".repeat(2_000),
      createdAt: now,
      updatedAt: now,
    });
    for (let index = 0; index < 4; index += 1) {
      await database.db.insert(sessionMessages).values({
        id: randomUUID(),
        ownerSessionId: session.id,
        senderKind: "owner",
        senderAccountId: owner.accountId,
        senderPersonalAgentId: null,
        body: `OLD_MESSAGE_${index}_` + "O".repeat(3_000),
        createdAt: new Date(now.getTime() - (10 - index) * 1000),
      });
    }
    stack.transport.enqueue(completion({ answer: "Bounded answer." }));

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "LATEST_OWNER_MESSAGE_SENTINEL please answer briefly" },
    });
    expect(response.status).toBe(201);
    expect(asRecord(response.body)["status"]).toBe("completed");
    const prompt = stack.transport.requests[0]?.userMessage ?? "";
    expect(prompt.length).toBeLessThanOrEqual(4_000);
    const parsed = JSON.parse(prompt) as Record<string, unknown>;
    expect(JSON.stringify(parsed)).toContain("LATEST_OWNER_MESSAGE_SENTINEL");
    expect(Array.isArray(parsed["messages"])).toBe(true);
    expect(JSON.stringify(parsed)).toContain("disclosureWins");
  });
});
