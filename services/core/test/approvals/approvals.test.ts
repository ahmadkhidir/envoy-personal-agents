import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { approvalRequests, friendThreads, ownerSessions } from "../../src/db/schema.js";
import type { CreateApprovalRequestInput } from "../../src/approvals/contracts.js";
import { decideApprovalRequest, getApproval, listApprovals, apiRequest, asRecord, createApprovalsTestDatabase, createApprovalsTestStack, createConnectedActionFor, createFriendThreadFor, createOwner, createOwnerSessionFor, resetApprovalsDatabase, type ApprovalsTestDatabase, type ApprovalsTestStack, type TestOwner } from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: ApprovalsTestDatabase;

beforeAll(async () => {
  testDatabase = await createApprovalsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetApprovalsDatabase(testDatabase.db);
});

function approvalInput(
  owner: TestOwner,
  overrides: Partial<CreateApprovalRequestInput> = {},
): CreateApprovalRequestInput {
  return {
    personalAgentId: owner.personalAgent.id,
    actionCategory: "purchases",
    actionType: "purchase",
    actionSummary: "Buy two festival tickets from Ticket Co for 25.00 USD.",
    counterpartyLabel: "Ticket Co",
    amountMinor: 2500,
    amountCurrency: "USD",
    approvalReason: "overSpendLimit",
    ...overrides,
  };
}

async function createApproval(
  stack: ApprovalsTestStack,
  owner: TestOwner,
  overrides: Partial<CreateApprovalRequestInput> = {},
) {
  const input = approvalInput(owner, overrides);
  return stack.approvalsService.createApprovalRequest(owner.account.id, input);
}

function itemsOf(response: { readonly body: unknown }): Record<string, unknown>[] {
  const items = asRecord(response.body)["items"];
  if (!Array.isArray(items)) {
    throw new Error("Expected an items array.");
  }
  return items.map((item) => asRecord(item));
}

describe("C-045 approval list and pending count (FEAT-007)", () => {
  it("returns an empty list with zero pending count and rejects invalid queries", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const response = await listApprovals(stack, owner);
    expect(response.status).toBe(200);
    expect(response.body).toEqual({ items: [], pendingCount: 0 });

    const invalidStatus = await listApprovals(stack, owner, "?status=expired");
    expect(invalidStatus.status).toBe(400);
    expect(asRecord(invalidStatus.body)["code"]).toBe("invalid_request");

    const unexpected = await listApprovals(stack, owner, "?accountId=other");
    expect(unexpected.status).toBe(400);

    const unauthenticated = await apiRequest(stack.app, "GET", "/approvals", {
      correlationId: "corr-approvals-no-auth",
    });
    expect(unauthenticated.status).toBe(401);
    expect(asRecord(unauthenticated.body)["code"]).toBe("unauthorized");
  });

  it("lists owner requests newest first, filters by status, and counts all pending requests", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack, { displayName: "Maya Chen" });
    const other = await createOwner(stack, { displayName: "Other Owner" });

    const first = await createApproval(stack, owner, {
      actionSummary: "First exact action",
    });
    stack.clock.advanceSeconds(10);
    const second = await createApproval(stack, owner, {
      actionSummary: "Second exact action",
    });
    stack.clock.advanceSeconds(10);
    const third = await createApproval(stack, owner, {
      actionSummary: "Third exact action",
    });
    await createApproval(stack, other, { actionSummary: "Other owner action" });

    const approved = await decideApprovalRequest(
      stack,
      owner,
      second.id,
      { decision: "approve" },
      "corr-approve-second",
    );
    expect(approved.status).toBe(200);

    const all = await listApprovals(stack, owner);
    expect(all.status).toBe(200);
    const allBody = asRecord(all.body);
    expect(allBody["pendingCount"]).toBe(2);
    expect(itemsOf(all).map((item) => asRecord(item["approvalRequest"])["id"])).toEqual([
      third.id,
      second.id,
      first.id,
    ]);
    expect(itemsOf(all)[0]?.["requester"]).toEqual({
      personalAgentId: owner.personalAgent.id,
      accountId: owner.account.id,
      ownerDisplayName: "Maya Chen",
    });

    const pending = await listApprovals(stack, owner, "?status=pending");
    expect(pending.status).toBe(200);
    expect(asRecord(pending.body)["pendingCount"]).toBe(2);
    expect(itemsOf(pending)).toHaveLength(2);

    const decided = await listApprovals(stack, owner, "?status=approved");
    expect(decided.status).toBe(200);
    expect(asRecord(decided.body)["pendingCount"]).toBe(2);
    expect(itemsOf(decided).map((item) => asRecord(item["approvalRequest"])["id"])).toEqual([
      second.id,
    ]);

    const otherList = await listApprovals(stack, other);
    expect(itemsOf(otherList)).toHaveLength(1);
    expect(asRecord(otherList.body)["pendingCount"]).toBe(1);
  });
});

