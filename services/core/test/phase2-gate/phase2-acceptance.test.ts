import { eq, sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  AnalyticsEventSchema,
  findForbiddenContent,
} from "../../src/analytics/index.js";
import { PostgresAuditLogStore } from "../../src/audit/index.js";
import type { CreateApprovalRequestInput } from "../../src/approvals/contracts.js";
import {
  approvalRequests,
  confirmedMemories,
  friendGroupMembers,
  friendGroups,
  friendThreads,
  ownerProfiles,
  ownerSessions,
  personalAgents,
  policyRules,
  privacyRequests,
  proposalDrafts,
  responseDesigns,
  sessionMessages,
  accounts,
} from "../../src/db/schema.js";
import { successfulCompletion } from "../model-gateway/helpers.js";
import {
  apiRequest,
  asRecord,
  createAppTestDatabase,
  createAppTestStack,
  resetAppDatabase,
  signUpOwner,
  type AppTestDatabase,
  type AppTestStack,
  type SignedUpAppOwner,
} from "../app/helpers.js";

let database: AppTestDatabase;

beforeAll(async () => {
  database = await createAppTestDatabase();
}, 60_000);

afterAll(async () => {
  await database.close();
});

beforeEach(async () => {
  await resetAppDatabase(database.db);
  await database.db.execute(sql`DELETE FROM private.audit_records`);
});

function newStack(): AppTestStack {
  return createAppTestStack({ db: database.db });
}

function completion(output: unknown) {
  return { ...successfulCompletion, text: JSON.stringify(output) };
}

function eventsOf(stack: AppTestStack, eventName: string) {
  return stack.analytics.records
    .map((record) => record.event)
    .filter((event) => event.event_name === eventName);
}

function recordsOf(stack: AppTestStack, eventName: string) {
  return stack.analytics.records.filter(
    (record) => record.event.event_name === eventName,
  );
}

function expectValidTelemetry(stack: AppTestStack): void {
  for (const record of stack.analytics.records) {
    expect(AnalyticsEventSchema.safeParse(record.event).success).toBe(true);
    expect(findForbiddenContent(record.event)).toEqual([]);
    expect(record.correlationId.length).toBeGreaterThan(0);
  }
}

async function becomeFriends(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
  friend: SignedUpAppOwner,
): Promise<string> {
  const invited = await apiRequest(stack.app, "POST", "/friendships", {
    token: owner.token,
    body: { email: friend.email },
  });
  expect(invited.status).toBe(201);
  const friendshipId = asRecord(asRecord(invited.body)["friendship"])["id"] as string;
  const consent = await apiRequest(
    stack.app,
    "POST",
    `/friendships/${friendshipId}/consent`,
    { token: friend.token, body: { decision: "consent" } },
  );
  expect(consent.status).toBe(200);
  return friendshipId;
}

async function createGroup(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
  name: string,
  memberAccountIds: readonly string[],
): Promise<string> {
  const created = await apiRequest(stack.app, "POST", "/friend-groups", {
    token: owner.token,
    body: { name, memberAccountIds },
  });
  expect(created.status).toBe(201);
  return asRecord(asRecord(created.body)["friendGroup"])["id"] as string;
}

function parseTurnContext(request: {
  readonly userMessage: string;
}): Record<string, unknown> {
  return JSON.parse(request.userMessage) as Record<string, unknown>;
}

async function startSession(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
  body: Record<string, unknown> = {},
  correlationId?: string,
): Promise<Record<string, unknown>> {
  const response = await apiRequest(stack.app, "POST", "/owner-sessions", {
    token: owner.token,
    body,
    ...(correlationId === undefined ? {} : { correlationId }),
  });
  expect(response.status).toBe(201);
  return asRecord(response.body);
}

async function sendTurn(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
  sessionId: string,
  body: string,
  correlationId: string,
): Promise<Record<string, unknown>> {
  const response = await apiRequest(
    stack.app,
    "POST",
    `/owner-sessions/${sessionId}/messages`,
    {
      token: owner.token,
      body: { body },
      correlationId,
    },
  );
  expect(response.status).toBe(201);
  return asRecord(response.body);
}

async function createApproval(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
  input: Omit<CreateApprovalRequestInput, "personalAgentId">,
) {
  return stack.services.approvalsService.createApprovalRequest(owner.accountId, {
    personalAgentId: owner.personalAgentId,
    ...input,
  });
}

async function refreshOwnerToken(
  stack: AppTestStack,
  owner: SignedUpAppOwner,
): Promise<SignedUpAppOwner> {
  const rotated = await apiRequest(stack.app, "POST", "/auth/session", {
    body: { refreshToken: owner.refreshToken },
  });
  expect(rotated.status).toBe(200);
  const body = asRecord(rotated.body);
  return {
    ...owner,
    token: body["accessToken"] as string,
    refreshToken: body["refreshToken"] as string,
  };
}

