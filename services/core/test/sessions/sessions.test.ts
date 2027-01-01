import { randomUUID } from "node:crypto";

import { eq, sql } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  AnalyticsEventSchema,
  findForbiddenContent,
} from "../../src/analytics/index.js";
import { buildPrivacyExport } from "../../src/privacy/export-builder.js";
import { HttpError } from "../../src/http/errors.js";
import {
  legalAcceptances,
  ownerSessions,
  proposalDrafts,
  sessionMessages,
} from "../../src/db/schema.js";
import {
  PROPOSAL_DRAFT_TTL_MS,
  type OwnerSessionTurnInput,
  type OwnerSessionTurnProcessor,
  type SessionTurnResult,
  type SessionMessageView,
} from "../../src/sessions/index.js";
import {
  apiRequest,
  asRecord,
  createFriendsTestDatabase,
  createSessionsTestStack,
  createSessionOwner,
  resetFriendsDatabase,
  sendOwnerMessageViaApi,
  startSession,
  startSessionViaApi,
  TestClock,
  type FriendsTestDatabase,
  type SessionsTestStack,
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
});

function newStack(
  options: {
    readonly clock?: TestClock;
    readonly processor?: OwnerSessionTurnProcessor;
  } = {},
): SessionsTestStack {
  return createSessionsTestStack({
    db: database.db,
    ...(options.clock === undefined ? {} : { clock: options.clock }),
    ...(options.processor === undefined ? {} : { processor: options.processor }),
  });
}

function eventsOf(stack: SessionsTestStack, eventName: string) {
  return stack.analytics.records
    .map((record) => record.event)
    .filter((event) => event.event_name === eventName);
}

