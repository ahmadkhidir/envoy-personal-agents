import { and, eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { notifications, safetyReports } from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createActionLogEntry,
  createFriendshipBetween,
  createOwner,
  createOwnerSessionWithMessage,
  createSafetyTestDatabase,
  createSafetyTestStack,
  createThreadForOwners,
  createThreadMessage,
  listSafetyReports,
  postSafetyReport,
  resetSafetyDatabase,
  type SafetyTestDatabase,
  type SafetyTestStack,
  type TestOwner,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: SafetyTestDatabase;

beforeAll(async () => {
  testDatabase = await createSafetyTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetSafetyDatabase(testDatabase.db);
});

function reportItems(response: {
  readonly body: unknown;
}): Record<string, unknown>[] {
  const items = asRecord(response.body)["items"];
  if (!Array.isArray(items)) {
    throw new Error("Expected an items array.");
  }
  return items.map((item) => asRecord(item));
}

async function ownerSessionFixture(stack: SafetyTestStack): Promise<{
  readonly a: TestOwner;
  readonly b: TestOwner;
}> {
  const a = await createOwner(stack, {
    email: "alex@example.test",
    displayName: "Alex Rivera",
  });
  const b = await createOwner(stack, {
    email: "blair@example.test",
    displayName: "Blair Chen",
  });
  return { a, b };
}

describe("C-054 owner report history and authorization (FEAT-011)", () => {
  it("returns an empty history for an owner with no reports", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const response = await listSafetyReports(stack, owner);

    expect(response.status).toBe(200);
    expect(response.body).toEqual({ items: [] });
    expect(await stack.db.select().from(safetyReports)).toHaveLength(0);
  });

  it("rejects missing or unknown bearer credentials and unexpected query fields", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const missing = await apiRequest(stack.app, "GET", "/safety-reports", {
      correlationId: "corr-no-auth",
    });
    expect(missing.status).toBe(401);
    expect(asRecord(missing.body)["code"]).toBe("unauthorized");

    const unknown = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: "envoy_at_unknown",
      body: {},
      correlationId: "corr-bad-auth",
    });
    expect(unknown.status).toBe(401);

    const unexpectedQuery = await apiRequest(
      stack.app,
      "GET",
      "/safety-reports?reporter=someone-else",
      {
        token: owner.accessToken,
        correlationId: "corr-query",
      },
    );
    expect(unexpectedQuery.status).toBe(400);
    expect(asRecord(unexpectedQuery.body)["code"]).toBe("invalid_request");
  });
});

