import { sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  ApprovalDecisionResultSchema,
  ApprovalListResponseSchema,
  ApprovalRequestViewSchema,
  type CreateApprovalRequestInput,
} from "../../src/approvals/contracts.js";
import {
  ListPolicyRulesResponseSchema,
  PolicyRuleResponseSchema,
  ResponseDesignResponseSchema,
  ValidatePolicyRuleResponseSchema,
} from "../../src/controls/contracts.js";
import { ErrorResponseSchema } from "../../src/contracts/error.js";
import {
  friendThreads,
  proposalDrafts,
} from "../../src/db/schema.js";
import {
  OwnerSessionListResponseSchema,
  OwnerSessionSchema,
  SessionMessageListResponseSchema,
  SessionTurnResultSchema,
} from "../../src/sessions/contracts.js";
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
} from "./helpers.js";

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

function expectErrorEnvelope(body: unknown, code: string, correlationId?: string): void {
  const parsed = ErrorResponseSchema.parse(body);
  expect(parsed.code).toBe(code);
  expect(parsed.message.length).toBeGreaterThan(0);
  if (correlationId !== undefined) {
    expect(parsed.correlationId).toBe(correlationId);
  }
}

function completion(output: unknown) {
  return { ...successfulCompletion, text: JSON.stringify(output) };
}