describe("Owner sessions C-025/C-026 lifecycle (FEAT-003, NFR-030)", () => {
  it("lists newest activity first, gets, renames, and soft-deletes owner-scoped sessions", async () => {
    const clock = new TestClock();
    const stack = newStack({ clock });
    const ownerA = await createSessionOwner(stack);
    const ownerB = await createSessionOwner(stack);

    const unauth = await apiRequest(stack.app, "GET", "/owner-sessions");
    expect(unauth.status).toBe(401);

    const first = await startSession(stack, ownerA, { correlationId: "corr-start-1" });
    expect(first.body).toMatchObject({
      accountId: ownerA.accountId,
      personalAgentId: ownerA.personalAgentId,
      title: "",
      previewText: "",
      status: "active",
    });
    expect(first.body).not.toHaveProperty("deletedAt");
    expect(typeof first.body["createdAt"]).toBe("string");
    expect(first.body["updatedAt"]).toBe(first.body["createdAt"]);

    clock.advanceSeconds(5);
    const titled = await startSession(stack, ownerA, { body: { title: "  Trip planning  " } });
    expect(titled.body["title"]).toBe("Trip planning");

    clock.advanceSeconds(5);
    const ownerBSession = await startSession(stack, ownerB, { body: { title: "Other owner" } });

    const initialList = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: ownerA.accessToken,
    });
    expect(initialList.status).toBe(200);
    const initialItems = asRecord(initialList.body)["items"] as Record<string, unknown>[];
    expect(initialItems.map((item) => item["id"])).toEqual([titled.id, first.id]);
    expect(initialItems[0]).toMatchObject({
      title: "Trip planning",
      previewText: "",
      status: "active",
    });
    expect(initialItems.some((item) => item["id"] === ownerBSession.id)).toBe(false);

    // Activity on the older session moves it to the top.
    clock.advanceSeconds(5);
    const turn = await sendOwnerMessageViaApi(stack, ownerA, first.id, {
      body: { body: "First goal for the agent" },
    });
    expect(turn.status).toBe(201);
    const updatedList = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: ownerA.accessToken,
    });
    const updatedItems = asRecord(updatedList.body)["items"] as Record<string, unknown>[];
    expect(updatedItems.map((item) => item["id"])).toEqual([first.id, titled.id]);
    expect(updatedItems[0]).toMatchObject({
      title: "First goal for the agent",
      previewText: "First goal for the agent",
    });

    // Owner isolation for detail, rename, and delete.
    expect(
      (await apiRequest(stack.app, "GET", `/owner-sessions/${first.id}`, {
        token: ownerB.accessToken,
      })).status,
    ).toBe(404);
    expect(
      (await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
        token: ownerB.accessToken,
        body: { title: "Hijack" },
      })).status,
    ).toBe(404);
    expect(
      (await apiRequest(stack.app, "DELETE", `/owner-sessions/${first.id}`, {
        token: ownerB.accessToken,
      })).status,
    ).toBe(404);

    const fetched = await apiRequest(stack.app, "GET", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
    });
    expect(fetched.status).toBe(200);
    expect(asRecord(fetched.body)).toMatchObject({ id: first.id, status: "active" });

    const renamed = await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
      body: { title: "  Renamed session  " },
    });
    expect(renamed.status).toBe(200);
    expect(asRecord(renamed.body)["title"]).toBe("Renamed session");

    for (const invalidTitle of ["", "   "]) {
      const refused = await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
        token: ownerA.accessToken,
        body: { title: invalidTitle },
      });
      expect(refused.status, JSON.stringify(invalidTitle)).toBe(422);
      expect(asRecord(refused.body)["code"]).toBe("required_value_missing");
    }
    const tooLong = await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
      body: { title: "x".repeat(101) },
    });
    expect(tooLong.status).toBe(400);
    const missingTitle = await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
      body: {},
    });
    expect(missingTitle.status).toBe(400);
    const extraField = await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
      body: { title: "Okay", previewText: "Injected" },
    });
    expect(extraField.status).toBe(400);

    const afterRefusedRename = await apiRequest(stack.app, "GET", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
    });
    expect(asRecord(afterRefusedRename.body)["title"]).toBe("Renamed session");

    const deleted = await apiRequest(stack.app, "DELETE", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
    });
    expect(deleted.status).toBe(200);
    const deletedBody = asRecord(deleted.body);
    expect(deletedBody["status"]).toBe("deleted");
    expect(typeof deletedBody["deletedAt"]).toBe("string");

    const afterDeleteGet = await apiRequest(stack.app, "GET", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
    });
    expect(afterDeleteGet.status).toBe(200);
    expect(asRecord(afterDeleteGet.body)).toMatchObject({
      id: first.id,
      status: "deleted",
      deletedAt: deletedBody["deletedAt"],
    });

    const listAfterDelete = await apiRequest(stack.app, "GET", "/owner-sessions", {
      token: ownerA.accessToken,
    });
    expect(
      (asRecord(listAfterDelete.body)["items"] as Record<string, unknown>[]).map(
        (item) => item["id"],
      ),
    ).toEqual([titled.id]);

    expect(
      (await apiRequest(stack.app, "GET", `/owner-sessions/${first.id}/messages`, {
        token: ownerA.accessToken,
      })).status,
    ).toBe(404);
    expect(
      (await sendOwnerMessageViaApi(stack, ownerA, first.id, {
        body: { body: "After delete" },
      })).status,
    ).toBe(404);
    expect(
      (await apiRequest(stack.app, "PATCH", `/owner-sessions/${first.id}`, {
        token: ownerA.accessToken,
        body: { title: "After delete" },
      })).status,
    ).toBe(404);

    const deletedAgain = await apiRequest(stack.app, "DELETE", `/owner-sessions/${first.id}`, {
      token: ownerA.accessToken,
    });
    expect(deletedAgain.status).toBe(200);
    expect(asRecord(deletedAgain.body)["deletedAt"]).toBe(deletedBody["deletedAt"]);
  });

  it("defaults title from the first owner message, truncates long defaults, and validates start input", async () => {
    const stack = newStack();
    const owner = await createSessionOwner(stack);

    const invalid = await startSessionViaApi(stack, owner, { body: { title: "x".repeat(101) } });
    expect(invalid.status).toBe(400);
    const extra = await startSessionViaApi(stack, owner, { body: { title: "Ok", status: "closed" } });
    expect(extra.status).toBe(400);
    const rawBad = await apiRequest(stack.app, "POST", "/owner-sessions", {
      token: owner.accessToken,
      rawBody: "{not-json",
    });
    expect(rawBad.status).toBe(400);

    const session = await startSession(stack, owner);
    const titleSource = `  ${"L".repeat(120)}  `;
    const turn = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: titleSource },
    });
    expect(turn.status).toBe(201);

    const fetched = await apiRequest(stack.app, "GET", `/owner-sessions/${session.id}`, {
      token: owner.accessToken,
    });
    const body = asRecord(fetched.body);
    expect(body["title"]).toBe("L".repeat(100));
    expect(body["previewText"]).toBe("L".repeat(120).slice(0, 200));

    // Explicit title is never overwritten by the first owner message.
    const explicit = await startSession(stack, owner, { body: { title: "Keep me" } });
    await sendOwnerMessageViaApi(stack, owner, explicit.id, {
      body: { body: "A different first message" },
    });
    const explicitAfter = await apiRequest(stack.app, "GET", `/owner-sessions/${explicit.id}`, {
      token: owner.accessToken,
    });
    expect(asRecord(explicitAfter.body)["title"]).toBe("Keep me");
    expect(asRecord(explicitAfter.body)["previewText"]).toBe("A different first message");
  });
});