describe("C-054 safety report filing (FEAT-011)", () => {
  it("files a friend-connection report with an absent reason defaulting to other", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const friendship = await createFriendshipBetween(stack, a, b);
    const createdAt = stack.clock.now();

    const response = await postSafetyReport(stack, a, {
      reportedAccountId: b.account.id,
      reportedFriendshipId: friendship.id,
    });

    expect(response.status).toBe(201);
    const report = asRecord(response.body);
    expect(Object.keys(report).sort()).toEqual([
      "createdAt",
      "id",
      "reasonCode",
      "reportedAccountId",
      "reportedFriendshipId",
      "reporterAccountId",
      "status",
    ]);
    expect(report).toMatchObject({
      reporterAccountId: a.account.id,
      reportedAccountId: b.account.id,
      reportedFriendshipId: friendship.id,
      reasonCode: "other",
      status: "open",
      createdAt: createdAt.toISOString(),
    });
    expect(report).not.toHaveProperty("closedAt");
    expect(typeof report["id"]).toBe("string");

    const history = await listSafetyReports(stack, a);
    expect(history.status).toBe(200);
    expect(reportItems(history)).toEqual([report]);
  });

  it("files message, thread, account, personal agent, and action-log targets", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    await createFriendshipBetween(stack, a, b);
    const { thread } = await createThreadForOwners(stack, [a, b]);
    const message = await createThreadMessage(stack, thread.id, b);
    const actionEntry = await createActionLogEntry(stack, a);

    const threadMessageResponse = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
      reasonCode: "harmfulContent",
      descriptionText: "The agent sent a threatening message.",
    });
    expect(threadMessageResponse.status).toBe(201);
    expect(asRecord(threadMessageResponse.body)).toMatchObject({
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
      reasonCode: "harmfulContent",
      descriptionText: "The agent sent a threatening message.",
      status: "open",
    });

    stack.clock.advanceSeconds(1);
    const threadResponse = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reasonCode: "spam",
    });
    expect(threadResponse.status).toBe(201);
    expect(asRecord(threadResponse.body)).toMatchObject({
      reportedFriendThreadId: thread.id,
      reasonCode: "spam",
    });

    stack.clock.advanceSeconds(1);
    const accountResponse = await postSafetyReport(stack, a, {
      reportedAccountId: b.account.id,
    });
    expect(accountResponse.status).toBe(201);
    expect(asRecord(accountResponse.body)).toMatchObject({
      reportedAccountId: b.account.id,
    });

    stack.clock.advanceSeconds(1);
    const agentResponse = await postSafetyReport(stack, a, {
      reportedPersonalAgentId: b.personalAgent.id,
      reasonCode: "impersonation",
    });
    expect(agentResponse.status).toBe(201);
    expect(asRecord(agentResponse.body)).toMatchObject({
      reportedPersonalAgentId: b.personalAgent.id,
      reasonCode: "impersonation",
    });

    stack.clock.advanceSeconds(1);
    const actionResponse = await postSafetyReport(stack, a, {
      reportedActionLogEntryId: actionEntry.id,
      reasonCode: "unwantedContact",
    });
    expect(actionResponse.status).toBe(201);
    expect(asRecord(actionResponse.body)).toMatchObject({
      reportedActionLogEntryId: actionEntry.id,
      reasonCode: "unwantedContact",
    });

    const history = await listSafetyReports(stack, a);
    expect(history.status).toBe(200);
    expect(reportItems(history).map((item) => item["id"])).toEqual([
      asRecord(actionResponse.body)["id"],
      asRecord(agentResponse.body)["id"],
      asRecord(accountResponse.body)["id"],
      asRecord(threadResponse.body)["id"],
      asRecord(threadMessageResponse.body)["id"],
    ]);
  });

  it("does not expose unrelated owner session data in the response, history, or logs", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const outsider = await createOwner(stack, {
      email: "casey@example.test",
      displayName: "Casey Morgan",
    });
    await createFriendshipBetween(stack, a, b);
    const ownSession = await createOwnerSessionWithMessage(
      stack,
      a,
      "SECRET_OWN_SESSION_BODY",
    );
    const outsiderSession = await createOwnerSessionWithMessage(
      stack,
      outsider,
      "SECRET_OUTSIDER_SESSION_BODY",
    );

    const response = await postSafetyReport(stack, a, {
      reportedAccountId: b.account.id,
      reasonCode: "unwantedContact",
      descriptionText: "Please stop messaging me.",
    });
    expect(response.status).toBe(201);
    expect(response.text).not.toContain(ownSession.session.id);
    expect(response.text).not.toContain(ownSession.message.id);
    expect(response.text).not.toContain("SECRET_OWN_SESSION_BODY");
    expect(response.text).not.toContain(outsiderSession.session.id);
    expect(response.text).not.toContain("SECRET_OUTSIDER_SESSION_BODY");
    expect(response.text).not.toContain("alex@example.test");
    expect(response.text).not.toContain("blair@example.test");
    expect(response.text).not.toContain("Alex Rivera");
    expect(response.text).not.toContain("Blair Chen");

    const history = await listSafetyReports(stack, a);
    expect(history.status).toBe(200);
    expect(history.text).not.toContain(ownSession.session.id);
    expect(history.text).not.toContain("SECRET_OWN_SESSION_BODY");
    expect(history.text).not.toContain(outsiderSession.session.id);
    expect(history.text).not.toContain("SECRET_OUTSIDER_SESSION_BODY");

    const allLogs = stack.logs.raw.join("\n");
    expect(allLogs).not.toContain("SECRET_OWN_SESSION_BODY");
    expect(allLogs).not.toContain("SECRET_OUTSIDER_SESSION_BODY");
    expect(allLogs).not.toContain("Please stop messaging me.");
  });
});