describe("C-046 approval detail, source availability, and connected action (FEAT-007)", () => {
  it("returns exact request fields, requester label, and source availability", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack, { displayName: "Maya Chen" });
    const ownerSession = await createOwnerSessionFor(stack, owner);

    const created = await createApproval(stack, owner, {
      ownerSessionId: ownerSession.id,
      actionType: "contract",
      actionCategory: "dataSharing",
      actionSummary: "Sign the venue contract with Harbor Hall.",
      counterpartyLabel: "Harbor Hall",
      amountMinor: undefined,
      amountCurrency: undefined,
      approvalReason: "contract",
    });
    expect(created).toMatchObject({
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      ownerSessionId: ownerSession.id,
      actionCategory: "dataSharing",
      actionType: "contract",
      actionSummary: "Sign the venue contract with Harbor Hall.",
      counterpartyLabel: "Harbor Hall",
      approvalReason: "contract",
      status: "pending",
    });
    expect(created).not.toHaveProperty("amountMinor");
    expect(created).not.toHaveProperty("amountCurrency");
    expect(created).not.toHaveProperty("decidedAt");

    const response = await getApproval(stack, owner, created.id);
    expect(response.status).toBe(200);
    const view = asRecord(response.body);
    expect(Object.keys(view).sort()).toEqual([
      "approvalRequest",
      "requester",
      "sourceAvailable",
    ]);
    expect(view["approvalRequest"]).toEqual(created);
    expect(view["requester"]).toEqual({
      personalAgentId: owner.personalAgent.id,
      accountId: owner.account.id,
      ownerDisplayName: "Maya Chen",
    });
    expect(view["sourceAvailable"]).toBe(true);
    expect(view).not.toHaveProperty("connectedAction");
  });

  it("marks the source unavailable when the owner session is deleted and keeps the request decidable", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const ownerSession = await createOwnerSessionFor(stack, owner);
    const created = await createApproval(stack, owner, {
      ownerSessionId: ownerSession.id,
    });

    const deletedAt = stack.clock.now();
    await stack.db
      .update(ownerSessions)
      .set({ status: "deleted", deletedAt })
      .where(eq(ownerSessions.id, ownerSession.id));

    const response = await getApproval(stack, owner, created.id);
    expect(response.status).toBe(200);
    expect(asRecord(response.body)["sourceAvailable"]).toBe(false);

    const decided = await decideApprovalRequest(stack, owner, created.id, {
      decision: "deny",
    });
    expect(decided.status).toBe(200);
    expect(asRecord(asRecord(decided.body)["approvalRequest"])["status"]).toBe("denied");
  });

  it("marks a deleted friend thread source unavailable without dropping the request", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const thread = await createFriendThreadFor(stack, owner);
    const created = await createApproval(stack, owner, {
      friendThreadId: thread.id,
      actionType: "other",
      actionCategory: "messaging",
      amountMinor: undefined,
      amountCurrency: undefined,
      approvalReason: "highRisk",
    });

    const beforeDelete = await getApproval(stack, owner, created.id);
    expect(asRecord(beforeDelete.body)["sourceAvailable"]).toBe(true);

    await stack.db.delete(friendThreads).where(eq(friendThreads.id, thread.id));

    const afterDelete = await getApproval(stack, owner, created.id);
    expect(afterDelete.status).toBe(200);
    const view = asRecord(afterDelete.body);
    expect(view["sourceAvailable"]).toBe(false);
    expect(asRecord(view["approvalRequest"])).not.toHaveProperty("friendThreadId");
  });

  it("returns the latest owner-scoped connected action and never leaks another owner's records", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const other = await createOwner(stack);
    const created = await createApproval(stack, owner);

    const earlier = await createConnectedActionFor(stack, owner, created.id, {
      actionType: "other",
      status: "proposed",
      createdAt: new Date("2026-12-29T12:00:00.000Z"),
    });
    stack.clock.advanceSeconds(30);
    const latest = await createConnectedActionFor(stack, owner, created.id, {
      actionType: "purchase",
      status: "executed",
      resultSummary: "Charge accepted by provider",
    });
    // A connected action belonging to another owner must never appear in the view.
    await createConnectedActionFor(stack, other, created.id, {
      actionType: "other",
      status: "failed",
      createdAt: new Date("2026-12-29T12:05:00.000Z"),
    });

    const response = await getApproval(stack, owner, created.id);
    expect(response.status).toBe(200);
    const view = asRecord(response.body);
    const action = asRecord(view["connectedAction"]);
    expect(action["id"]).toBe(latest.id);
    expect(action).toMatchObject({
      approvalRequestId: created.id,
      connectedAccountId: latest.connectedAccountId,
      personalAgentId: owner.personalAgent.id,
      actionType: "purchase",
      amountMinor: 2500,
      amountCurrency: "USD",
      status: "executed",
      resultSummary: "Charge accepted by provider",
    });
    expect(action["id"]).not.toBe(earlier.id);
    expect(action).toHaveProperty("completedAt");

    const otherGet = await getApproval(stack, other, created.id);
    expect(otherGet.status).toBe(404);
    expect(asRecord(otherGet.body)["code"]).toBe("approval_request_not_found");
  });
});