describe("Owner session messages C-027 pagination and search isolation", () => {
  it("returns chronological pages with cursor, and q matches only the current session", async () => {
    const clock = new TestClock();
    const stack = newStack({ clock });
    const owner = await createSessionOwner(stack);
    const otherOwner = await createSessionOwner(stack);

    const session = await startSession(stack, owner);
    const otherSession = await startSession(stack, owner);
    const foreignSession = await startSession(stack, otherOwner);

    const bodies = [
      "alpha needle one",
      "beta two",
      "Needle three",
      "gamma four",
      "delta needle five",
    ];
    const createdIds: string[] = [];
    for (const body of bodies) {
      clock.advanceSeconds(1);
      const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
        body: { body },
      });
      expect(response.status).toBe(201);
      const ownerMessage = asRecord(asRecord(response.body)["ownerMessage"]);
      createdIds.push(ownerMessage["id"] as string);
    }

    const now = clock.now();
    await database.db.insert(sessionMessages).values([
      {
        id: randomUUID(),
        ownerSessionId: otherSession.id,
        senderKind: "owner",
        senderAccountId: owner.accountId,
        senderPersonalAgentId: null,
        body: "OTHER_SESSION_NEEDLE_SENTINEL",
        createdAt: now,
      },
      {
        id: randomUUID(),
        ownerSessionId: foreignSession.id,
        senderKind: "owner",
        senderAccountId: otherOwner.accountId,
        senderPersonalAgentId: null,
        body: "FOREIGN_SESSION_NEEDLE_SENTINEL",
        createdAt: now,
      },
    ]);

    const firstPage = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?limit=2`,
      { token: owner.accessToken },
    );
    expect(firstPage.status).toBe(200);
    const firstBody = asRecord(firstPage.body);
    const firstItems = firstBody["items"] as Record<string, unknown>[];
    expect(firstItems.map((item) => item["id"])).toEqual(createdIds.slice(0, 2));
    expect(typeof firstBody["nextCursor"]).toBe("string");

    const secondPage = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?limit=2&cursor=${firstBody["nextCursor"] as string}`,
      { token: owner.accessToken },
    );
    expect(secondPage.status).toBe(200);
    const secondBody = asRecord(secondPage.body);
    expect(
      (secondBody["items"] as Record<string, unknown>[]).map((item) => item["id"]),
    ).toEqual(createdIds.slice(2, 4));
    expect(typeof secondBody["nextCursor"]).toBe("string");

    const thirdPage = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?limit=2&cursor=${secondBody["nextCursor"] as string}`,
      { token: owner.accessToken },
    );
    expect(thirdPage.status).toBe(200);
    const thirdBody = asRecord(thirdPage.body);
    expect(
      (thirdBody["items"] as Record<string, unknown>[]).map((item) => item["id"]),
    ).toEqual(createdIds.slice(4));
    expect(thirdBody).not.toHaveProperty("nextCursor");

    const search = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?q=needle`,
      { token: owner.accessToken },
    );
    expect(search.status).toBe(200);
    const searchItems = asRecord(search.body)["items"] as Record<string, unknown>[];
    expect(searchItems.map((item) => item["id"])).toEqual([
      createdIds[0],
      createdIds[2],
      createdIds[4],
    ]);
    expect(JSON.stringify(search.body)).not.toContain("OTHER_SESSION_NEEDLE_SENTINEL");
    expect(JSON.stringify(search.body)).not.toContain("FOREIGN_SESSION_NEEDLE_SENTINEL");

    const caseInsensitive = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?q=NEEDLE`,
      { token: owner.accessToken },
    );
    expect(caseInsensitive.status).toBe(200);
    expect(
      (asRecord(caseInsensitive.body)["items"] as Record<string, unknown>[]).map(
        (item) => item["id"],
      ),
    ).toEqual([createdIds[0], createdIds[2], createdIds[4]]);

    const noMatch = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?q=zzz-no-match`,
      { token: owner.accessToken },
    );
    expect(noMatch.status).toBe(200);
    expect(asRecord(noMatch.body)["items"]).toEqual([]);

    const invalidCursor = await apiRequest(
      stack.app,
      "GET",
      `/owner-sessions/${session.id}/messages?cursor=not-a-valid-cursor`,
      { token: owner.accessToken },
    );
    expect(invalidCursor.status).toBe(400);
    for (const badQuery of ["limit=0", "limit=abc", "q=a&q=b", "unknown=1"]) {
      const response = await apiRequest(
        stack.app,
        "GET",
        `/owner-sessions/${session.id}/messages?${badQuery}`,
        { token: owner.accessToken },
      );
      expect(response.status, badQuery).toBe(400);
    }

    expect(
      (await apiRequest(stack.app, "GET", `/owner-sessions/${otherSession.id}/messages`, {
        token: otherOwner.accessToken,
      })).status,
    ).toBe(404);
    expect(
      (await apiRequest(stack.app, "GET", `/owner-sessions/${session.id}/messages`)).status,
    ).toBe(401);
  });
});