describe("C-054 safety report validation and visibility boundaries (FEAT-011)", () => {
  it("refuses missing targets with 422 and invalid request shapes with 400", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const friendship = await createFriendshipBetween(stack, a, b);

    const noTarget = await postSafetyReport(stack, a, {});
    expect(noTarget.status).toBe(422);
    expect(asRecord(noTarget.body)["code"]).toBe("report_target_required");

    const reasonOnly = await postSafetyReport(stack, a, { reasonCode: "spam" });
    expect(reasonOnly.status).toBe(422);

    const badReason = await postSafetyReport(stack, a, {
      reportedFriendshipId: friendship.id,
      reasonCode: "not-a-reason",
    });
    expect(badReason.status).toBe(400);
    expect(asRecord(badReason.body)["code"]).toBe("invalid_request");

    const unknownField = await postSafetyReport(stack, a, {
      reportedFriendshipId: friendship.id,
      reporterAccountId: b.account.id,
    });
    expect(unknownField.status).toBe(400);

    const tooLongDescription = await postSafetyReport(stack, a, {
      reportedFriendshipId: friendship.id,
      descriptionText: "x".repeat(2001),
    });
    expect(tooLongDescription.status).toBe(400);

    const blankTarget = await postSafetyReport(stack, a, {
      reportedFriendshipId: "   ",
    });
    expect(blankTarget.status).toBe(400);

    const malformedJson = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: a.accessToken,
      rawBody: "{",
      correlationId: "corr-malformed-json",
    });
    expect(malformedJson.status).toBe(400);
  });

  it("refuses unknown, foreign, and pre-confirmation targets with 404", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const outsider = await createOwner(stack, { displayName: "Outsider Owner" });
    const outsiderPeer = await createOwner(stack, { displayName: "Outsider Peer" });
    const outsiderFriendship = await createFriendshipBetween(
      stack,
      outsider,
      outsiderPeer,
    );
    const outsiderThread = await createThreadForOwners(stack, [
      outsider,
      outsiderPeer,
    ]);
    const outsiderMessage = await createThreadMessage(
      stack,
      outsiderThread.thread.id,
      outsiderPeer,
    );
    const outsiderAction = await createActionLogEntry(stack, outsider);

    const bFriendship = await createFriendshipBetween(stack, a, b);
    const visibleThread = await createThreadForOwners(stack, [a, b]);
    const beforeConfirmation = await createThreadMessage(
      stack,
      visibleThread.thread.id,
      b,
      {
        createdAt: new Date(visibleThread.confirmedAt.getTime() - 1_000),
      },
    );

    const cases: readonly unknown[] = [
      { reportedFriendshipId: outsiderFriendship.id },
      { reportedFriendThreadId: outsiderThread.thread.id },
      { reportedThreadMessageId: outsiderMessage.id },
      { reportedActionLogEntryId: outsiderAction.id },
      { reportedPersonalAgentId: outsider.personalAgent.id },
      { reportedAccountId: outsider.account.id },
      { reportedThreadMessageId: beforeConfirmation.id },
      { reportedFriendshipId: "friendship-does-not-exist" },
      { reportedThreadMessageId: "message-does-not-exist" },
      { reportedActionLogEntryId: "action-does-not-exist" },
    ];

    for (const body of cases) {
      const response = await postSafetyReport(stack, a, body);
      expect(response.status, JSON.stringify(body)).toBe(404);
      expect(asRecord(response.body)["code"]).toBe("report_target_not_found");
      expect(response.text).not.toContain(outsider.account.email);
      expect(response.text).not.toContain("Outsider Owner");
    }

    const visible = await postSafetyReport(stack, a, {
      reportedFriendshipId: bFriendship.id,
    });
    expect(visible.status).toBe(201);
    expect(await stack.db.select().from(safetyReports)).toHaveLength(1);
  });

  it("refuses mutually inconsistent visible references with 422", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const c = await createOwner(stack, { displayName: "Cameron Diaz" });
    const friendshipAB = await createFriendshipBetween(stack, a, b);
    await createFriendshipBetween(stack, a, c);
    const threadAB = await createThreadForOwners(stack, [a, b]);
    const threadAC = await createThreadForOwners(stack, [a, c]);
    const messageAB = await createThreadMessage(stack, threadAB.thread.id, b);

    const mismatchedMessageThread = await postSafetyReport(stack, a, {
      reportedFriendThreadId: threadAC.thread.id,
      reportedThreadMessageId: messageAB.id,
    });
    expect(mismatchedMessageThread.status).toBe(422);
    expect(asRecord(mismatchedMessageThread.body)["code"]).toBe(
      "invalid_report_target",
    );

    const mismatchedAgentAccount = await postSafetyReport(stack, a, {
      reportedPersonalAgentId: b.personalAgent.id,
      reportedAccountId: c.account.id,
    });
    expect(mismatchedAgentAccount.status).toBe(422);

    const mismatchedFriendshipAccount = await postSafetyReport(stack, a, {
      reportedFriendshipId: friendshipAB.id,
      reportedAccountId: c.account.id,
    });
    expect(mismatchedFriendshipAccount.status).toBe(422);

    const mismatchedThreadAgent = await postSafetyReport(stack, a, {
      reportedFriendThreadId: threadAC.thread.id,
      reportedPersonalAgentId: b.personalAgent.id,
    });
    expect(mismatchedThreadAgent.status).toBe(422);

    expect(await stack.db.select().from(safetyReports)).toHaveLength(0);
  });
});