describe("C-046 approval decision (FEAT-007)", () => {
  it("approves only the exact request, records decidedAt, audit, and EVT-012", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack, {
      displayName: "Maya Chen",
      email: "maya@example.test",
    });
    const created = await createApproval(stack, owner, {
      actionSummary: "Send the signed contract to Harbor Hall.",
      counterpartyLabel: "Harbor Hall",
    });
    const duplicate = await createApproval(stack, owner, {
      actionSummary: "Send the signed contract to Harbor Hall.",
      counterpartyLabel: "Harbor Hall",
    });
    expect(duplicate.id).not.toBe(created.id);

    const decidedAt = stack.clock.now();
    const response = await decideApprovalRequest(
      stack,
      owner,
      created.id,
      { decision: "approve" },
      "corr-approve-exact",
    );
    expect(response.status).toBe(200);
    const body = asRecord(response.body);
    expect(Object.keys(body).sort()).toEqual(["approvalRequest"]);
    const decided = asRecord(body["approvalRequest"]);
    expect(decided).toMatchObject({
      id: created.id,
      status: "approved",
      decidedAt: decidedAt.toISOString(),
    });
    expect(decided["actionSummary"]).toBe("Send the signed contract to Harbor Hall.");

    const [duplicateRow] = await stack.db
      .select()
      .from(approvalRequests)
      .where(eq(approvalRequests.id, duplicate.id));
    expect(duplicateRow?.status).toBe("pending");
    expect(duplicateRow?.decidedAt).toBeNull();

    const auditRecords = await stack.approvalsService.auditStore.list({
      accountId: owner.account.id,
    });
    expect(auditRecords).toHaveLength(1);
    expect(auditRecords[0]).toMatchObject({
      eventType: "approval_decision",
      actor: owner.account.id,
      actorKind: "owner",
      accountId: owner.account.id,
      correlationId: "corr-approve-exact",
    });
    expect(await stack.approvalsService.auditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: 1,
    });

    expect(stack.analytics.records).toHaveLength(1);
    const record = stack.analytics.records[0];
    expect(record?.correlationId).toBe("corr-approve-exact");
    expect(record?.event.event_name).toBe("approval_decided");
    expect(record?.event.user_id).toBe(owner.account.id);
    expect(record?.event.properties).toEqual({
      approvalRequestId: created.id,
      decision: "approved",
    });
    const serializedEvent = JSON.stringify(record?.event);
    expect(serializedEvent).not.toContain("Send the signed contract");
    expect(serializedEvent).not.toContain("Harbor Hall");
    expect(serializedEvent).not.toContain("Maya Chen");
    expect(serializedEvent).not.toContain("maya@example.test");
  });

  it("denies the action, records decidedAt, and leaves connected action execution untouched", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const created = await createApproval(stack, owner);
    const proposed = await createConnectedActionFor(stack, owner, created.id, {
      actionType: "purchase",
      status: "proposed",
    });

    const decidedAt = stack.clock.now();
    const response = await decideApprovalRequest(
      stack,
      owner,
      created.id,
      { decision: "deny" },
      "corr-deny",
    );
    expect(response.status).toBe(200);
    const body = asRecord(response.body);
    const decided = asRecord(body["approvalRequest"]);
    expect(decided).toMatchObject({
      id: created.id,
      status: "denied",
      decidedAt: decidedAt.toISOString(),
    });
    const connectedAction = asRecord(body["connectedAction"]);
    expect(connectedAction["id"]).toBe(proposed.id);
    expect(connectedAction["status"]).toBe("proposed");
    expect(connectedAction).not.toHaveProperty("completedAt");

    expect(stack.analytics.records).toHaveLength(1);
    expect(stack.analytics.records[0]?.event.properties).toEqual({
      approvalRequestId: created.id,
      decision: "denied",
    });
    const auditRecords = await stack.approvalsService.auditStore.list({
      accountId: owner.account.id,
    });
    expect(auditRecords).toHaveLength(1);
    expect(auditRecords[0]?.eventType).toBe("approval_decision");
  });

  it("returns 409 on an already decided request without double-apply or duplicate telemetry", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const created = await createApproval(stack, owner);

    const first = await decideApprovalRequest(
      stack,
      owner,
      created.id,
      { decision: "approve" },
      "corr-first-decision",
    );
    expect(first.status).toBe(200);
    const decidedAt = asRecord(asRecord(first.body)["approvalRequest"])["decidedAt"];

    stack.clock.advanceSeconds(60);
    const second = await decideApprovalRequest(
      stack,
      owner,
      created.id,
      { decision: "deny" },
      "corr-second-decision",
    );
    expect(second.status).toBe(409);
    expect(asRecord(second.body)["code"]).toBe("approval_already_decided");

    const [row] = await stack.db
      .select()
      .from(approvalRequests)
      .where(eq(approvalRequests.id, created.id));
    expect(row?.status).toBe("approved");
    expect(row?.decidedAt?.toISOString()).toBe(decidedAt);
    expect(stack.analytics.records).toHaveLength(1);
    expect(
      await stack.approvalsService.auditStore.list({ accountId: owner.account.id }),
    ).toHaveLength(1);
  });

  it("serializes concurrent decisions so exactly one wins", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const created = await createApproval(stack, owner);

    const [approve, deny] = await Promise.all([
      decideApprovalRequest(stack, owner, created.id, { decision: "approve" }, "corr-race-approve"),
      decideApprovalRequest(stack, owner, created.id, { decision: "deny" }, "corr-race-deny"),
    ]);
    const statuses = [approve.status, deny.status].sort((a, b) => a - b);
    expect(statuses).toEqual([200, 409]);
    expect(stack.analytics.records).toHaveLength(1);
    expect(
      await stack.approvalsService.auditStore.list({ accountId: owner.account.id }),
    ).toHaveLength(1);
  });

  it("keeps pending requests pending across time and never auto-resolves them", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const created = await createApproval(stack, owner);

    stack.clock.advanceSeconds(30 * 24 * 60 * 60);

    const view = await getApproval(stack, owner, created.id);
    expect(view.status).toBe(200);
    expect(asRecord(asRecord(view.body)["approvalRequest"])["status"]).toBe("pending");
    const list = await listApprovals(stack, owner);
    expect(asRecord(list.body)["pendingCount"]).toBe(1);
    expect(stack.analytics.records).toHaveLength(0);
    expect(
      await stack.approvalsService.auditStore.list({ accountId: owner.account.id }),
    ).toHaveLength(0);
  });

  it("chains multiple audit records in tamper-evident order and rejects other-owner decisions with 404", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const other = await createOwner(stack);
    const first = await createApproval(stack, owner);
    const second = await createApproval(stack, owner);
    const foreign = await createApproval(stack, owner);

    expect(
      (await decideApprovalRequest(stack, owner, first.id, { decision: "approve" })).status,
    ).toBe(200);
    expect(
      (await decideApprovalRequest(stack, owner, second.id, { decision: "deny" })).status,
    ).toBe(200);

    const records = await stack.approvalsService.auditStore.list({
      accountId: owner.account.id,
    });
    expect(records.map((record) => record.sequence)).toEqual([1, 2]);
    expect(records[1]?.previousHash).toBe(records[0]?.hash);
    expect(await stack.approvalsService.auditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: 2,
    });

    const foreignDecision = await decideApprovalRequest(
      stack,
      other,
      foreign.id,
      { decision: "deny" },
      "corr-foreign",
    );
    expect(foreignDecision.status).toBe(404);
    expect(asRecord(foreignDecision.body)["code"]).toBe("approval_request_not_found");
    const [foreignRow] = await stack.db
      .select()
      .from(approvalRequests)
      .where(eq(approvalRequests.id, foreign.id));
    expect(foreignRow?.status).toBe("pending");
  });

  it("validates decision bodies, query strings, unknown ids, and auth", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const created = await createApproval(stack, owner);

    const cases: Array<{ body?: unknown; rawBody?: string; expected: number }> = [
      { body: { decision: "approve", extra: true }, expected: 400 },
      { body: { decision: "maybe" }, expected: 400 },
      { body: {}, expected: 400 },
      { rawBody: "{not-json", expected: 400 },
      { rawBody: "", expected: 400 },
    ];
    for (const testCase of cases) {
      const response = await apiRequest(
        stack.app,
        "PATCH",
        `/approvals/${created.id}`,
        {
          token: owner.accessToken,
          correlationId: "corr-invalid-body",
          ...(testCase.body === undefined ? {} : { body: testCase.body }),
          ...(testCase.rawBody === undefined ? {} : { rawBody: testCase.rawBody }),
        },
      );
      expect(response.status).toBe(testCase.expected);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }

    const unexpectedQuery = await apiRequest(
      stack.app,
      "PATCH",
      `/approvals/${created.id}?force=true`,
      {
        token: owner.accessToken,
        body: { decision: "approve" },
        correlationId: "corr-unexpected-query",
      },
    );
    expect(unexpectedQuery.status).toBe(400);

    const getQuery = await apiRequest(
      stack.app,
      "GET",
      `/approvals/${created.id}?extra=1`,
      { token: owner.accessToken, correlationId: "corr-get-query" },
    );
    expect(getQuery.status).toBe(400);

    const unknown = await getApproval(stack, owner, "missing-approval");
    expect(unknown.status).toBe(404);

    const missingAuth = await apiRequest(
      stack.app,
      "PATCH",
      `/approvals/${created.id}`,
      { body: { decision: "approve" }, correlationId: "corr-no-auth" },
    );
    expect(missingAuth.status).toBe(401);

    expect(stack.analytics.records).toHaveLength(0);
    expect(
      await stack.approvalsService.auditStore.list({ accountId: owner.account.id }),
    ).toHaveLength(0);
  });
});