describe("Owner session turns C-027, gates, and telemetry (EVT-004, EVT-005)", () => {
  it("persists the owner message, delegates through OwnerSessionTurnProcessor, and emits schema-valid events without message content", async () => {
    const captured: OwnerSessionTurnInput[] = [];
    const agentReply = "Here is a concise plan.";
    const processor: OwnerSessionTurnProcessor = {
      async process(input) {
        captured.push(input);
        const agentMessage: SessionMessageView = {
          id: randomUUID(),
          ownerSessionId: input.ownerSessionId,
          senderKind: "personalAgent",
          senderAccountId: input.accountId,
          senderPersonalAgentId: input.personalAgentId,
          body: agentReply,
          createdAt: new Date(input.now.getTime() + 1000).toISOString(),
        };
        return {
          status: "completed",
          ownerMessage: input.ownerMessage,
          agentMessage,
          searchResults: [input.ownerMessage],
        };
      },
    };
    const customStack = createSessionsTestStack({ db: database.db, processor });
    const owner = await createSessionOwner(customStack);

    const started = await startSession(customStack, owner, {
      correlationId: "corr-session-start",
    });
    const messageBody = "SECRET_MESSAGE_BODY_SENTINEL plan my week";
    const response = await sendOwnerMessageViaApi(customStack, owner, started.id, {
      body: { body: messageBody },
      correlationId: "corr-session-turn",
    });
    expect(response.status).toBe(201);
    const result = asRecord(response.body);
    expect(result["status"]).toBe("completed");
    const ownerMessage = asRecord(result["ownerMessage"]);
    expect(ownerMessage).toMatchObject({
      ownerSessionId: started.id,
      senderKind: "owner",
      senderAccountId: owner.accountId,
      body: messageBody,
    });
    expect(ownerMessage).not.toHaveProperty("senderPersonalAgentId");
    expect(asRecord(result["agentMessage"])).toMatchObject({
      senderKind: "personalAgent",
      senderPersonalAgentId: owner.personalAgentId,
      body: agentReply,
    });

    expect(captured).toHaveLength(1);
    expect(captured[0]).toMatchObject({
      accountId: owner.accountId,
      ownerSessionId: started.id,
      personalAgentId: owner.personalAgentId,
      correlationId: "corr-session-turn",
      sessionId: owner.session.id,
      platform: "ios",
      locale: "en-US",
    });
    expect(captured[0]?.ownerMessage.body).toBe(messageBody);

    const persisted = await database.db
      .select()
      .from(sessionMessages)
      .where(eq(sessionMessages.ownerSessionId, started.id));
    expect(persisted).toHaveLength(1);
    expect(persisted[0]).toMatchObject({
      senderKind: "owner",
      senderAccountId: owner.accountId,
      senderPersonalAgentId: null,
      body: messageBody,
    });

    const sessionAfter = await apiRequest(customStack.app, "GET", `/owner-sessions/${started.id}`, {
      token: owner.accessToken,
    });
    expect(asRecord(sessionAfter.body)).toMatchObject({
      title: messageBody,
      previewText: agentReply,
    });

    const startedEvents = eventsOf(customStack, "owner_session_started");
    const sentEvents = eventsOf(customStack, "owner_session_message_sent");
    expect(startedEvents).toHaveLength(1);
    expect(sentEvents).toHaveLength(1);
    expect(startedEvents[0]?.properties).toEqual({ ownerSessionId: started.id });
    expect(sentEvents[0]?.properties).toEqual({ ownerSessionId: started.id });
    const startRecord = customStack.analytics.records.find(
      (record) => record.event.event_name === "owner_session_started",
    );
    const turnRecord = customStack.analytics.records.find(
      (record) => record.event.event_name === "owner_session_message_sent",
    );
    expect(startRecord?.correlationId).toBe("corr-session-start");
    expect(turnRecord?.correlationId).toBe("corr-session-turn");
    for (const record of customStack.analytics.records) {
      expect(AnalyticsEventSchema.safeParse(record.event).success).toBe(true);
      expect(findForbiddenContent(record.event)).toEqual([]);
    }
    const serializedEvents = JSON.stringify(customStack.analytics.records);
    for (const sentinel of [messageBody, agentReply, owner.account.email, owner.account.displayName]) {
      expect(serializedEvents).not.toContain(sentinel);
    }
    const serializedLogs = customStack.logs.raw.join("");
    for (const sentinel of [messageBody, agentReply, owner.account.email]) {
      expect(serializedLogs).not.toContain(sentinel);
    }
  });

  it("handles processor refusals and invalid results without persisting messages, session defaults, proposals, or EVT-005", async () => {
    let mode: "conflict" | "generic" | "invalid" | "failed" | "failedProposal" = "conflict";
    const processor: OwnerSessionTurnProcessor = {
      async process(input) {
        switch (mode) {
          case "conflict":
            throw new HttpError(
              409,
              "proposal_draft_unavailable",
              "That proposal is no longer available.",
            );
          case "generic":
            throw new Error("synthetic processor failure");
          case "invalid":
            return { status: "completed" } as unknown as SessionTurnResult;
          case "failed":
            return { status: "failed", ownerMessage: input.ownerMessage };
          case "failedProposal":
            return {
              status: "failed",
              ownerMessage: input.ownerMessage,
              addParticipantProposal: {
                proposalId: "prop-never-created",
                friendThreadId: "thread-1",
                accountId: input.accountId,
                personalAgentId: input.personalAgentId,
                displayName: "Friend",
                purpose: "Should not exist",
              },
            } as SessionTurnResult;
        }
      },
    };
    const stack = newStack({ processor });
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner, { correlationId: "corr-start" });

    const originalSession = (await database.db
      .select()
      .from(ownerSessions)
      .where(eq(ownerSessions.id, session.id)))[0];

    for (const [nextMode, expectedStatus] of [
      ["conflict", 409],
      ["generic", 500],
      ["invalid", 500],
      ["failedProposal", 500],
    ] as const) {
      mode = nextMode;
      const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
        body: { body: `TURN_${nextMode}` },
      });
      expect(response.status, nextMode).toBe(expectedStatus);
      const messages = await database.db
        .select()
        .from(sessionMessages)
        .where(eq(sessionMessages.ownerSessionId, session.id));
      expect(messages, nextMode).toHaveLength(0);
      const drafts = await database.db
        .select()
        .from(proposalDrafts)
        .where(eq(proposalDrafts.ownerSessionId, session.id));
      expect(drafts, nextMode).toHaveLength(0);
      const current = (await database.db
        .select()
        .from(ownerSessions)
        .where(eq(ownerSessions.id, session.id)))[0];
      expect(current?.title, nextMode).toBe(originalSession?.title);
      expect(current?.previewText, nextMode).toBe(originalSession?.previewText);
      expect(current?.updatedAt.toISOString(), nextMode).toBe(
        originalSession?.updatedAt.toISOString(),
      );
      expect(eventsOf(stack, "owner_session_message_sent"), nextMode).toHaveLength(0);
    }

    mode = "failed";
    const failedTurn = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "TURN_failed" },
    });
    expect(failedTurn.status).toBe(201);
    expect(asRecord(failedTurn.body)["status"]).toBe("failed");
    expect(eventsOf(stack, "owner_session_message_sent")).toHaveLength(1);
    expect(eventsOf(stack, "owner_session_started")).toHaveLength(1);
  });

  it("validates body shapes and enforces 401/403/404 gates without writing messages", async () => {
    const stack = newStack();
    const owner = await createSessionOwner(stack);
    const otherOwner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    const foreignSession = await startSession(stack, otherOwner);

    for (const rawBody of ["", "{}", JSON.stringify({ body: "" }), JSON.stringify({ body: "   " }), JSON.stringify({ body: "x".repeat(10001) }), JSON.stringify({ body: "Hi", extra: true })]) {
      const response = await apiRequest(
        stack.app,
        "POST",
        `/owner-sessions/${session.id}/messages`,
        { token: owner.accessToken, rawBody },
      );
      expect(response.status, rawBody.slice(0, 40)).toBe(400);
    }
    const missingToken = await apiRequest(
      stack.app,
      "POST",
      `/owner-sessions/${session.id}/messages`,
      { body: { body: "Hello" } },
    );
    expect(missingToken.status).toBe(401);

    const unknown = await sendOwnerMessageViaApi(stack, owner, "missing-session", {
      body: { body: "Hello" },
    });
    expect(unknown.status).toBe(404);
    const foreign = await sendOwnerMessageViaApi(stack, owner, foreignSession.id, {
      body: { body: "Hello" },
    });
    expect(foreign.status).toBe(404);

    // Legal gate refusal on start and on turn.
    const noLegalOwner = await createSessionOwner(stack, { legal: false });
    const noLegalStart = await startSessionViaApi(stack, noLegalOwner);
    expect(noLegalStart.status).toBe(403);
    expect(asRecord(noLegalStart.body)["code"]).toBe("legal_gate_required");

    await database.db
      .delete(legalAcceptances)
      .where(eq(legalAcceptances.accountId, owner.accountId));
    const legalTurn = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "Blocked by legal" },
    });
    expect(legalTurn.status).toBe(403);
    expect(asRecord(legalTurn.body)["code"]).toBe("legal_gate_required");

    const inactiveOwner = await createSessionOwner(stack, { accountStatus: "deactivated" });
    const inactiveStart = await startSessionViaApi(stack, inactiveOwner);
    expect(inactiveStart.status).toBe(403);
    expect(asRecord(inactiveStart.body)["code"]).toBe("account_inactive");

    const pausedOwner = await createSessionOwner(stack, { agentStatus: "paused" });
    const pausedStart = await startSessionViaApi(stack, pausedOwner);
    expect(pausedStart.status).toBe(403);
    expect(asRecord(pausedStart.body)["code"]).toBe("agent_unavailable");

    const activeOwner = await createSessionOwner(stack);
    const activeSession = await startSession(stack, activeOwner);
    await database.db
      .update(ownerSessions)
      .set({ status: "closed" })
      .where(eq(ownerSessions.id, activeSession.id));
    const closedTurn = await sendOwnerMessageViaApi(stack, activeOwner, activeSession.id, {
      body: { body: "Closed session turn" },
    });
    expect(closedTurn.status).toBe(404);

    const rows = await database.db
      .select()
      .from(sessionMessages)
      .where(eq(sessionMessages.ownerSessionId, session.id));
    expect(rows).toHaveLength(0);
  });
});

