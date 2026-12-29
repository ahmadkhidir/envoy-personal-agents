import { randomUUID } from "node:crypto";

import { and, eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import {
  deviceRegistrations,
  friendships,
  notifications,
} from "../../src/db/schema.js";
import { DeliveryError } from "../../src/delivery/index.js";
import type {
  NotificationKind,
  RecordNotificationInput,
} from "../../src/notifications/contracts.js";
import {
  apiRequest,
  asRecord,
  createNotificationsTestDatabase,
  createNotificationsTestStack,
  createOwner,
  resetNotificationsDatabase,
  type NotificationsTestDatabase,
  type NotificationsTestStack,
  type TestOwner,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: NotificationsTestDatabase;

beforeAll(async () => {
  testDatabase = await createNotificationsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetNotificationsDatabase(testDatabase.db);
});

const NOTIFICATION_KEYS = [
  "accountId",
  "actingPersonalAgentId",
  "approvalRequestId",
  "connectedActionId",
  "createdAt",
  "friendThreadId",
  "friendshipId",
  "id",
  "kind",
  "readAt",
  "safetyReportId",
  "summary",
];

function newTriggerInput(
  owner: TestOwner,
  overrides: Partial<RecordNotificationInput> = {},
): RecordNotificationInput {
  return {
    accountId: owner.account.id,
    sourceEventId: `event-${randomUUID()}`,
    kind: "approvalRequest",
    summary: "An action is waiting for your decision.",
    ...overrides,
  };
}

async function triggerNotification(
  stack: NotificationsTestStack,
  owner: TestOwner,
  overrides: Partial<RecordNotificationInput> = {},
) {
  return stack.service.recordNotification(newTriggerInput(owner, overrides), {
    correlationId: "corr-trigger-1",
  });
}

async function registerDevice(
  stack: NotificationsTestStack,
  owner: TestOwner,
  platform: "ios" | "android",
  pushToken: string,
) {
  const response = await apiRequest(stack.app, "POST", "/devices", {
    token: owner.accessToken,
    body: { platform, pushToken },
  });
  expect(response.status).toBe(201);
  return {
    response,
    registration: asRecord(response.body),
    id: asRecord(response.body)["id"] as string,
  };
}

function assertNotificationKeys(notification: Record<string, unknown>): void {
  for (const key of Object.keys(notification)) {
    expect(NOTIFICATION_KEYS).toContain(key);
  }
  expect(notification).not.toHaveProperty("sourceEventId");
  expect(notification).not.toHaveProperty("eventKey");
  expect(notification).not.toHaveProperty("body");
}

describe("C-050/C-051 owner-scoped Notification list and read state (FEAT-013)", () => {
  it("lists only the owner's notifications newest-first with cursor pagination, unread filter, and unread count", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const otherOwner = await createOwner(stack);

    const created: { id: string; createdAt: string }[] = [];
    for (let index = 0; index < 5; index += 1) {
      stack.clock.advanceSeconds(1);
      const notification = await triggerNotification(stack, owner, {
        sourceEventId: `list-${index}`,
        summary: `Update number ${index + 1}.`,
        ...(index === 4
          ? { actingPersonalAgentId: owner.personalAgent.id, kind: "approvalRequest" as NotificationKind }
          : {}),
      });
      created.push({ id: notification.id, createdAt: notification.createdAt });
    }
    const otherNotification = await triggerNotification(stack, otherOwner, {
      sourceEventId: "other-list",
      summary: "Other owner update.",
    });

    const firstPage = await apiRequest(stack.app, "GET", "/notifications?limit=2", {
      token: owner.accessToken,
    });
    expect(firstPage.status).toBe(200);
    const firstBody = asRecord(firstPage.body);
    expect(firstBody["unreadCount"]).toBe(5);
    expect(typeof firstBody["nextCursor"]).toBe("string");
    const firstItems = firstBody["items"] as Record<string, unknown>[];
    expect(firstItems).toHaveLength(2);
    expect(firstItems.map((item) => item["id"])).toEqual([
      created[4]?.id,
      created[3]?.id,
    ]);
    expect(firstItems[0]).toMatchObject({
      accountId: owner.account.id,
      actingPersonalAgentId: owner.personalAgent.id,
      kind: "approvalRequest",
      summary: "Update number 5.",
    });
    expect(firstItems[1]).not.toHaveProperty("actingPersonalAgentId");
    for (const item of firstItems) {
      assertNotificationKeys(item);
    }

    const seenIds: string[] = [];
    let cursor: string | undefined;
    for (;;) {
      const query =
        cursor === undefined
          ? "limit=2"
          : `limit=2&cursor=${encodeURIComponent(cursor)}`;
      const response = await apiRequest(stack.app, "GET", `/notifications?${query}`, {
        token: owner.accessToken,
      });
      expect(response.status).toBe(200);
      const body = asRecord(response.body);
      expect(body["unreadCount"]).toBe(5);
      const items = body["items"] as Record<string, unknown>[];
      seenIds.push(...items.map((item) => item["id"] as string));
      const next = body["nextCursor"];
      cursor = typeof next === "string" ? next : undefined;
      if (cursor === undefined) {
        break;
      }
    }
    expect(seenIds).toEqual([...created].reverse().map((item) => item.id));
    expect(new Set(seenIds).size).toBe(5);

    const unreadFilter = await apiRequest(stack.app, "GET", "/notifications?filter=unread", {
      token: owner.accessToken,
    });
    expect(unreadFilter.status).toBe(200);
    const unreadBody = asRecord(unreadFilter.body);
    expect((unreadBody["items"] as unknown[]).length).toBe(5);
    expect(unreadBody["unreadCount"]).toBe(5);
    expect(unreadBody["nextCursor"]).toBeUndefined();

    const otherList = await apiRequest(stack.app, "GET", "/notifications", {
      token: otherOwner.accessToken,
    });
    expect(otherList.status).toBe(200);
    const otherItems = asRecord(otherList.body)["items"] as Record<string, unknown>[];
    expect(otherItems.map((item) => item["id"])).toEqual([otherNotification.id]);
    expect(otherItems[0]?.["accountId"]).toBe(otherOwner.account.id);
  });

  it("marks one notification read owner-scoped, preserves readAt, emits EVT-017, and marks all read idempotently", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const otherOwner = await createOwner(stack);

    stack.clock.advanceSeconds(1);
    const first = await triggerNotification(stack, owner, {
      sourceEventId: "read-first",
      kind: "friendInvitation",
      summary: "A friend invitation is waiting.",
    });
    stack.clock.advanceSeconds(1);
    const second = await triggerNotification(stack, owner, {
      sourceEventId: "read-second",
      kind: "system",
      summary: "Your legal documents were updated.",
    });
    const other = await triggerNotification(stack, otherOwner, {
      sourceEventId: "read-other",
      summary: "Other owner notification.",
    });

    const marked = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${first.id}/read`,
      {
        token: owner.accessToken,
        correlationId: "corr-open-1",
      },
    );
    expect(marked.status).toBe(200);
    const markedBody = asRecord(marked.body);
    expect(markedBody["id"]).toBe(first.id);
    expect(typeof markedBody["readAt"]).toBe("string");
    assertNotificationKeys(markedBody);

    const firstReadEvents = stack.analytics.records.filter(
      (record) => record.event.event_name === "notification_opened",
    );
    expect(firstReadEvents).toHaveLength(1);
    expect(firstReadEvents[0]?.correlationId).toBe("corr-open-1");
    expect(firstReadEvents[0]?.event.properties).toEqual({
      notificationId: first.id,
      notificationKind: "friendInvitation",
    });
    expect(JSON.stringify(firstReadEvents[0]?.event)).not.toContain(
      "A friend invitation is waiting.",
    );
    expect(JSON.stringify(firstReadEvents[0]?.event)).not.toContain(
      owner.account.email,
    );

    const afterOneRead = await apiRequest(stack.app, "GET", "/notifications", {
      token: owner.accessToken,
    });
    expect(asRecord(afterOneRead.body)["unreadCount"]).toBe(1);
    const unreadOnly = await apiRequest(
      stack.app,
      "GET",
      "/notifications?filter=unread",
      { token: owner.accessToken },
    );
    const unreadItems = asRecord(unreadOnly.body)["items"] as Record<string, unknown>[];
    expect(unreadItems.map((item) => item["id"])).toEqual([second.id]);
    expect(asRecord(unreadOnly.body)["unreadCount"]).toBe(1);

    stack.clock.advanceSeconds(30);
    const markedAgain = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${first.id}/read`,
      { token: owner.accessToken, correlationId: "corr-open-2" },
    );
    expect(markedAgain.status).toBe(200);
    expect(asRecord(markedAgain.body)["readAt"]).toBe(markedBody["readAt"]);

    const foreignRead = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${second.id}/read`,
      { token: otherOwner.accessToken },
    );
    expect(foreignRead.status).toBe(404);
    expect(foreignRead.body).toMatchObject({ code: "notification_not_found" });
    const unknownRead = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${randomUUID()}/read`,
      { token: owner.accessToken },
    );
    expect(unknownRead.status).toBe(404);

    const [secondRow] = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.id, second.id));
    expect(secondRow?.readAt).toBeNull();

    const eventsBeforeMarkAll = stack.analytics.records.filter(
      (record) => record.event.event_name === "notification_opened",
    ).length;
    const markAll = await apiRequest(stack.app, "PUT", "/notifications", {
      token: owner.accessToken,
    });
    expect(markAll.status).toBe(204);
    expect(markAll.text).toBe("");
    const markAllAgain = await apiRequest(stack.app, "PUT", "/notifications", {
      token: owner.accessToken,
    });
    expect(markAllAgain.status).toBe(204);
    expect(markAllAgain.text).toBe("");
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "notification_opened",
      ).length,
    ).toBe(eventsBeforeMarkAll);

    const allRead = await apiRequest(stack.app, "GET", "/notifications", {
      token: owner.accessToken,
    });
    expect(asRecord(allRead.body)["unreadCount"]).toBe(0);
    const filteredEmpty = await apiRequest(
      stack.app,
      "GET",
      "/notifications?filter=unread",
      { token: owner.accessToken },
    );
    expect(asRecord(filteredEmpty.body)["items"]).toEqual([]);
    expect(asRecord(filteredEmpty.body)["unreadCount"]).toBe(0);

    const otherList = await apiRequest(stack.app, "GET", "/notifications", {
      token: otherOwner.accessToken,
    });
    expect(asRecord(otherList.body)["unreadCount"]).toBe(1);
    expect(
      (asRecord(otherList.body)["items"] as Record<string, unknown>[])[0]?.["id"],
    ).toBe(other.id);
  });

  it("keeps notifications readable after their source record is deleted and emits no source body", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const otherOwner = await createOwner(stack);
    const [accountAId, accountBId] = [owner.account.id, otherOwner.account.id].sort() as [
      string,
      string,
    ];
    const friendshipId = `friendship-${randomUUID()}`;
    const now = stack.clock.now();
    await stack.db.insert(friendships).values({
      id: friendshipId,
      accountAId,
      accountBId,
      accountAConsentStatus: "consented",
      accountBConsentStatus: "pending",
      status: "pending",
      createdAt: now,
      updatedAt: now,
    });

    const notification = await triggerNotification(stack, owner, {
      sourceEventId: "source-deleted",
      kind: "friendInvitation",
      summary: "A new friend invitation is waiting.",
      friendshipId,
    });
    await stack.db.delete(friendships).where(eq(friendships.id, friendshipId));

    const list = await apiRequest(stack.app, "GET", "/notifications", {
      token: owner.accessToken,
    });
    expect(list.status).toBe(200);
    const item = (asRecord(list.body)["items"] as Record<string, unknown>[])[0];
    expect(item?.["id"]).toBe(notification.id);
    expect(item).not.toHaveProperty("friendshipId");
    expect(list.text).not.toContain("message body");

    const open = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notification.id}/read`,
      { token: owner.accessToken },
    );
    expect(open.status).toBe(200);
    expect(typeof asRecord(open.body)["readAt"]).toBe("string");
  });

  it("rejects invalid list queries and unauthenticated calls without changing read state", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const notification = await triggerNotification(stack, owner, {
      sourceEventId: "query-validation",
      summary: "Query validation notification.",
    });

    const invalidPaths = [
      "/notifications?filter=read",
      "/notifications?filter=all&filter=unread",
      "/notifications?unknown=1",
      "/notifications?limit=0",
      "/notifications?limit=-1",
      "/notifications?limit=1.5",
      "/notifications?limit=abc",
      "/notifications?cursor=not-a-valid-cursor",
    ];
    for (const path of invalidPaths) {
      const response = await apiRequest(stack.app, "GET", path, {
        token: owner.accessToken,
      });
      expect(response.status, path).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }

    const unauthenticatedList = await apiRequest(stack.app, "GET", "/notifications");
    expect(unauthenticatedList.status).toBe(401);
    const invalidTokenList = await apiRequest(stack.app, "GET", "/notifications", {
      token: "not-a-session-token",
    });
    expect(invalidTokenList.status).toBe(401);
    const unauthenticatedRead = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notification.id}/read`,
    );
    expect(unauthenticatedRead.status).toBe(401);
    const invalidCorrelation = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notification.id}/read`,
      { token: owner.accessToken, correlationId: "   " },
    );
    expect(invalidCorrelation.status).toBe(400);

    const [row] = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.id, notification.id));
    expect(row?.readAt).toBeNull();
  });
});

describe("Notification triggers, dedupe, and push delivery (FEAT-013, NFR-037)", () => {
  it("writes the in-app Notification before attempting push, dedupes source events, and keeps source data out of logs", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack, {
      email: "maya.private@example.test",
      displayName: "Maya Private",
    });
    const registered = await registerDevice(
      stack,
      owner,
      "ios",
      "fcm-secret-token-before-push",
    );
    const sourceEventId = "action-result:connected-action-1";
    const summary = "Your connected action finished.";

    let observedRow:
      | {
          readonly id: string;
          readonly summary: string;
          readonly readAt: Date | null;
          readonly accountId: string;
        }
      | undefined;
    stack.pushTransport.onSend = async (message) => {
      const notificationId = message.data?.["notificationId"];
      expect(typeof notificationId).toBe("string");
      const [row] = await stack.db
        .select({
          id: notifications.id,
          summary: notifications.summary,
          readAt: notifications.readAt,
          accountId: notifications.accountId,
        })
        .from(notifications)
        .where(eq(notifications.id, notificationId ?? ""));
      observedRow = row;
    };

    const input: RecordNotificationInput = {
      accountId: owner.account.id,
      sourceEventId,
      kind: "actionResult",
      summary,
      actingPersonalAgentId: owner.personalAgent.id,
    };
    const notification = await stack.service.recordNotification(input, {
      correlationId: "corr-trigger-order",
    });

    expect(observedRow).toEqual({
      id: notification.id,
      summary,
      readAt: null,
      accountId: owner.account.id,
    });
    expect(stack.pushTransport.messages).toHaveLength(1);
    expect(stack.pushTransport.messages[0]).toEqual({
      token: "fcm-secret-token-before-push",
      title: "Action update",
      body: summary,
      data: {
        notificationId: notification.id,
        notificationKind: "actionResult",
      },
    });
    expect(notification).toMatchObject({
      id: expect.stringMatching(/^ntf_/),
      accountId: owner.account.id,
      kind: "actionResult",
      summary,
      actingPersonalAgentId: owner.personalAgent.id,
    });
    assertNotificationKeys(notification as unknown as Record<string, unknown>);

    const replay = await stack.service.recordNotification(input, {
      correlationId: "corr-trigger-replay",
    });
    expect(replay.id).toBe(notification.id);
    expect(stack.pushTransport.messages).toHaveLength(1);
    const stored = await stack.db
      .select()
      .from(notifications)
      .where(
        and(
          eq(notifications.accountId, owner.account.id),
          eq(notifications.id, notification.id),
        ),
      );
    expect(stored).toHaveLength(1);

    const concurrentInput = newTriggerInput(owner, {
      sourceEventId: "approval:concurrent-event",
      summary: "Concurrent duplicate trigger.",
    });
    const concurrentResults = await Promise.all([
      stack.service.recordNotification(concurrentInput, {
        correlationId: "corr-concurrent-1",
      }),
      stack.service.recordNotification(concurrentInput, {
        correlationId: "corr-concurrent-2",
      }),
    ]);
    expect(concurrentResults[0]?.id).toBe(concurrentResults[1]?.id);
    expect(stack.pushTransport.messages).toHaveLength(2);
    const concurrentRows = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.id, concurrentResults[0]?.id ?? ""));
    expect(concurrentRows).toHaveLength(1);

    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain("fcm-secret-token-before-push");
    expect(serializedLogs).not.toContain("maya.private@example.test");
    expect(serializedLogs).not.toContain("Maya Private");
    expect(serializedLogs).not.toContain(summary);
    expect(registered.registration).not.toHaveProperty("pushToken");
  });

  it("rejects Notification inputs carrying bodies, PII, or out-of-bounds summaries", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const base = newTriggerInput(owner, { sourceEventId: "strict-input" });

    const forbiddenInputs = [
      { ...base, body: "private source message body" },
      { ...base, email: "maya@example.test" },
      { ...base, displayName: "Maya" },
      { ...base, summary: "   " },
      { ...base, summary: "x".repeat(501) },
    ];
    for (const bad of forbiddenInputs) {
      await expect(
        stack.service.recordNotification(bad as unknown as RecordNotificationInput),
      ).rejects.toMatchObject({ status: 400 });
    }

    const rows = await stack.db.select().from(notifications);
    expect(rows).toHaveLength(0);

    const boundary = await triggerNotification(stack, owner, {
      sourceEventId: "max-summary",
      summary: "x".repeat(500),
    });
    expect(boundary.summary).toHaveLength(500);
  });

  it("keeps the in-app Notification intact when push fails and never logs tokens or summary text", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const secretToken = "fcm-secret-token-push-failure";
    await registerDevice(stack, owner, "ios", secretToken);
    const summary = "Private notification summary text.";
    stack.pushTransport.failure = new DeliveryError(
      "push_delivery_failed",
      `Provider rejected token ${secretToken}`,
      { provider: "fcm", status: 503 },
    );

    const notification = await triggerNotification(stack, owner, {
      sourceEventId: "push-failure",
      kind: "safety",
      summary,
    });
    expect(stack.pushTransport.messages).toHaveLength(1);

    const [stored] = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.id, notification.id));
    expect(stored).toMatchObject({
      id: notification.id,
      accountId: owner.account.id,
      kind: "safety",
      summary,
      readAt: null,
    });

    const failureLogs = stack.logs.entries.filter(
      (entry) => entry["event"] === "notifications.push.failed",
    );
    expect(failureLogs).toHaveLength(1);
    expect(failureLogs[0]).toMatchObject({
      notificationId: notification.id,
      notificationKind: "safety",
      code: "push_delivery_failed",
      provider: "fcm",
      status: 503,
    });
    expect(failureLogs[0]).not.toHaveProperty("token");
    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain(secretToken);
    expect(serializedLogs).not.toContain(summary);
  });

  it("sends no push when the owner has no active device and still records the Notification", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const notification = await triggerNotification(stack, owner, {
      sourceEventId: "no-device",
      kind: "system",
      summary: "A system notice.",
    });
    expect(stack.pushTransport.messages).toHaveLength(0);
    const [stored] = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.id, notification.id));
    expect(stored?.id).toBe(notification.id);
  });
});

describe("C-052/C-053 device registration and revocation (FEAT-013, NFR-044)", () => {
  it("registers and refreshes an active device without returning or logging the push token", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const pushToken = "fcm-token-registration-secret";

    const first = await registerDevice(stack, owner, "ios", pushToken);
    expect(Object.keys(first.registration).sort()).toEqual([
      "accountId",
      "createdAt",
      "id",
      "platform",
      "status",
      "updatedAt",
    ]);
    expect(first.registration).toMatchObject({
      accountId: owner.account.id,
      platform: "ios",
      status: "active",
    });
    expect(first.response.text).not.toContain(pushToken);

    const stored = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, first.id));
    expect(stored).toHaveLength(1);
    expect(stored[0]).toMatchObject({
      accountId: owner.account.id,
      platform: "ios",
      pushToken,
      status: "active",
    });

    stack.clock.advanceSeconds(10);
    const refreshed = await registerDevice(stack, owner, "android", pushToken);
    expect(refreshed.id).toBe(first.id);
    expect(refreshed.registration).toMatchObject({
      id: first.id,
      accountId: owner.account.id,
      platform: "android",
      status: "active",
      createdAt: first.registration["createdAt"],
    });
    expect(refreshed.registration["updatedAt"]).not.toBe(
      first.registration["updatedAt"],
    );

    const rows = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.accountId, owner.account.id));
    expect(rows).toHaveLength(1);
    expect(rows[0]?.status).toBe("active");
    expect(rows[0]?.pushToken).toBe(pushToken);

    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain(pushToken);
  });

  it("rejects invalid device registration payloads and leaves no active registration on failure", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);

    const invalidBodies: unknown[] = [
      { pushToken: "missing-platform" },
      { platform: "web", pushToken: "wrong-platform" },
      { platform: "ios", pushToken: "   " },
      { platform: "ios", pushToken: "x".repeat(501) },
      { platform: "ios", pushToken: "line\nbreak" },
      { platform: "ios", pushToken: "valid-token", extra: true },
    ];
    for (const body of invalidBodies) {
      const response = await apiRequest(stack.app, "POST", "/devices", {
        token: owner.accessToken,
        body,
      });
      expect(response.status).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }
    const malformed = await apiRequest(stack.app, "POST", "/devices", {
      token: owner.accessToken,
      rawBody: "{",
    });
    expect(malformed.status).toBe(400);
    const unauthenticated = await apiRequest(stack.app, "POST", "/devices", {
      body: { platform: "ios", pushToken: "unauth-token" },
    });
    expect(unauthenticated.status).toBe(401);

    expect(await stack.db.select().from(deviceRegistrations)).toHaveLength(0);

    await expect(
      stack.service.registerDevice("missing-account", {
        platform: "ios",
        pushToken: "token-for-missing-account",
      }),
    ).rejects.toThrow();
    expect(
      await stack.db
        .select()
        .from(deviceRegistrations)
        .where(eq(deviceRegistrations.pushToken, "token-for-missing-account")),
    ).toHaveLength(0);
  });

  it("revokes a device owner-scoped, deletes its token, and stops further push to it", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const otherOwner = await createOwner(stack);
    const tokenA = "fcm-token-owner-a-revoke";
    const tokenB = "fcm-token-owner-b-keep";
    const deviceA = await registerDevice(stack, owner, "ios", tokenA);
    const deviceB = await registerDevice(stack, otherOwner, "android", tokenB);

    const foreignDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${deviceA.id}`,
      { token: otherOwner.accessToken },
    );
    expect(foreignDelete.status).toBe(404);
    expect(foreignDelete.body).toMatchObject({ code: "device_not_found" });

    const unknownDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${randomUUID()}`,
      { token: owner.accessToken },
    );
    expect(unknownDelete.status).toBe(404);

    const unauthDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${deviceA.id}`,
    );
    expect(unauthDelete.status).toBe(401);

    const [stillActive] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, deviceA.id));
    expect(stillActive?.status).toBe("active");
    expect(stillActive?.pushToken).toBe(tokenA);

    const revoked = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${deviceA.id}`,
      { token: owner.accessToken },
    );
    expect(revoked.status).toBe(204);
    expect(revoked.text).toBe("");

    const [afterRevoke] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, deviceA.id));
    expect(afterRevoke?.status).toBe("revoked");
    expect(afterRevoke?.pushToken).not.toBe(tokenA);
    expect(afterRevoke?.pushToken).not.toContain(tokenA);
    const [otherAfterDelete] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, deviceB.id));
    expect(otherAfterDelete?.status).toBe("active");
    expect(otherAfterDelete?.pushToken).toBe(tokenB);

    const repeated = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${deviceA.id}`,
      { token: owner.accessToken },
    );
    expect(repeated.status).toBe(204);

    await triggerNotification(stack, owner, {
      sourceEventId: "after-revoke-a",
      summary: "No push should reach revoked device A.",
    });
    expect(stack.pushTransport.messages).toHaveLength(0);
    const inApp = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, owner.account.id));
    expect(inApp).toHaveLength(1);

    await triggerNotification(stack, otherOwner, {
      sourceEventId: "after-revoke-b",
      summary: "Push should still reach device B.",
    });
    expect(stack.pushTransport.messages).toHaveLength(1);
    expect(stack.pushTransport.messages[0]?.token).toBe(tokenB);

    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain(tokenA);
    expect(serializedLogs).not.toContain(tokenB);
  });

  it("revokes tokens for sign-out and account deletion while leaving other owners untouched", async () => {
    const stack = createNotificationsTestStack({ db: testDatabase.db });
    const owner = await createOwner(stack);
    const otherOwner = await createOwner(stack);
    const deviceOne = await registerDevice(stack, owner, "ios", "fcm-token-signout-one");
    const deviceTwo = await registerDevice(stack, owner, "android", "fcm-token-delete-two");
    const otherDevice = await registerDevice(
      stack,
      otherOwner,
      "ios",
      "fcm-token-other-owner",
    );

    expect(
      await stack.service.revokeDeviceForSignOut(owner.account.id, undefined),
    ).toBe(false);
    expect(
      await stack.service.revokeDeviceForSignOut(otherOwner.account.id, deviceOne.id),
    ).toBe(false);
    expect(
      await stack.service.revokeDeviceForSignOut(owner.account.id, deviceOne.id),
    ).toBe(true);

    const [signedOut] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, deviceOne.id));
    expect(signedOut?.status).toBe("revoked");
    expect(signedOut?.pushToken).not.toContain("fcm-token-signout-one");
    const [stillActive] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, deviceTwo.id));
    expect(stillActive?.status).toBe("active");

    const revokedCount = await stack.service.revokeAllDevicesForAccount(owner.account.id);
    expect(revokedCount).toBe(2);
    const ownerDevices = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.accountId, owner.account.id));
    expect(ownerDevices).toHaveLength(2);
    for (const device of ownerDevices) {
      expect(device.status).toBe("revoked");
      expect(device.pushToken).toMatch(/^revoked:/);
    }
    const [otherAfter] = await stack.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, otherDevice.id));
    expect(otherAfter?.status).toBe("active");
    expect(otherAfter?.pushToken).toBe("fcm-token-other-owner");

    await triggerNotification(stack, owner, {
      sourceEventId: "after-account-deletion-hook",
      summary: "No push after account deletion hook.",
    });
    expect(stack.pushTransport.messages).toHaveLength(0);
  });
});