describe("internal createApprovalRequest (FEAT-007)", () => {
  it("persists a pending ApprovalRequest transactionally with source context", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const ownerSession = await createOwnerSessionFor(stack, owner);
    const createdAt = stack.clock.now();

    const created = await createApproval(stack, owner, {
      ownerSessionId: ownerSession.id,
    });

    expect(created).toMatchObject({
      accountId: owner.account.id,
      personalAgentId: owner.personalAgent.id,
      ownerSessionId: ownerSession.id,
      actionCategory: "purchases",
      actionType: "purchase",
      actionSummary: "Buy two festival tickets from Ticket Co for 25.00 USD.",
      counterpartyLabel: "Ticket Co",
      amountMinor: 2500,
      amountCurrency: "USD",
      approvalReason: "overSpendLimit",
      status: "pending",
      createdAt: createdAt.toISOString(),
    });
    const [row] = await stack.db
      .select()
      .from(approvalRequests)
      .where(eq(approvalRequests.id, created.id));
    expect(row?.decidedAt).toBeNull();
    expect(row?.status).toBe("pending");
    expect(stack.analytics.records).toHaveLength(0);
  });

  it("validates input shape, amount currency pairing, and source ownership without partial writes", async () => {
    const stack = createApprovalsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const other = await createOwner(stack);
    const otherSession = await createOwnerSessionFor(stack, other);
    const otherThread = await createFriendThreadFor(stack, other);

    const invalidInputs: unknown[] = [
      { ...approvalInput(owner), extra: "field" },
      { ...approvalInput(owner), actionCategory: "unknown" },
      { ...approvalInput(owner), amountCurrency: "usd" },
      { ...approvalInput(owner), amountCurrency: undefined },
      { ...approvalInput(owner), amountMinor: undefined },
      { ...approvalInput(owner), amountMinor: -1 },
      { ...approvalInput(owner), actionSummary: "   " },
    ];
    for (const input of invalidInputs) {
      await expect(
        stack.approvalsService.createApprovalRequest(
          owner.account.id,
          input as CreateApprovalRequestInput,
        ),
      ).rejects.toMatchObject({ status: 400, code: "invalid_request" });
    }

    await expect(
      stack.approvalsService.createApprovalRequest(owner.account.id, {
        ...approvalInput(owner),
        personalAgentId: other.personalAgent.id,
      }),
    ).rejects.toMatchObject({ status: 404, code: "approval_requester_not_found" });

    await expect(
      stack.approvalsService.createApprovalRequest(owner.account.id, {
        ...approvalInput(owner),
        ownerSessionId: otherSession.id,
      }),
    ).rejects.toMatchObject({ status: 404, code: "approval_source_not_found" });

    await expect(
      stack.approvalsService.createApprovalRequest(owner.account.id, {
        ...approvalInput(owner),
        friendThreadId: otherThread.id,
      }),
    ).rejects.toMatchObject({ status: 404, code: "approval_source_not_found" });

    const unconfirmedOwner = await createOwner(stack);
    const unconfirmedThread = await createFriendThreadFor(stack, unconfirmedOwner, {
      joiningStatus: "invited",
    });
    await expect(
      stack.approvalsService.createApprovalRequest(unconfirmedOwner.account.id, {
        ...approvalInput(unconfirmedOwner),
        friendThreadId: unconfirmedThread.id,
      }),
    ).rejects.toMatchObject({ status: 404, code: "approval_source_not_found" });

    expect(await stack.db.select().from(approvalRequests)).toHaveLength(0);
  });
});