describe("Private proposal-draft store (NFR-046)", () => {
  it("stores in private schema, expires after 24 hours, consumes/cancels once, deletes on source session close/delete, and stays out of exports", async () => {
    const clock = new TestClock();
    const stack = newStack({ clock });
    const owner = await createSessionOwner(stack);
    const otherOwner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    const otherSession = await startSession(stack, owner);
    const foreignSession = await startSession(stack, otherOwner);
    const store = stack.draftStore;

    const tableRows = await database.db.execute<{
      table_schema: string;
      table_name: string;
    }>(
      sql`SELECT table_schema, table_name FROM information_schema.tables WHERE table_name = 'proposal_drafts'`,
    );
    expect(tableRows.rows).toEqual([
      { table_schema: "private", table_name: "proposal_drafts" },
    ]);

    const secretPayload = {
      purpose: "DRAFT_PURPOSE_SENTINEL",
      participants: [
        {
          accountId: otherOwner.accountId,
          personalAgentId: otherOwner.personalAgentId,
          displayName: otherOwner.account.displayName,
        },
      ],
    };
    const created = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: secretPayload,
    });
    expect(created.proposalId.length).toBeGreaterThan(0);
    expect(created.expiresAt.getTime() - created.createdAt.getTime()).toBe(
      PROPOSAL_DRAFT_TTL_MS,
    );
    expect(created.payload).toEqual(secretPayload);

    expect(await store.get(created.proposalId, otherOwner.accountId)).toBeNull();
    expect(await store.consume(created.proposalId, otherOwner.accountId)).toBeNull();
    expect(await store.get(created.proposalId, owner.accountId)).toMatchObject({
      proposalId: created.proposalId,
      kind: "friendThread",
    });
    expect(await store.consume(created.proposalId, owner.accountId)).toMatchObject({
      proposalId: created.proposalId,
    });
    expect(await store.consume(created.proposalId, owner.accountId)).toBeNull();
    expect(await store.get(created.proposalId, owner.accountId)).toBeNull();

    const toCancel = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "addParticipant",
      payload: { purpose: "Cancel me" },
    });
    expect(await store.cancel(toCancel.proposalId, otherOwner.accountId)).toBe(false);
    expect(await store.cancel(toCancel.proposalId, owner.accountId)).toBe(true);
    expect(await store.cancel(toCancel.proposalId, owner.accountId)).toBe(false);
    expect(await store.get(toCancel.proposalId, owner.accountId)).toBeNull();

    const expiring = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "Expire me" },
    });
    const justBeforeExpiry = new Date(
      expiring.expiresAt.getTime() - 1,
    );
    expect(await store.get(expiring.proposalId, owner.accountId, justBeforeExpiry)).not.toBeNull();
    expect(await store.get(expiring.proposalId, owner.accountId, expiring.expiresAt)).toBeNull();
    expect(await store.get(expiring.proposalId, owner.accountId)).toBeNull();

    const consumeExpired = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "Consume after expiry" },
    });
    expect(
      await store.consume(
        consumeExpired.proposalId,
        owner.accountId,
        consumeExpired.expiresAt,
      ),
    ).toBeNull();

    const pruneOne = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "Prune one" },
    });
    const pruneTwo = await store.create({
      accountId: owner.accountId,
      ownerSessionId: otherSession.id,
      kind: "addParticipant",
      payload: { purpose: "Prune two" },
    });
    const fresh = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "Fresh after prune" },
      now: new Date(pruneOne.expiresAt.getTime() + 1),
    });
    const pruned = await store.pruneExpired(new Date(pruneOne.expiresAt.getTime() + 1));
    expect(pruned).toBeGreaterThanOrEqual(2);
    expect(await store.get(pruneOne.proposalId, owner.accountId)).toBeNull();
    expect(await store.get(pruneTwo.proposalId, owner.accountId)).toBeNull();
    expect(await store.get(fresh.proposalId, owner.accountId)).toMatchObject({
      proposalId: fresh.proposalId,
    });

    await expect(
      store.create({
        accountId: owner.accountId,
        ownerSessionId: foreignSession.id,
        kind: "friendThread",
        payload: { purpose: "Foreign session" },
      }),
    ).rejects.toMatchObject({ status: 404 });

    const deleteOne = await store.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "Delete with session" },
    });
    const closeOne = await store.create({
      accountId: owner.accountId,
      ownerSessionId: otherSession.id,
      kind: "addParticipant",
      payload: { purpose: "Delete on close" },
    });
    const foreignDraft = await store.create({
      accountId: otherOwner.accountId,
      ownerSessionId: foreignSession.id,
      kind: "friendThread",
      payload: { purpose: "Foreign preserve" },
    });

    const exported = await buildPrivacyExport(
      database.db,
      owner.accountId,
      clock.now(),
    );
    const exportedJson = JSON.stringify(exported);
    expect(Object.keys(exported)).not.toContain("proposalDrafts");
    expect(exportedJson).not.toContain("DRAFT_PURPOSE_SENTINEL");
    expect(exportedJson).not.toContain(deleteOne.proposalId);

    await stack.sessionsService.deleteOwnerSession(owner.accountId, session.id);
    expect(await store.get(deleteOne.proposalId, owner.accountId)).toBeNull();
    expect(await store.get(foreignDraft.proposalId, otherOwner.accountId)).not.toBeNull();

    const closed = await stack.sessionsService.closeOwnerSession(
      owner.accountId,
      otherSession.id,
    );
    expect(closed.status).toBe("closed");
    expect(await store.get(closeOne.proposalId, owner.accountId)).toBeNull();

    const deleteCount = await store.deleteForSession(foreignSession.id);
    expect(deleteCount).toBe(1);
    expect(await store.get(foreignDraft.proposalId, otherOwner.accountId)).toBeNull();
  });

  it("deletes drafts created during a refused turn while preserving earlier drafts", async () => {
    let stackRef: SessionsTestStack | undefined;
    const processor: OwnerSessionTurnProcessor = {
      async process(input) {
        const current = stackRef;
        if (current === undefined) {
          throw new Error("stack missing");
        }
        await current.draftStore.create({
          accountId: input.accountId,
          ownerSessionId: input.ownerSessionId,
          kind: "friendThread",
          payload: { purpose: "LEAKED_ON_FAILURE" },
        });
        throw new HttpError(409, "proposal_draft_unavailable", "Proposal unavailable.");
      },
    };
    const stack = newStack({ processor });
    stackRef = stack;
    const owner = await createSessionOwner(stack);
    const session = await startSession(stack, owner);
    const earlier = await stack.draftStore.create({
      accountId: owner.accountId,
      ownerSessionId: session.id,
      kind: "friendThread",
      payload: { purpose: "EARLIER_VALID_DRAFT" },
    });

    const response = await sendOwnerMessageViaApi(stack, owner, session.id, {
      body: { body: "This turn fails after creating a draft" },
    });
    expect(response.status).toBe(409);
    const remaining = await database.db
      .select()
      .from(proposalDrafts)
      .where(eq(proposalDrafts.ownerSessionId, session.id));
    expect(remaining.map((row) => row.id)).toEqual([earlier.proposalId]);
  });
});