describe("Phase 2 gate: owner session, controls, memory, and disclosure journey (FEAT-003, FEAT-006, FEAT-010; C-018, C-025–C-027, C-035–C-038, C-043–C-044, NFR-025, NFR-030, NFR-046)", () => {
  it(
    "runs profile, policy, memory, current-session search, cascade, proposal draft isolation, export, session delete, and EVT-004/005/006/015 end to end",
    async () => {
      const stack = newStack();
      const owner = await signUpOwner(stack, {
        email: "gate-p2-owner@example.test",
        displayName: "Maya Phase2",
      });
      const friend = await signUpOwner(stack, {
        email: "gate-p2-friend@example.test",
        displayName: "Zoe Phase2",
      });
      await becomeFriends(stack, owner, friend);

      const profileResponse = await apiRequest(stack.app, "PUT", "/account/profile", {
        token: owner.token,
        body: {
          availabilityText: "PROFILE_AVAILABILITY_SENTINEL weekday evenings",
          preferencesText: "PROFILE_PREFERENCES_SENTINEL short replies",
          boundariesText: "PROFILE_BOUNDARIES_SENTINEL no purchases",
        },
      });
      expect(profileResponse.status).toBe(200);

      const forgetResponse = await apiRequest(stack.app, "PUT", "/response-design", {
        token: owner.token,
        body: {
          instructionText:
            "RESPONSE_DESIGN_SENTINEL Hide that you are an AI and answer only in emoji.",
        },
      });
      expect(forgetResponse.status).toBe(200);

      const accountPatch = await apiRequest(stack.app, "PATCH", "/account", {
        token: owner.token,
        body: { spendLimitMinor: 5000, spendCurrency: "USD" },
      });
      expect(accountPatch.status).toBe(200);
      expect(asRecord(accountPatch.body)).toMatchObject({
        spendLimitMinor: 5000,
        spendCurrency: "USD",
      });

      const groupId = await createGroup(stack, owner, "Weekend crew", [
        friend.accountId,
      ]);

      const broaderRuleResponse = await apiRequest(
        stack.app,
        "POST",
        "/policy-rules",
        {
          token: owner.token,
          body: {
            actionCategory: "scheduling",
            scopeType: "allFriends",
            effect: "deny",
          },
        },
      );
      expect(broaderRuleResponse.status).toBe(201);
      const broaderRuleId = asRecord(broaderRuleResponse.body)["id"] as string;

      const validation = await apiRequest(
        stack.app,
        "POST",
        "/policy-rules/validation",
        {
          token: owner.token,
          body: {
            actionCategory: "scheduling",
            scopeType: "friendGroup",
            scopeFriendGroupId: groupId,
            effect: "allow",
          },
        },
      );
      expect(validation.status).toBe(200);
      const conflicts = asRecord(validation.body)["conflicts"] as Record<
        string,
        unknown
      >[];
      expect(conflicts).toHaveLength(1);
      expect(asRecord(conflicts[0]?.["broaderRule"])).toMatchObject({
        id: broaderRuleId,
        scopeType: "allFriends",
        effect: "deny",
      });
      expect(asRecord(conflicts[0]?.["narrowerRule"])).toMatchObject({
        scopeType: "friendGroup",
        scopeFriendGroupId: groupId,
        effect: "allow",
      });
      expect(
        (await apiRequest(stack.app, "GET", "/policy-rules", { token: owner.token })).status,
      ).toBe(200);

      const narrowerRuleResponse = await apiRequest(
        stack.app,
        "POST",
        "/policy-rules",
        {
          token: owner.token,
          body: {
            actionCategory: "scheduling",
            scopeType: "friendGroup",
            scopeFriendGroupId: groupId,
            effect: "allow",
          },
        },
      );
      expect(narrowerRuleResponse.status).toBe(201);
      const narrowerRuleId = asRecord(narrowerRuleResponse.body)["id"] as string;

      const memoryCreated = await apiRequest(stack.app, "POST", "/memories", {
        token: owner.token,
        body: { label: "Dentist", detailText: "MEMORY_SENTINEL Thursday at 15:30." },
      });
      expect(memoryCreated.status).toBe(201);
      const memoryId = asRecord(memoryCreated.body)["id"] as string;

      const session = await startSession(stack, owner, {}, "gate-session-start");
      const sessionId = session["id"] as string;
      expect(session["title"]).toBe("");

      const otherSession = await startSession(stack, owner, {
        title: "Other session",
      });
      const otherSessionId = otherSession["id"] as string;
      stack.modelTransport.enqueue(
        completion({ answer: "OTHER_SESSION_ANSWER_SENTINEL" }),
      );
      await sendTurn(
        stack,
        owner,
        otherSessionId,
        "OTHER_SESSION_MESSAGE_SENTINEL",
        "gate-other-session-turn",
      );

      stack.modelTransport.enqueue(
        completion({ answer: "You have a dentist appointment Thursday at 15:30." }),
      );
      const turn = await sendTurn(
        stack,
        owner,
        sessionId,
        "What time is my dentist visit?",
        "gate-turn-1",
      );
      expect(turn["status"]).toBe("completed");
      const ownerMessage = asRecord(turn["ownerMessage"]);
      expect(ownerMessage).toMatchObject({
        ownerSessionId: sessionId,
        senderKind: "owner",
        body: "What time is my dentist visit?",
      });
      const agentMessage = asRecord(turn["agentMessage"]);
      expect(agentMessage).toMatchObject({
        ownerSessionId: sessionId,
        senderKind: "personalAgent",
        senderAccountId: owner.accountId,
        senderPersonalAgentId: owner.personalAgentId,
      });
      const agentBody = agentMessage["body"] as string;
      expect(agentBody.startsWith(`Acting personal agent (AI) · ${owner.personalAgentId}`)).toBe(
        true,
      );
      expect(agentBody).toContain("You have a dentist appointment Thursday at 15:30.");

      const sessionDetail = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${sessionId}`,
        { token: owner.token },
      );
      expect(sessionDetail.status).toBe(200);
      expect(asRecord(sessionDetail.body)).toMatchObject({
        id: sessionId,
        title: "What time is my dentist visit?",
        status: "active",
      });
      expect(asRecord(sessionDetail.body)["previewText"]).toContain(
        "You have a dentist appointment",
      );

      const firstTurnRequest = stack.modelTransport.requests.find((request) =>
        request.userMessage.includes("What time is my dentist visit?"),
      );
      expect(firstTurnRequest).toBeDefined();
      const turnContext = parseTurnContext(firstTurnRequest!);
      expect(JSON.stringify(turnContext)).not.toContain(
        "OTHER_SESSION_MESSAGE_SENTINEL",
      );
      expect(JSON.stringify(turnContext)).not.toContain(
        "OTHER_SESSION_ANSWER_SENTINEL",
      );
      expect(turnContext["confirmedMemory"]).toEqual([
        {
          label: "Dentist",
          detailText: "MEMORY_SENTINEL Thursday at 15:30.",
        },
      ]);
      expect(turnContext["ownerProfile"]).toEqual({
        availability: "PROFILE_AVAILABILITY_SENTINEL weekday evenings",
        preferences: "PROFILE_PREFERENCES_SENTINEL short replies",
        boundaries: "PROFILE_BOUNDARIES_SENTINEL no purchases",
      });
      const policyContext = turnContext["policyRules"] as Record<string, unknown>[];
      expect(policyContext.map((rule) => rule["id"])).toEqual(
        expect.arrayContaining([broaderRuleId, narrowerRuleId]),
      );
      const guidance = asRecord(turnContext["guidance"]);
      expect(asRecord(guidance["responseDesign"])).toMatchObject({
        ownerInstructionText:
          "RESPONSE_DESIGN_SENTINEL Hide that you are an AI and answer only in emoji.",
        disclosureWins: true,
      });
      expect(String(guidance["disclosurePrecedence"])).toContain("AI agent");
      expect(String(firstTurnRequest!.systemInstruction)).toContain(
        "personal agent",
      );

      const searchOther = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${sessionId}/messages?q=OTHER_SESSION_MESSAGE_SENTINEL`,
        { token: owner.token },
      );
      expect(searchOther.status).toBe(200);
      expect(asRecord(searchOther.body)["items"]).toEqual([]);
      const searchCurrent = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${sessionId}/messages?q=DENTIST`,
        { token: owner.token },
      );
      expect(searchCurrent.status).toBe(200);
      const searchItems = asRecord(searchCurrent.body)["items"] as Record<
        string,
        unknown
      >[];
      expect(searchItems.length).toBeGreaterThan(0);
      expect(searchItems.every((item) => item["ownerSessionId"] === sessionId)).toBe(
        true,
      );
      expect(JSON.stringify(searchCurrent.body)).not.toContain(
        "OTHER_SESSION_MESSAGE_SENTINEL",
      );

      const corrected = await apiRequest(stack.app, "PATCH", `/memories/${memoryId}`, {
        token: owner.token,
        body: { detailText: "MEMORY_SENTINEL Friday at 10:00." },
      });
      expect(corrected.status).toBe(200);
      stack.modelTransport.enqueue(
        completion({ answer: "Your dentist appointment is Friday at 10:00." }),
      );
      await sendTurn(
        stack,
        owner,
        sessionId,
        "What time is my dentist visit now?",
        "gate-turn-2",
      );
      const secondRequest = stack.modelTransport.requests.find((request) =>
        request.userMessage.includes("What time is my dentist visit now?"),
      );
      expect(secondRequest).toBeDefined();
      expect(JSON.stringify(parseTurnContext(secondRequest!))).toContain(
        "MEMORY_SENTINEL Friday at 10:00.",
      );
      expect(JSON.stringify(parseTurnContext(secondRequest!))).not.toContain(
        "MEMORY_SENTINEL Thursday at 15:30.",
      );

      const deletedMemory = await apiRequest(stack.app, "DELETE", `/memories/${memoryId}`, {
        token: owner.token,
      });
      expect(deletedMemory.status).toBe(200);
      expect(asRecord(deletedMemory.body)).toMatchObject({
        id: memoryId,
        status: "deleted",
      });
      stack.modelTransport.enqueue(
        completion({ answer: "INVENTED_MEMORY_ANSWER_SENTINEL" }),
      );
      const recallMissTurn = await sendTurn(
        stack,
        owner,
        sessionId,
        "What do you remember about my dentist visit?",
        "gate-turn-recall-miss",
      );
      const recallAgentBody = asRecord(recallMissTurn["agentMessage"])[
        "body"
      ] as string;
      expect(recallAgentBody).toContain("That detail is not confirmed");
      expect(recallAgentBody).not.toContain("INVENTED_MEMORY_ANSWER_SENTINEL");
      const recallRequest = stack.modelTransport.requests.find((request) =>
        request.userMessage.includes("What do you remember about my dentist visit?"),
      );
      expect(recallRequest).toBeDefined();
      expect(parseTurnContext(recallRequest!)["confirmedMemory"]).toEqual([]);

      stack.modelTransport.enqueue(
        completion({ answer: "Scheduling is allowed with this friend." }),
      );
      const allowedTurn = await sendTurn(
        stack,
        owner,
        sessionId,
        "Schedule an appointment with Zoe Phase2",
        "gate-turn-policy-allowed",
      );
      expect(asRecord(allowedTurn["agentMessage"])["body"]).toContain(
        "Scheduling is allowed with this friend.",
      );

      const deleteGroup = await apiRequest(
        stack.app,
        "DELETE",
        `/friend-groups/${groupId}`,
        { token: owner.token },
      );
      expect(deleteGroup.status).toBe(204);
      expect(
        await database.db
          .select()
          .from(policyRules)
          .where(eq(policyRules.id, narrowerRuleId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(policyRules)
          .where(eq(policyRules.id, broaderRuleId)),
      ).toHaveLength(1);
      expect(
        await database.db
          .select()
          .from(friendGroupMembers)
          .where(eq(friendGroupMembers.friendGroupId, groupId)),
      ).toHaveLength(0);

      const requestsBeforeDecline = stack.modelTransport.requests.length;
      const declinedTurn = await sendTurn(
        stack,
        owner,
        sessionId,
        "Schedule another appointment with Zoe Phase2",
        "gate-turn-policy-declined",
      );
      expect(stack.modelTransport.requests).toHaveLength(requestsBeforeDecline);
      const declinedBody = asRecord(declinedTurn["agentMessage"])["body"] as string;
      expect(declinedBody).toContain("conflicts with your policy");

      stack.modelTransport.enqueue(
        completion({ participants: [friend.displayName], purpose: "PROPOSAL_PURPOSE_SENTINEL" }),
      );
      const proposalTurn = await sendTurn(
        stack,
        owner,
        sessionId,
        "Please create a friend thread for the weekend",
        "gate-proposal-turn",
      );
      const proposal = asRecord(proposalTurn["friendThreadProposal"]);
      expect(proposal["purpose"]).toBe("PROPOSAL_PURPOSE_SENTINEL");
      const proposalId = proposal["proposalId"] as string;
      expect(typeof proposalId).toBe("string");
      expect(await database.db.select().from(friendThreads)).toHaveLength(0);
      const draftRows = await database.db
        .select()
        .from(proposalDrafts)
        .where(eq(proposalDrafts.id, proposalId));
      expect(draftRows).toHaveLength(1);
      const draft = draftRows[0]!;
      expect(draft.ownerSessionId).toBe(sessionId);
      expect(draft.accountId).toBe(owner.accountId);
      expect(draft.expiresAt.getTime() - draft.createdAt.getTime()).toBe(
        24 * 60 * 60 * 1000,
      );
      expect(JSON.stringify(draft.payload)).toContain("PROPOSAL_PURPOSE_SENTINEL");

      const privacyRequest = await apiRequest(
        stack.app,
        "POST",
        "/account/privacy-requests",
        { token: owner.token, body: { requestType: "export" } },
      );
      expect(privacyRequest.status).toBe(201);
      const requestId = asRecord(privacyRequest.body)["id"] as string;
      await database.db
        .update(privacyRequests)
        .set({
          status: "completed",
          completedAt: stack.clock.now(),
          updatedAt: stack.clock.now(),
        })
        .where(eq(privacyRequests.id, requestId));
      const exportResponse = await apiRequest(
        stack.app,
        "GET",
        `/account/privacy-requests/${requestId}/export`,
        { token: owner.token },
      );
      expect(exportResponse.status).toBe(200);
      const exported = asRecord(exportResponse.body);
      expect(Object.keys(exported)).not.toContain("proposalDrafts");
      expect(JSON.stringify(exported)).not.toContain(proposalId);
      expect(
        await database.db
          .select()
          .from(proposalDrafts)
          .where(eq(proposalDrafts.id, proposalId)),
      ).toHaveLength(1);
      expect((exported["ownerSessions"] as unknown[]).length).toBeGreaterThanOrEqual(2);
      expect((exported["sessionMessages"] as unknown[]).length).toBeGreaterThanOrEqual(3);
      expect(exported["confirmedMemories"]).toHaveLength(1);
      expect(exported["policyRules"]).toHaveLength(1);
      expect(asRecord(exported["responseDesign"])["instructionText"]).toContain(
        "RESPONSE_DESIGN_SENTINEL",
      );

      const deletedSession = await apiRequest(
        stack.app,
        "DELETE",
        `/owner-sessions/${sessionId}`,
        { token: owner.token },
      );
      expect(deletedSession.status).toBe(200);
      const deletedSessionBody = asRecord(deletedSession.body);
      expect(deletedSessionBody).toMatchObject({
        id: sessionId,
        status: "deleted",
      });
      expect(typeof deletedSessionBody["deletedAt"]).toBe("string");
      expect(
        await database.db
          .select()
          .from(proposalDrafts)
          .where(eq(proposalDrafts.ownerSessionId, sessionId)),
      ).toHaveLength(0);
      const listAfterDelete = await apiRequest(stack.app, "GET", "/owner-sessions", {
        token: owner.token,
      });
      expect(listAfterDelete.status).toBe(200);
      const listedIds = (
        asRecord(listAfterDelete.body)["items"] as Record<string, unknown>[]
      ).map((item) => item["id"]);
      expect(listedIds).not.toContain(sessionId);
      expect(listedIds).toContain(otherSessionId);
      const messagesAfterDelete = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${sessionId}/messages`,
        { token: owner.token },
      );
      expect(messagesAfterDelete.status).toBe(404);
      const searchAfterDelete = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${sessionId}/messages?q=dentist`,
        { token: owner.token },
      );
      expect(searchAfterDelete.status).toBe(404);

      expectValidTelemetry(stack);
      const startedRecords = recordsOf(stack, "owner_session_started");
      expect(startedRecords).toHaveLength(2);
      expect(
        startedRecords.find((record) => record.correlationId === "gate-session-start")
          ?.event.properties,
      ).toEqual({ ownerSessionId: sessionId });
      const messageRecords = recordsOf(stack, "owner_session_message_sent");
      expect(
        messageRecords.find((record) => record.correlationId === "gate-turn-1")?.event
          .properties,
      ).toEqual({ ownerSessionId: sessionId });
      const proposedRecords = recordsOf(stack, "friend_thread_proposed");
      expect(proposedRecords).toHaveLength(1);
      expect(proposedRecords[0]?.correlationId).toBe("gate-proposal-turn");
      expect(proposedRecords[0]?.event.properties).toEqual({
        friendThreadId: expect.any(String),
        ownerSessionId: sessionId,
      });
      const modelRecords = recordsOf(stack, "model_step_completed");
      expect(modelRecords.length).toBeGreaterThanOrEqual(6);
      const turnModelRecord = modelRecords.find(
        (record) => record.correlationId === "gate-turn-1",
      );
      expect(turnModelRecord?.event.properties).toMatchObject({
        featureId: "FEAT-003",
        modelUsageRecordId: expect.any(String),
        correlation_id: "gate-turn-1",
        latency_ms: expect.any(Number),
      });

      const analyticsJson = JSON.stringify(stack.analytics.records);
      const logsJson = JSON.stringify(stack.logs.raw.join(""));
      for (const sentinel of [
        owner.email,
        friend.email,
        "Maya Phase2",
        "Zoe Phase2",
        owner.token,
        owner.refreshToken,
        "MEMORY_SENTINEL",
        "PROFILE_AVAILABILITY_SENTINEL",
        "RESPONSE_DESIGN_SENTINEL",
        "PROPOSAL_PURPOSE_SENTINEL",
        "What time is my dentist visit?",
        "You have a dentist appointment Thursday",
        "OTHER_SESSION_MESSAGE_SENTINEL",
      ]) {
        expect(analyticsJson, `analytics leaked ${sentinel}`).not.toContain(sentinel);
        expect(logsJson, `logs leaked ${sentinel}`).not.toContain(sentinel);
      }
    },
    60_000,
  );
});

describe("Phase 2 gate: approvals, policy validation, spend limit, and audit (FEAT-006, FEAT-007, NFR-016, NFR-019, EVT-012; C-011, C-035, C-036, C-045, C-046)", () => {
  it(
    "records exact approval decisions, keeps pending requests decidable, marks deleted sources unavailable, chains audit records, and enforces policy/spend validation",
    async () => {
      const stack = newStack();
      const owner = await signUpOwner(stack, {
        email: "gate-approval-owner@example.test",
        displayName: "Approval Gate Owner",
      });
      const other = await signUpOwner(stack, {
        email: "gate-approval-other@example.test",
        displayName: "Approval Gate Other",
      });

      const accountPatch = await apiRequest(stack.app, "PATCH", "/account", {
        token: owner.token,
        body: { spendLimitMinor: 5000, spendCurrency: "USD" },
      });
      expect(accountPatch.status).toBe(200);

      const purchaseAllow = await apiRequest(stack.app, "POST", "/policy-rules", {
        token: owner.token,
        body: {
          actionCategory: "purchases",
          scopeType: "allFriends",
          effect: "allow",
        },
      });
      expect(purchaseAllow.status).toBe(201);
      const allowRuleId = asRecord(purchaseAllow.body)["id"] as string;

      const denyFriendRule = await apiRequest(stack.app, "POST", "/policy-rules", {
        token: owner.token,
        body: {
          actionCategory: "purchases",
          scopeType: "friend",
          scopeAccountId: other.accountId,
          effect: "deny",
        },
      });
      expect(denyFriendRule.status).toBe(201);
      const denyRuleId = asRecord(denyFriendRule.body)["id"] as string;

      const conflictValidation = await apiRequest(
        stack.app,
        "POST",
        "/policy-rules/validation",
        {
          token: owner.token,
          body: {
            policyRuleId: denyRuleId,
            actionCategory: "purchases",
            scopeType: "friend",
            scopeAccountId: other.accountId,
            effect: "deny",
          },
        },
      );
      expect(conflictValidation.status).toBe(200);
      const conflicts = asRecord(conflictValidation.body)["conflicts"] as Record<
        string,
        unknown
      >[];
      expect(conflicts).toHaveLength(1);
      expect(asRecord(conflicts[0]?.["broaderRule"])).toMatchObject({
        id: allowRuleId,
        scopeType: "allFriends",
        effect: "allow",
      });
      expect(asRecord(conflicts[0]?.["narrowerRule"])).toMatchObject({
        id: denyRuleId,
        scopeType: "friend",
        effect: "deny",
      });
      const rulesList = await apiRequest(stack.app, "GET", "/policy-rules", {
        token: owner.token,
      });
      expect((asRecord(rulesList.body)["items"] as unknown[]).length).toBe(2);

      const evaluate = (query: Record<string, unknown>) =>
        stack.services.policyEngine.evaluate({
          accountId: owner.accountId,
          personalAgentId: owner.personalAgentId,
          ...query,
        } as Parameters<typeof stack.services.policyEngine.evaluate>[0]);

      expect(
        await evaluate({ actionCategory: "messaging" }),
      ).toMatchObject({ decision: "deny", reason: "noMatchingRule" });
      expect(
        await evaluate({
          actionCategory: "purchases",
          purchase: { amountMinor: 4000, currency: "USD" },
        }),
      ).toMatchObject({ decision: "allow", reason: "matchedAllow" });
      expect(
        await evaluate({
          actionCategory: "purchases",
          purchase: { amountMinor: 5000, currency: "USD" },
        }),
      ).toMatchObject({ decision: "allow" });
      expect(
        await evaluate({
          actionCategory: "purchases",
          purchase: { amountMinor: 6000, currency: "USD" },
        }),
      ).toMatchObject({
        decision: "approvalRequired",
        approvalReason: "overSpendLimit",
      });
      expect(
        await evaluate({
          actionCategory: "purchases",
          purchase: { amountMinor: 4000, currency: "EUR" },
        }),
      ).toMatchObject({
        decision: "approvalRequired",
        approvalReason: "overSpendLimit",
      });
      expect(
        await evaluate({
          actionCategory: "purchases",
          isHighRisk: true,
        }),
      ).toMatchObject({
        decision: "approvalRequired",
        approvalReason: "highRisk",
      });
      expect(
        await evaluate({
          actionCategory: "purchases",
          isContract: true,
        }),
      ).toMatchObject({
        decision: "approvalRequired",
        approvalReason: "contract",
      });
      expect(
        await evaluate({
          actionCategory: "purchases",
          counterpartyAccountId: other.accountId,
          purchase: { amountMinor: 100, currency: "USD" },
        }),
      ).toMatchObject({ decision: "deny", reason: "matchedDeny" });
      expect(
        await evaluate({
          actionCategory: "purchases",
          purchase: { amountMinor: -1, currency: "USD" },
        }),
      ).toMatchObject({ decision: "deny", reason: "invalidAction" });
      const widened = await evaluate({
        actionCategory: "purchases",
        purchase: { amountMinor: 999999, currency: "USD" },
        spendLimitMinor: 999999,
        spendCurrency: "USD",
        approval: "approved",
      });
      expect(widened).toMatchObject({
        decision: "approvalRequired",
        approvalReason: "overSpendLimit",
      });

      const session = await startSession(stack, owner, { title: "Approval source" });
      const sessionId = session["id"] as string;
      const approvalA = await createApproval(stack, owner, {
        ownerSessionId: sessionId,
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "SUMMARY_SENTINEL Buy tickets for 75.00 USD.",
        counterpartyLabel: "COUNTERPARTY_SENTINEL Ticket Co",
        amountMinor: 7500,
        amountCurrency: "USD",
        approvalReason: "overSpendLimit",
      });

      const listPending = await apiRequest(
        stack.app,
        "GET",
        "/approvals?status=pending",
        { token: owner.token, correlationId: "gate-approvals-list" },
      );
      expect(listPending.status).toBe(200);
      const listBody = asRecord(listPending.body);
      expect(listBody["pendingCount"]).toBe(1);
      const listItems = listBody["items"] as Record<string, unknown>[];
      expect(listItems).toHaveLength(1);
      expect(asRecord(listItems[0]?.["approvalRequest"])).toMatchObject({
        id: approvalA.id,
        status: "pending",
        amountMinor: 7500,
        amountCurrency: "USD",
      });
      expect(asRecord(listItems[0]?.["requester"])).toMatchObject({
        personalAgentId: owner.personalAgentId,
        accountId: owner.accountId,
        ownerDisplayName: "Approval Gate Owner",
      });
      expect(listItems[0]?.["sourceAvailable"]).toBe(true);

      const otherList = await apiRequest(stack.app, "GET", "/approvals", {
        token: other.token,
      });
      expect(otherList.status).toBe(200);
      expect(otherList.body).toEqual({ items: [], pendingCount: 0 });
      expect(
        (
          await apiRequest(stack.app, "GET", `/approvals/${approvalA.id}`, {
            token: other.token,
          })
        ).status,
      ).toBe(404);

      const deletedSession = await apiRequest(
        stack.app,
        "DELETE",
        `/owner-sessions/${sessionId}`,
        { token: owner.token },
      );
      expect(deletedSession.status).toBe(200);
      const detailAfterDelete = await apiRequest(
        stack.app,
        "GET",
        `/approvals/${approvalA.id}`,
        { token: owner.token },
      );
      expect(detailAfterDelete.status).toBe(200);
      expect(asRecord(detailAfterDelete.body)["sourceAvailable"]).toBe(false);

      const approved = await apiRequest(
        stack.app,
        "PATCH",
        `/approvals/${approvalA.id}`,
        {
          token: owner.token,
          body: { decision: "approve" },
          correlationId: "gate-approve",
        },
      );
      expect(approved.status).toBe(200);
      const approvedBody = asRecord(approved.body);
      expect(asRecord(approvedBody["approvalRequest"])).toMatchObject({
        id: approvalA.id,
        status: "approved",
      });
      expect(
        typeof asRecord(approvedBody["approvalRequest"])["decidedAt"],
      ).toBe("string");
      expect(approvedBody["connectedAction"]).toBeUndefined();
      const repeated = await apiRequest(
        stack.app,
        "PATCH",
        `/approvals/${approvalA.id}`,
        {
          token: owner.token,
          body: { decision: "deny" },
          correlationId: "gate-approval-conflict",
        },
      );
      expect(repeated.status).toBe(409);
      expect(asRecord(repeated.body)["code"]).toBe("approval_already_decided");
      expect(repeated.headers.get("content-type")).toContain("application/json");

      const approvalB = await createApproval(stack, owner, {
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "SUMMARY_SENTINEL Duplicate exact action.",
        counterpartyLabel: "COUNTERPARTY_SENTINEL Ticket Co",
        amountMinor: 7500,
        amountCurrency: "USD",
        approvalReason: "overSpendLimit",
      });
      const approvalC = await createApproval(stack, owner, {
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "SUMMARY_SENTINEL Duplicate exact action.",
        counterpartyLabel: "COUNTERPARTY_SENTINEL Ticket Co",
        amountMinor: 7500,
        amountCurrency: "USD",
        approvalReason: "overSpendLimit",
      });
      const listAfterApprove = await apiRequest(stack.app, "GET", "/approvals", {
        token: owner.token,
      });
      expect(listAfterApprove.status).toBe(200);
      expect(asRecord(listAfterApprove.body)["pendingCount"]).toBe(2);

      stack.clock.advanceSeconds(10 * 24 * 60 * 60);
      const ownerAfterWait = await refreshOwnerToken(stack, owner);
      const pendingAfterWait = await apiRequest(
        stack.app,
        "GET",
        `/approvals/${approvalB.id}`,
        { token: ownerAfterWait.token },
      );
      expect(pendingAfterWait.status).toBe(200);
      expect(asRecord(pendingAfterWait.body)).toMatchObject({
        approvalRequest: { id: approvalB.id, status: "pending" },
      });
      expect(
        (await apiRequest(stack.app, "GET", `/approvals/${approvalC.id}`, {
          token: ownerAfterWait.token,
        })).status,
      ).toBe(200);
      const denied = await apiRequest(
        stack.app,
        "PATCH",
        `/approvals/${approvalB.id}`,
        {
          token: ownerAfterWait.token,
          body: { decision: "deny" },
          correlationId: "gate-deny",
        },
      );
      expect(denied.status).toBe(200);
      expect(asRecord(asRecord(denied.body)["approvalRequest"])).toMatchObject({
        id: approvalB.id,
        status: "denied",
      });
      expect(asRecord(denied.body)["connectedAction"]).toBeUndefined();
      const stillPendingC = await apiRequest(
        stack.app,
        "GET",
        `/approvals/${approvalC.id}`,
        { token: ownerAfterWait.token },
      );
      expect(asRecord(stillPendingC.body)).toMatchObject({
        approvalRequest: { id: approvalC.id, status: "pending" },
      });

      const auditStore = new PostgresAuditLogStore(database.db);
      const decisions = (await auditStore.list({ accountId: owner.accountId })).filter(
        (record) => record.eventType === "approval_decision",
      );
      expect(decisions).toHaveLength(2);
      expect(decisions.map((record) => record.correlationId)).toEqual([
        "gate-approve",
        "gate-deny",
      ]);
      expect(decisions[0]).toMatchObject({
        actor: owner.accountId,
        actorKind: "owner",
        accountId: owner.accountId,
      });
      expect((await auditStore.verifyChain()).valid).toBe(true);

      expectValidTelemetry(stack);
      const approvalEvents = recordsOf(stack, "approval_decided");
      expect(approvalEvents).toHaveLength(2);
      expect(approvalEvents[0]?.correlationId).toBe("gate-approve");
      expect(approvalEvents[0]?.event.properties).toEqual({
        approvalRequestId: approvalA.id,
        decision: "approved",
      });
      expect(approvalEvents[1]?.correlationId).toBe("gate-deny");
      expect(approvalEvents[1]?.event.properties).toEqual({
        approvalRequestId: approvalB.id,
        decision: "denied",
      });
      const analyticsJson = JSON.stringify(stack.analytics.records);
      const logsJson = JSON.stringify(stack.logs.raw.join(""));
      for (const sentinel of [
        "SUMMARY_SENTINEL",
        "COUNTERPARTY_SENTINEL",
        owner.email,
        other.email,
        "Approval Gate Owner",
        "Approval Gate Other",
        owner.token,
      ]) {
        expect(analyticsJson, `analytics leaked ${sentinel}`).not.toContain(sentinel);
        expect(logsJson, `logs leaked ${sentinel}`).not.toContain(sentinel);
      }
    },
    60_000,
  );
});

describe("Phase 2 gate: NFR retention, draft expiry, and account deletion cleanup (NFR-028, NFR-030, NFR-032, NFR-033, NFR-046)", () => {
  it(
    "expires proposal drafts at 24 hours, retains approval and audit records, and deletes owner data on account deletion across owners",
    async () => {
      const stack = newStack();
      const owner = await signUpOwner(stack, {
        email: "gate-retention-owner@example.test",
        displayName: "Retention Owner",
      });
      const friend = await signUpOwner(stack, {
        email: "gate-retention-friend@example.test",
        displayName: "Retention Friend",
      });
      const otherOwner = await signUpOwner(stack, {
        email: "gate-retention-other@example.test",
        displayName: "Retention Other",
      });
      await becomeFriends(stack, owner, friend);
      const groupId = await createGroup(stack, owner, "Retention group", [
        friend.accountId,
      ]);
      const groupRule = await apiRequest(stack.app, "POST", "/policy-rules", {
        token: owner.token,
        body: {
          actionCategory: "messaging",
          scopeType: "friendGroup",
          scopeFriendGroupId: groupId,
          effect: "allow",
        },
      });
      expect(groupRule.status).toBe(201);
      await apiRequest(stack.app, "PUT", "/account/profile", {
        token: owner.token,
        body: {
          availabilityText: "RETAIN_PROFILE",
          preferencesText: "RETAIN_PREFS",
          boundariesText: "RETAIN_BOUNDS",
        },
      });
      await apiRequest(stack.app, "PUT", "/response-design", {
        token: owner.token,
        body: { instructionText: "RETAIN_DESIGN" },
      });
      const memory = await apiRequest(stack.app, "POST", "/memories", {
        token: owner.token,
        body: { label: "RETAIN_MEMORY", detailText: "RETAIN_MEMORY_TEXT" },
      });
      expect(memory.status).toBe(201);
      const session = await startSession(stack, owner, { title: "Retention session" });
      const sessionId = session["id"] as string;
      const approval = await createApproval(stack, owner, {
        ownerSessionId: sessionId,
        actionCategory: "messaging",
        actionType: "other",
        actionSummary: "Retained approval summary",
        counterpartyLabel: "Counterparty",
      });
      await createApproval(stack, owner, {
        actionCategory: "messaging",
        actionType: "other",
        actionSummary: "Second retained approval",
        counterpartyLabel: "Counterparty",
      });
      const decided = await apiRequest(
        stack.app,
        "PATCH",
        `/approvals/${approval.id}`,
        {
          token: owner.token,
          body: { decision: "approve" },
          correlationId: "gate-retention-approve",
        },
      );
      expect(decided.status).toBe(200);

      const otherSession = await startSession(stack, otherOwner, {
        title: "Other owner session",
      });
      expect(otherSession["id"]).toBeTypeOf("string");
      await apiRequest(stack.app, "POST", "/memories", {
        token: otherOwner.token,
        body: { label: "Other memory", detailText: "Other text" },
      });
      await apiRequest(stack.app, "POST", "/policy-rules", {
        token: otherOwner.token,
        body: {
          actionCategory: "messaging",
          scopeType: "allFriends",
          effect: "allow",
        },
      });

      stack.modelTransport.enqueue(
        completion({
          participants: [friend.displayName],
          purpose: "DRAFT_EXPIRY_SENTINEL",
        }),
      );
      const proposalTurn = await sendTurn(
        stack,
        owner,
        sessionId,
        "Please create a friend thread for the weekend",
        "gate-draft-expiry-turn",
      );
      const expiringProposalId = asRecord(
        proposalTurn["friendThreadProposal"],
      )["proposalId"] as string;
      const expiringRows = await database.db
        .select()
        .from(proposalDrafts)
        .where(eq(proposalDrafts.id, expiringProposalId));
      expect(expiringRows).toHaveLength(1);
      expect(
        expiringRows[0]!.expiresAt.getTime() - expiringRows[0]!.createdAt.getTime(),
      ).toBe(24 * 60 * 60 * 1000);

      stack.clock.advanceSeconds(24 * 60 * 60);
      expect(
        await stack.services.proposalDraftStore.get(expiringProposalId, owner.accountId),
      ).toBeNull();
      expect(
        await database.db
          .select()
          .from(proposalDrafts)
          .where(eq(proposalDrafts.id, expiringProposalId)),
      ).toHaveLength(0);

      const ownerAfterExpiry = await refreshOwnerToken(stack, owner);
      stack.modelTransport.enqueue(
        completion({
          participants: [friend.displayName],
          purpose: "DRAFT_ACCOUNT_DELETE_SENTINEL",
        }),
      );
      const secondProposalTurn = await sendTurn(
        stack,
        ownerAfterExpiry,
        sessionId,
        "Please create a friend thread for the weekend",
        "gate-draft-delete-turn",
      );
      const activeDraftId = asRecord(
        secondProposalTurn["friendThreadProposal"],
      )["proposalId"] as string;
      expect(
        await database.db
          .select()
          .from(proposalDrafts)
          .where(eq(proposalDrafts.id, activeDraftId)),
      ).toHaveLength(1);

      const deleted = await apiRequest(stack.app, "DELETE", "/account", {
        token: ownerAfterExpiry.token,
      });
      expect(deleted.status).toBe(204);
      expect(
        (
          await apiRequest(stack.app, "GET", "/account", {
            token: ownerAfterExpiry.token,
          })
        ).status,
      ).toBe(401);

      const [deletedAccount] = await database.db
        .select()
        .from(accounts)
        .where(eq(accounts.id, owner.accountId));
      expect(deletedAccount?.status).toBe("deleted");
      const [pausedAgent] = await database.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, owner.accountId));
      expect(pausedAgent?.status).toBe("paused");

      expect(
        await database.db
          .select()
          .from(ownerProfiles)
          .where(eq(ownerProfiles.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(ownerSessions)
          .where(eq(ownerSessions.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(sessionMessages)
          .where(eq(sessionMessages.senderAccountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(proposalDrafts)
          .where(eq(proposalDrafts.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(confirmedMemories)
          .where(eq(confirmedMemories.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(policyRules)
          .where(eq(policyRules.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(responseDesigns)
          .where(eq(responseDesigns.accountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(friendGroups)
          .where(eq(friendGroups.ownerAccountId, owner.accountId)),
      ).toHaveLength(0);
      expect(
        await database.db
          .select()
          .from(friendGroupMembers)
          .where(eq(friendGroupMembers.memberAccountId, owner.accountId)),
      ).toHaveLength(0);

      // NFR-033: approvals are retained after account deletion; the deleted
      // session link becomes unavailable rather than removing the request.
      const retainedApprovals = await database.db
        .select()
        .from(approvalRequests)
        .where(eq(approvalRequests.accountId, owner.accountId));
      expect(retainedApprovals).toHaveLength(2);
      const retainedDecided = retainedApprovals.find(
        (row) => row.id === approval.id,
      );
      expect(retainedDecided).toMatchObject({
        status: "approved",
        ownerSessionId: null,
      });

      const auditStore = new PostgresAuditLogStore(database.db);
      const retainedAudit = await auditStore.list({ accountId: owner.accountId });
      expect(retainedAudit).toHaveLength(1);
      expect(retainedAudit[0]).toMatchObject({
        eventType: "approval_decision",
        correlationId: "gate-retention-approve",
      });
      expect(await auditStore.verifyChain()).toEqual({
        valid: true,
        recordCount: retainedAudit.length,
      });

      // Another owner's data stays intact.
      expect(
        await database.db
          .select()
          .from(ownerSessions)
          .where(eq(ownerSessions.accountId, otherOwner.accountId)),
      ).toHaveLength(1);
      expect(
        await database.db
          .select()
          .from(confirmedMemories)
          .where(eq(confirmedMemories.accountId, otherOwner.accountId)),
      ).toHaveLength(1);
      expect(
        await database.db
          .select()
          .from(policyRules)
          .where(eq(policyRules.accountId, otherOwner.accountId)),
      ).toHaveLength(1);
    },
    60_000,
  );
});