describe("C-054 report visibility and duplicate handling cases (FEAT-011)", () => {
  it("keeps report history restricted to the reporter and isolates descriptions", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const observer = await createOwner(stack, { displayName: "Observer Owner" });
    await createFriendshipBetween(stack, a, b);
    const { thread } = await createThreadForOwners(stack, [a, b]);
    const message = await createThreadMessage(stack, thread.id, b);

    const reportA = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
      descriptionText: "Alex's private report text.",
    });
    expect(reportA.status).toBe(201);

    stack.clock.advanceSeconds(1);
    const reportB = await postSafetyReport(stack, b, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
      descriptionText: "Blair's private report text.",
    });
    expect(reportB.status).toBe(201);

    const historyA = await listSafetyReports(stack, a);
    expect(historyA.status).toBe(200);
    expect(reportItems(historyA)).toHaveLength(1);
    expect(reportItems(historyA)[0]).toEqual(asRecord(reportA.body));
    expect(historyA.text).not.toContain("Blair's private report text.");
    expect(historyA.text).not.toContain(b.account.id);

    const historyB = await listSafetyReports(stack, b);
    expect(historyB.status).toBe(200);
    expect(reportItems(historyB)).toHaveLength(1);
    expect(reportItems(historyB)[0]).toEqual(asRecord(reportB.body));
    expect(historyB.text).not.toContain("Alex's private report text.");

    const historyObserver = await listSafetyReports(stack, observer);
    expect(historyObserver.status).toBe(200);
    expect(reportItems(historyObserver)).toHaveLength(0);

    const rows = await stack.db.select().from(safetyReports);
    expect(rows).toHaveLength(2);
    expect(rows[0]?.reportedThreadMessageId).toBe(message.id);
    expect(rows[1]?.reportedThreadMessageId).toBe(message.id);
  });

  it("attaches duplicate reports on the same source to one handling case and updates them together", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    await createFriendshipBetween(stack, a, b);
    const { thread } = await createThreadForOwners(stack, [a, b]);
    const message = await createThreadMessage(stack, thread.id, b);
    const otherMessage = await createThreadMessage(stack, thread.id, b, {
      body: "A different message on another source.",
    });

    const first = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
      descriptionText: "First report on this message.",
    });
    expect(first.status).toBe(201);

    stack.clock.advanceSeconds(5);
    const second = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: message.id,
    });
    expect(second.status).toBe(201);

    stack.clock.advanceSeconds(5);
    const unrelated = await postSafetyReport(stack, a, {
      reportedFriendThreadId: thread.id,
      reportedThreadMessageId: otherMessage.id,
    });
    expect(unrelated.status).toBe(201);

    const firstId = asRecord(first.body)["id"] as string;
    const secondId = asRecord(second.body)["id"] as string;
    const unrelatedId = asRecord(unrelated.body)["id"] as string;
    expect(firstId).not.toBe(secondId);

    const history = await listSafetyReports(stack, a);
    expect(reportItems(history).map((item) => item["id"])).toEqual([
      unrelatedId,
      secondId,
      firstId,
    ]);
    expect(await stack.db.select().from(safetyReports)).toHaveLength(3);

    stack.clock.advanceSeconds(30);
    const closedAt = stack.clock.now();
    const updated = await stack.safetyService.updateHandlingCaseStatus(
      firstId,
      "actioned",
      { correlationId: "corr-safety-case" },
    );
    expect(updated).toMatchObject({
      id: firstId,
      status: "actioned",
      closedAt: closedAt.toISOString(),
    });

    const rows = await stack.db.select().from(safetyReports);
    const byId = new Map(rows.map((row) => [row.id, row]));
    expect(byId.get(firstId)).toMatchObject({
      status: "actioned",
      closedAt,
    });
    expect(byId.get(secondId)).toMatchObject({
      status: "actioned",
      closedAt,
    });
    expect(byId.get(unrelatedId)).toMatchObject({
      status: "open",
      closedAt: null,
    });

    const caseNotifications = await stack.db
      .select()
      .from(notifications)
      .where(
        and(
          eq(notifications.accountId, a.account.id),
          eq(notifications.kind, "safety"),
        ),
      );
    expect(caseNotifications).toHaveLength(2);
    expect(caseNotifications.map((row) => row.safetyReportId).sort()).toEqual(
      [firstId, secondId].sort(),
    );
    for (const notification of caseNotifications) {
      expect(notification.readAt).toBeNull();
      expect(notification.summary).toBe(
        "Your safety report was reviewed and actioned.",
      );
      expect(notification.summary).not.toContain("First report on this message.");
    }

    stack.clock.advanceSeconds(30);
    const idempotent = await stack.safetyService.updateHandlingCaseStatus(
      secondId,
      "actioned",
    );
    expect(idempotent.closedAt).toBe(closedAt.toISOString());
    const afterIdempotent = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.kind, "safety"));
    expect(afterIdempotent).toHaveLength(2);
  });
});