describe("Phase 2 contract conformance (C-025–C-027, C-035–C-038, C-043–C-046)", () => {
  it("rejects every Phase 2 contract endpoint without an owner session and omits later-phase paths", async () => {
    const stack = newStack();
    const routes: readonly [string, string][] = [
      ["GET", "/policy-rules"],
      ["POST", "/policy-rules"],
      ["POST", "/policy-rules/validation"],
      ["PATCH", "/policy-rules/missing-rule"],
      ["DELETE", "/policy-rules/missing-rule"],
      ["GET", "/response-design"],
      ["PUT", "/response-design"],
      ["GET", "/memories"],
      ["POST", "/memories"],
      ["PATCH", "/memories/missing-memory"],
      ["DELETE", "/memories/missing-memory"],
      ["GET", "/approvals"],
      ["GET", "/approvals/missing-approval"],
      ["PATCH", "/approvals/missing-approval"],
      ["GET", "/owner-sessions"],
      ["POST", "/owner-sessions"],
      ["GET", "/owner-sessions/missing-session"],
      ["PATCH", "/owner-sessions/missing-session"],
      ["DELETE", "/owner-sessions/missing-session"],
      ["GET", "/owner-sessions/missing-session/messages"],
      ["POST", "/owner-sessions/missing-session/messages"],
    ];

    for (const [method, path] of routes) {
      const correlationId = `phase2-auth-${method}-${path}`;
      const response = await apiRequest(stack.app, method, path, { correlationId });
      expect(response.status, `${method} ${path}`).toBe(401);
      expectErrorEnvelope(response.body, "unauthorized", correlationId);
    }

    for (const path of [
      "/friend-threads",
      "/action-log",
      "/connected-accounts",
      "/payment-methods",
    ]) {
      const response = await apiRequest(stack.app, "GET", path, {
        correlationId: `phase2-later-${path.slice(1)}`,
      });
      expect(response.status, path).toBe(404);
      expectErrorEnvelope(response.body, "not_found");
    }
  });

  it("C-035–C-038 policy rules, conflict validation, edit/delete, and response design", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Controls Owner" });
    const friend = await signUpOwner(stack, { email: "controls-friend@example.test" });

    const emptyList = await apiRequest(stack.app, "GET", "/policy-rules", {
      token: owner.token,
      correlationId: "phase2-rules-empty",
    });
    expect(emptyList.status).toBe(200);
    expect(ListPolicyRulesResponseSchema.parse(emptyList.body)).toEqual({ items: [] });

    const invalidCreate = await apiRequest(stack.app, "POST", "/policy-rules", {
      token: owner.token,
      body: { actionCategory: "messaging", scopeType: "allFriends", effect: "allow", extra: true },
      correlationId: "phase2-rules-invalid",
    });
    expect(invalidCreate.status).toBe(400);
    expectErrorEnvelope(invalidCreate.body, "invalid_request", "phase2-rules-invalid");

    const invalidScope = await apiRequest(stack.app, "POST", "/policy-rules", {
      token: owner.token,
      body: {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: owner.accountId,
        effect: "allow",
      },
      correlationId: "phase2-rules-scope",
    });
    expect(invalidScope.status).toBe(422);
    expectErrorEnvelope(invalidScope.body, "validation_error", "phase2-rules-scope");

    const broaderCreated = await apiRequest(stack.app, "POST", "/policy-rules", {
      token: owner.token,
      body: { actionCategory: "messaging", scopeType: "allFriends", effect: "deny" },
      correlationId: "phase2-rules-create-all",
    });
    expect(broaderCreated.status).toBe(201);
    const broaderRule = PolicyRuleResponseSchema.parse(broaderCreated.body);
    expect(broaderRule).toMatchObject({
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      actionCategory: "messaging",
      scopeType: "allFriends",
      effect: "deny",
    });
    expect(broaderRule).not.toHaveProperty("scopeAccountId");
    expect(broaderRule).not.toHaveProperty("scopeFriendGroupId");

    const friendCreated = await apiRequest(stack.app, "POST", "/policy-rules", {
      token: owner.token,
      body: {
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: friend.accountId,
        effect: "allow",
      },
    });
    expect(friendCreated.status).toBe(201);
    const friendRule = PolicyRuleResponseSchema.parse(friendCreated.body);
    expect(friendRule).toMatchObject({
      scopeType: "friend",
      scopeAccountId: friend.accountId,
      effect: "allow",
    });

    const validation = await apiRequest(stack.app, "POST", "/policy-rules/validation", {
      token: owner.token,
      body: {
        policyRuleId: friendRule.id,
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: friend.accountId,
        effect: "approvalRequired",
      },
    });
    expect(validation.status).toBe(200);
    const validationBody = ValidatePolicyRuleResponseSchema.parse(validation.body);
    expect(validationBody.conflicts).toHaveLength(1);
    expect(validationBody.conflicts[0]).toMatchObject({
      broaderRule: { id: broaderRule.id, effect: "deny" },
      narrowerRule: { id: friendRule.id, effect: "approvalRequired" },
    });

    const invalidValidation = await apiRequest(
      stack.app,
      "POST",
      "/policy-rules/validation",
      {
        token: owner.token,
        body: {
          actionCategory: "messaging",
          scopeType: "allFriends",
          effect: "allow",
          unknown: true,
        },
      },
    );
    expect(invalidValidation.status).toBe(400);
    expectErrorEnvelope(invalidValidation.body, "invalid_request");

    const patched = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${friendRule.id}`,
      {
        token: owner.token,
        body: { effect: "approvalRequired" },
      },
    );
    expect(patched.status).toBe(200);
    expect(PolicyRuleResponseSchema.parse(patched.body)).toMatchObject({
      id: friendRule.id,
      effect: "approvalRequired",
    });

    const deleted = await apiRequest(
      stack.app,
      "DELETE",
      `/policy-rules/${friendRule.id}`,
      { token: owner.token },
    );
    expect(deleted.status).toBe(204);

    const missingRule = await apiRequest(
      stack.app,
      "PATCH",
      `/policy-rules/${friendRule.id}`,
      { token: owner.token, body: { effect: "deny" } },
    );
    expect(missingRule.status).toBe(404);
    expectErrorEnvelope(missingRule.body, "policy_rule_not_found");

    const remaining = await apiRequest(stack.app, "GET", "/policy-rules", {
      token: owner.token,
    });
    expect(remaining.status).toBe(200);
    expect(
      ListPolicyRulesResponseSchema.parse(remaining.body).items.map((item) => item.id),
    ).toEqual([broaderRule.id]);

    const design = await apiRequest(stack.app, "GET", "/response-design", {
      token: owner.token,
    });
    expect(design.status).toBe(200);
    const emptyDesign = ResponseDesignResponseSchema.parse(design.body);
    expect(emptyDesign.instructionText).toBe("");

    const savedDesign = await apiRequest(stack.app, "PUT", "/response-design", {
      token: owner.token,
      body: { instructionText: "Keep replies short and warm." },
    });
    expect(savedDesign.status).toBe(200);
    expect(ResponseDesignResponseSchema.parse(savedDesign.body)).toMatchObject({
      id: emptyDesign.id,
      instructionText: "Keep replies short and warm.",
    });

    const invalidDesign = await apiRequest(stack.app, "PUT", "/response-design", {
      token: owner.token,
      body: {},
      correlationId: "phase2-design-invalid",
    });
    expect(invalidDesign.status).toBe(422);
    expectErrorEnvelope(invalidDesign.body, "validation_error", "phase2-design-invalid");
  });

  it("C-043–C-044 confirmed memory list, create, correct, and delete with owner scope", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Memory Owner" });
    const other = await signUpOwner(stack, { email: "memory-other@example.test" });

    const empty = await apiRequest(stack.app, "GET", "/memories", {
      token: owner.token,
    });
    expect(empty.status).toBe(200);
    expect(empty.body).toEqual({ items: [] });

    const invalidQuery = await apiRequest(
      stack.app,
      "GET",
      "/memories?status=pending",
      { token: owner.token },
    );
    expect(invalidQuery.status).toBe(400);
    expectErrorEnvelope(invalidQuery.body, "invalid_request");

    const invalidCreate = await apiRequest(stack.app, "POST", "/memories", {
      token: owner.token,
      body: {
        label: "Coffee",
        detailText: "Oat milk latte",
        status: "active",
      },
      correlationId: "phase2-memory-invalid",
    });
    expect(invalidCreate.status).toBe(400);
    expectErrorEnvelope(invalidCreate.body, "invalid_request", "phase2-memory-invalid");

    const created = await apiRequest(stack.app, "POST", "/memories", {
      token: owner.token,
      body: { label: "Coffee", detailText: "Oat milk latte" },
    });
    expect(created.status).toBe(201);
    const memory = asRecord(created.body);
    expect(Object.keys(memory).sort()).toEqual([
      "accountId",
      "confirmedAt",
      "detailText",
      "id",
      "label",
      "personalAgentId",
      "status",
      "updatedAt",
    ]);
    expect(memory).toMatchObject({
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      label: "Coffee",
      detailText: "Oat milk latte",
      status: "active",
    });
    const memoryId = memory["id"] as string;

    const listed = await apiRequest(stack.app, "GET", "/memories", {
      token: owner.token,
    });
    expect(listed.status).toBe(200);
    expect((asRecord(listed.body)["items"] as Record<string, unknown>[]).map((item) => item["id"])).toEqual([
      memoryId,
    ]);
    expect(await apiRequest(stack.app, "GET", "/memories", { token: other.token })).toEqual(
      expect.objectContaining({ status: 200, body: { items: [] } }),
    );

    const corrected = await apiRequest(stack.app, "PATCH", `/memories/${memoryId}`, {
      token: owner.token,
      body: { detailText: "Almond milk latte" },
    });
    expect(corrected.status).toBe(200);
    expect(asRecord(corrected.body)).toMatchObject({
      id: memoryId,
      detailText: "Almond milk latte",
      status: "active",
    });

    const emptyCorrection = await apiRequest(stack.app, "PATCH", `/memories/${memoryId}`, {
      token: owner.token,
      body: { label: "   " },
    });
    expect(emptyCorrection.status).toBe(400);
    expectErrorEnvelope(emptyCorrection.body, "invalid_request");

    const foreignCorrection = await apiRequest(stack.app, "PATCH", `/memories/${memoryId}`, {
      token: other.token,
      body: { label: "Other" },
      correlationId: "phase2-memory-foreign",
    });
    expect(foreignCorrection.status).toBe(404);
    expectErrorEnvelope(foreignCorrection.body, "memory_not_found", "phase2-memory-foreign");

    const deleted = await apiRequest(stack.app, "DELETE", `/memories/${memoryId}`, {
      token: owner.token,
    });
    expect(deleted.status).toBe(200);
    expect(asRecord(deleted.body)).toMatchObject({
      id: memoryId,
      status: "deleted",
    });
    expect(typeof asRecord(deleted.body)["deletedAt"]).toBe("string");

    const activeAfterDelete = await apiRequest(stack.app, "GET", "/memories", {
      token: owner.token,
    });
    expect(activeAfterDelete.status).toBe(200);
    expect(activeAfterDelete.body).toEqual({ items: [] });
    const deletedList = await apiRequest(stack.app, "GET", "/memories?status=deleted", {
      token: owner.token,
    });
    expect(deletedList.status).toBe(200);
    expect(
      (asRecord(deletedList.body)["items"] as Record<string, unknown>[]).map((item) => item["id"]),
    ).toEqual([memoryId]);

    const missingDelete = await apiRequest(stack.app, "DELETE", "/memories/missing-memory", {
      token: owner.token,
    });
    expect(missingDelete.status).toBe(404);
    expectErrorEnvelope(missingDelete.body, "memory_not_found");
  });

  it("C-045–C-046 approval list, detail, decision, conflict, and error envelopes", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Approval Owner" });
    const other = await signUpOwner(stack, { email: "approval-other@example.test" });

    const empty = await apiRequest(stack.app, "GET", "/approvals", {
      token: owner.token,
    });
    expect(empty.status).toBe(200);
    expect(ApprovalListResponseSchema.parse(empty.body)).toEqual({
      items: [],
      pendingCount: 0,
    });

    for (const query of ["?status=expired", "?unexpected=1"]) {
      const invalid = await apiRequest(stack.app, "GET", `/approvals${query}`, {
        token: owner.token,
      });
      expect(invalid.status, query).toBe(400);
      expectErrorEnvelope(invalid.body, "invalid_request");
    }

    const missing = await apiRequest(stack.app, "GET", "/approvals/missing-approval", {
      token: owner.token,
      correlationId: "phase2-approval-missing",
    });
    expect(missing.status).toBe(404);
    expectErrorEnvelope(missing.body, "approval_request_not_found", "phase2-approval-missing");

    const invalidDecision = await apiRequest(
      stack.app,
      "PATCH",
      "/approvals/missing-approval",
      { token: owner.token, body: { decision: "maybe" } },
    );
    expect(invalidDecision.status).toBe(400);
    expectErrorEnvelope(invalidDecision.body, "invalid_request");

    const sessionResponse = await apiRequest(stack.app, "POST", "/owner-sessions", {
      token: owner.token,
      body: { title: "Ticket purchase" },
    });
    expect(sessionResponse.status).toBe(201);
    const ownerSessionId = asRecord(sessionResponse.body)["id"] as string;
    const input: CreateApprovalRequestInput = {
      personalAgentId: owner.personalAgentId,
      ownerSessionId,
      actionCategory: "purchases",
      actionType: "purchase",
      actionSummary: "Buy two festival tickets for 25.00 USD.",
      counterpartyLabel: "Ticket Co",
      amountMinor: 2500,
      amountCurrency: "USD",
      approvalReason: "overSpendLimit",
    };
    const created = await stack.services.approvalsService.createApprovalRequest(
      owner.accountId,
      input,
    );

    const pending = await apiRequest(stack.app, "GET", "/approvals?status=pending", {
      token: owner.token,
    });
    expect(pending.status).toBe(200);
    const pendingBody = ApprovalListResponseSchema.parse(pending.body);
    expect(pendingBody.pendingCount).toBe(1);
    expect(pendingBody.items).toHaveLength(1);
    expect(pendingBody.items[0]).toMatchObject({
      approvalRequest: { id: created.id, status: "pending" },
      requester: {
        personalAgentId: owner.personalAgentId,
        accountId: owner.accountId,
        ownerDisplayName: owner.displayName,
      },
      sourceAvailable: true,
    });

    const detail = await apiRequest(stack.app, "GET", `/approvals/${created.id}`, {
      token: owner.token,
    });
    expect(detail.status).toBe(200);
    expect(ApprovalRequestViewSchema.parse(detail.body)).toMatchObject({
      approvalRequest: {
        id: created.id,
        actionType: "purchase",
        amountMinor: 2500,
        amountCurrency: "USD",
        approvalReason: "overSpendLimit",
      },
      sourceAvailable: true,
    });

    const foreignDetail = await apiRequest(stack.app, "GET", `/approvals/${created.id}`, {
      token: other.token,
    });
    expect(foreignDetail.status).toBe(404);
    expectErrorEnvelope(foreignDetail.body, "approval_request_not_found");

    const approved = await apiRequest(stack.app, "PATCH", `/approvals/${created.id}`, {
      token: owner.token,
      body: { decision: "approve" },
    });
    expect(approved.status).toBe(200);
    const approvedBody = ApprovalDecisionResultSchema.parse(approved.body);
    expect(approvedBody.approvalRequest).toMatchObject({
      id: created.id,
      status: "approved",
    });
    expect(typeof approvedBody.approvalRequest.decidedAt).toBe("string");

    const repeated = await apiRequest(stack.app, "PATCH", `/approvals/${created.id}`, {
      token: owner.token,
      body: { decision: "deny" },
      correlationId: "phase2-approval-conflict",
    });
    expect(repeated.status).toBe(409);
    expectErrorEnvelope(repeated.body, "approval_already_decided", "phase2-approval-conflict");

    const approvedList = await apiRequest(stack.app, "GET", "/approvals?status=approved", {
      token: owner.token,
    });
    expect(approvedList.status).toBe(200);
    const approvedListBody = ApprovalListResponseSchema.parse(approvedList.body);
    expect(approvedListBody.pendingCount).toBe(0);
    expect(approvedListBody.items).toHaveLength(1);
    expect(approvedListBody.items[0]?.approvalRequest).toMatchObject({
      id: created.id,
      status: "approved",
    });
  });

  it("C-025–C-027 owner sessions, message turns through the composed orchestrator, search, proposals, and delete", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { displayName: "Session Owner" });
    const friend = await signUpOwner(stack, { email: "session-friend@example.test" });
    const other = await signUpOwner(stack, { email: "session-other@example.test" });

    const emptyList = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: owner.token,
    });
    expect(emptyList.status).toBe(200);
    expect(OwnerSessionListResponseSchema.parse(emptyList.body)).toEqual({ items: [] });

    const started = await apiRequest(stack.app, "POST", "/owner-sessions", {
      token: owner.token,
      correlationId: "phase2-session-start",
    });
    expect(started.status).toBe(201);
    const session = OwnerSessionSchema.parse(started.body);
    expect(session).toMatchObject({
      accountId: owner.accountId,
      personalAgentId: owner.personalAgentId,
      title: "",
      previewText: "",
      status: "active",
    });
    expect(session).not.toHaveProperty("deletedAt");

    const invalidMessage = await apiRequest(
      stack.app,
      "POST",
      `/owner-sessions/${session.id}/messages`,
      { token: owner.token, body: { body: "   " }, correlationId: "phase2-session-empty" },
    );
    expect(invalidMessage.status).toBe(400);
    expectErrorEnvelope(invalidMessage.body, "invalid_request", "phase2-session-empty");

    stack.modelTransport.enqueue(completion({ answer: "Here is a calm weekly plan." }));
    const turn = await apiRequest(
      stack.app,
      "POST",
      `/owner-sessions/${session.id}/messages`,
      {
        token: owner.token,
        body: { body: "Help me plan my week" },
        correlationId: "phase2-session-turn",
      },
    );
    expect(turn.status).toBe(201);
    const turnBody = SessionTurnResultSchema.parse(turn.body);
    expect(turnBody.status).toBe("completed");
    expect(turnBody.ownerMessage).toMatchObject({
      ownerSessionId: session.id,
      senderKind: "owner",
      body: "Help me plan my week",
    });
    expect(turnBody.agentMessage).toMatchObject({
      ownerSessionId: session.id,
      senderKind: "personalAgent",
      senderAccountId: owner.accountId,
      senderPersonalAgentId: owner.personalAgentId,
    });
    expect(turnBody.agentMessage?.body).toContain(
      `Acting personal agent (AI) · ${owner.personalAgentId}`,
    );
    expect(turnBody.agentMessage?.body).toContain("Here is a calm weekly plan.");

    const detail = await apiRequest(stack.app, "GET", `/owner-sessions/${session.id}`, {
      token: owner.token,
    });
    expect(detail.status).toBe(200);
    expect(OwnerSessionSchema.parse(detail.body)).toMatchObject({
      id: session.id,
      title: "Help me plan my week",
      status: "active",
    });

    const listed = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: owner.token,
    });
    expect(listed.status).toBe(200);
    expect(OwnerSessionListResponseSchema.parse(listed.body).items.map((item) => item.id)).toEqual(
      [session.id],
    );

    const renamed = await apiRequest(
      stack.app,
      "PATCH",
      `/owner-sessions/${session.id}`,
      { token: owner.token, body: { title: "Weekly plan" } },
    );
    expect(renamed.status).toBe(200);
    expect(OwnerSessionSchema.parse(renamed.body).title).toBe("Weekly plan");
    const emptyTitle = await apiRequest(
      stack.app,
      "PATCH",
      `/owner-sessions/${session.id}`,
      { token: owner.token, body: { title: "   " } },
    );
    expect(emptyTitle.status).toBe(422);
    expectErrorEnvelope(emptyTitle.body, "required_value_missing");

    const messages = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages`,
      { token: owner.token },
    );
    expect(messages.status).toBe(200);
    expect(SessionMessageListResponseSchema.parse(messages.body).items).toHaveLength(2);

    const searched = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?q=calm`,
      { token: owner.token },
    );
    expect(searched.status).toBe(200);
    const searchedBody = SessionMessageListResponseSchema.parse(searched.body);
    expect(searchedBody.items).toHaveLength(1);
    expect(searchedBody.items[0]?.senderKind).toBe("personalAgent");

    const missingSession = await apiRequest(
      stack.app,
      "GET",
      "/owner-sessions/missing-session/messages",
      { token: owner.token, correlationId: "phase2-session-missing" },
    );
    expect(missingSession.status).toBe(404);
    expectErrorEnvelope(missingSession.body, "owner_session_not_found", "phase2-session-missing");

    const foreignDetail = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}`,
      { token: other.token },
    );
    expect(foreignDetail.status).toBe(404);
    expectErrorEnvelope(foreignDetail.body, "owner_session_not_found");

    // Friend-thread proposal path persists only a private draft and emits EVT-006.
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

    stack.modelTransport.enqueue(
      completion({ participants: [friend.displayName], purpose: "Plan the weekend" }),
    );
    const proposalTurn = await apiRequest(
      stack.app,
      "POST",
      `/owner-sessions/${session.id}/messages`,
      {
        token: owner.token,
        body: { body: "Please create a friend thread for the weekend" },
      },
    );
    expect(proposalTurn.status).toBe(201);
    const proposalBody = SessionTurnResultSchema.parse(proposalTurn.body);
    expect(proposalBody.status).toBe("completed");
    expect(proposalBody.friendThreadProposal).toMatchObject({
      purpose: "Plan the weekend",
      participants: [
        {
          accountId: friend.accountId,
          personalAgentId: friend.personalAgentId,
          displayName: friend.displayName,
        },
      ],
    });
    expect(typeof proposalBody.friendThreadProposal?.proposalId).toBe("string");
    expect(await database.db.select().from(friendThreads)).toHaveLength(0);
    const drafts = await database.db.select().from(proposalDrafts);
    expect(drafts.map((draft) => draft.id)).toEqual([
      proposalBody.friendThreadProposal?.proposalId,
    ]);
    expect(
      stack.analytics.records.some(
        (record) => record.event.event_name === "friend_thread_proposed",
      ),
    ).toBe(true);

    const deleted = await apiRequest(
      stack.app,
      "DELETE",
      `/owner-sessions/${session.id}`,
      { token: owner.token },
    );
    expect(deleted.status).toBe(200);
    const deletedBody = OwnerSessionSchema.parse(deleted.body);
    expect(deletedBody.status).toBe("deleted");
    expect(typeof deletedBody.deletedAt).toBe("string");

    expect(await database.db.select().from(proposalDrafts)).toHaveLength(0);
    const listAfterDelete = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: owner.token,
    });
    expect(listAfterDelete.status).toBe(200);
    expect(OwnerSessionListResponseSchema.parse(listAfterDelete.body)).toEqual({ items: [] });
    const messagesAfterDelete = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages`,
      { token: owner.token },
    );
    expect(messagesAfterDelete.status).toBe(404);
    expectErrorEnvelope(messagesAfterDelete.body, "owner_session_not_found");
  });
});