describe("C-054 safety report status and closedAt transitions (FEAT-011)", () => {
  it("sets closedAt on closure, preserves it on idempotent updates, and clears it on reopen", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    await createFriendshipBetween(stack, a, b);
    const actionEntry = await createActionLogEntry(stack, a);

    const created = await postSafetyReport(stack, a, {
      reportedActionLogEntryId: actionEntry.id,
      reasonCode: "spam",
      descriptionText: "Private explanation that never enters a notification.",
    });
    expect(created.status).toBe(201);
    const reportId = asRecord(created.body)["id"] as string;
    expect(asRecord(created.body)).not.toHaveProperty("closedAt");

    stack.clock.advanceSeconds(10);
    const actionedAt = stack.clock.now();
    const actioned = await stack.safetyService.updateSafetyReportStatus(
      reportId,
      "actioned",
      { correlationId: "corr-actioned" },
    );
    expect(actioned).toMatchObject({
      id: reportId,
      reporterAccountId: a.account.id,
      reportedActionLogEntryId: actionEntry.id,
      status: "actioned",
      closedAt: actionedAt.toISOString(),
    });

    const notificationsAfterAction = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, a.account.id));
    expect(notificationsAfterAction).toHaveLength(1);
    expect(notificationsAfterAction[0]).toMatchObject({
      kind: "safety",
      accountId: a.account.id,
      safetyReportId: reportId,
      summary: "Your safety report was reviewed and actioned.",
      readAt: null,
    });
    expect(notificationsAfterAction[0]?.summary).not.toContain(
      "Private explanation",
    );

    stack.clock.advanceSeconds(20);
    const repeated = await stack.safetyService.updateSafetyReportStatus(
      reportId,
      "actioned",
    );
    expect(repeated.closedAt).toBe(actionedAt.toISOString());
    const notificationsAfterRepeat = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.kind, "safety"));
    expect(notificationsAfterRepeat).toHaveLength(1);

    stack.clock.advanceSeconds(30);
    const dismissed = await stack.safetyService.updateSafetyReportStatus(
      reportId,
      "dismissed",
    );
    expect(dismissed.status).toBe("dismissed");
    expect(dismissed.closedAt).toBe(actionedAt.toISOString());
    const notificationsAfterDismiss = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.kind, "safety"));
    expect(notificationsAfterDismiss).toHaveLength(2);
    expect(
      notificationsAfterDismiss.some(
        (row) =>
          row.safetyReportId === reportId &&
          row.summary === "Your safety report was reviewed and dismissed.",
      ),
    ).toBe(true);

    stack.clock.advanceSeconds(40);
    const reopened = await stack.safetyService.updateSafetyReportStatus(
      reportId,
      "open",
    );
    expect(reopened.status).toBe("open");
    expect(reopened).not.toHaveProperty("closedAt");

    const [row] = await stack.db
      .select()
      .from(safetyReports)
      .where(eq(safetyReports.id, reportId));
    expect(row?.status).toBe("open");
    expect(row?.closedAt).toBeNull();

    stack.clock.advanceSeconds(50);
    const dismissedFreshAt = stack.clock.now();
    const dismissedDirect = await stack.safetyService.updateSafetyReportStatus(
      reportId,
      "dismissed",
    );
    expect(dismissedDirect.status).toBe("dismissed");
    expect(dismissedDirect.closedAt).toBe(dismissedFreshAt.toISOString());
  });

  it("rejects invalid status values and updates for unknown reports", async () => {
    const stack = createSafetyTestStack({ db: testDatabase.db });
    const { a, b } = await ownerSessionFixture(stack);
    const friendship = await createFriendshipBetween(stack, a, b);
    const created = await postSafetyReport(stack, a, {
      reportedFriendshipId: friendship.id,
    });
    const reportId = asRecord(created.body)["id"] as string;

    await expect(
      stack.safetyService.updateSafetyReportStatus(
        reportId,
        "closed" as never,
      ),
    ).rejects.toMatchObject({ status: 400, code: "invalid_request" });

    await expect(
      stack.safetyService.updateSafetyReportStatus(
        "report-does-not-exist",
        "actioned",
      ),
    ).rejects.toMatchObject({ status: 404, code: "safety_report_not_found" });
  });
});
