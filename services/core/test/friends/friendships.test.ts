import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import {
  friendships,
  notifications,
} from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createFriendsTestDatabase,
  createFriendsTestStack,
  createOwner,
  inviteViaApi,
  makeActiveFriends,
  resetFriendsDatabase,
  respondViaApi,
  type FriendsTestDatabase,
  type FriendsTestStack,
  type TestOwner,
} from "./helpers.js";

vi.setConfig({ testTimeout: 30_000, hookTimeout: 30_000 });

let testDatabase: FriendsTestDatabase;

beforeAll(async () => {
  testDatabase = await createFriendsTestDatabase();
});

afterAll(async () => {
  await testDatabase.close();
});

beforeEach(async () => {
  await resetFriendsDatabase(testDatabase.db);
});

function friendshipOf(responseBody: unknown): Record<string, unknown> {
  return asRecord(asRecord(responseBody)["friendship"]);
}

function sideConsent(
  friendship: Record<string, unknown>,
  accountId: string,
): unknown {
  return friendship["accountAId"] === accountId
    ? friendship["accountAConsentStatus"]
    : friendship["accountBConsentStatus"];
}

async function friendshipRows(stack: FriendsTestStack) {
  return stack.db.select().from(friendships);
}

describe("C-019 friends list and exact-email invitation (FEAT-002, EVT-002)", () => {
  it("resolves an exact email to a holding account, creates pending consent, emits EVT-002, and notifies the invited owner", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, {
      email: "maya.lin@example.test",
      displayName: "Maya Lin",
    });
    const jonas = await createOwner(stack, {
      email: "Jonas.Park@example.test",
      displayName: "Jonas Park",
    });
    const observer = await createOwner(stack, { displayName: "Observer Owner" });

    const response = await inviteViaApi(
      stack,
      maya,
      "  jonas.park@example.test  ",
      "corr-invite-exact",
    );
    expect(response.status).toBe(201);
    expect(Object.keys(asRecord(response.body)).sort()).toEqual([
      "direction",
      "friendship",
      "otherAccount",
    ]);
    expect(asRecord(response.body)["direction"]).toBe("sent");
    expect(asRecord(response.body)["otherAccount"]).toEqual({
      id: jonas.account.id,
      displayName: "Jonas Park",
    });
    expect(response.text).not.toContain("maya.lin@example.test");
    expect(response.text).not.toContain("Jonas.Park@example.test");

    const friendship = friendshipOf(response.body);
    expect(friendship["status"]).toBe("pending");
    expect(friendship["accountAId"]).toBe(
      [maya.account.id, jonas.account.id].sort()[0],
    );
    expect(friendship["accountBId"]).toBe(
      [maya.account.id, jonas.account.id].sort()[1],
    );
    expect(sideConsent(friendship, maya.account.id)).toBe("consented");
    expect(sideConsent(friendship, jonas.account.id)).toBe("pending");
    expect(friendship).not.toHaveProperty("blockedByAccountId");
    expect(await friendshipRows(stack)).toHaveLength(1);

    const inviteNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, jonas.account.id));
    expect(inviteNotifications).toHaveLength(1);
    expect(inviteNotifications[0]).toMatchObject({
      accountId: jonas.account.id,
      kind: "friendInvitation",
      friendshipId: friendship["id"],
      readAt: null,
    });
    expect(inviteNotifications[0]?.summary).not.toContain("Maya");
    expect(inviteNotifications[0]?.summary).not.toContain("maya.lin@example.test");

    const invitedEvent = stack.analytics.records.find(
      (record) => record.event.event_name === "friendship_invited",
    );
    expect(invitedEvent).toBeDefined();
    expect(invitedEvent?.correlationId).toBe("corr-invite-exact");
    expect(invitedEvent?.event.properties).toEqual({
      friendshipId: friendship["id"],
    });
    expect(invitedEvent?.event.user_id).toBe(maya.account.id);
    const serializedEvent = JSON.stringify(invitedEvent?.event);
    expect(serializedEvent).not.toContain("maya.lin@example.test");
    expect(serializedEvent).not.toContain("Jonas.Park@example.test");
    expect(serializedEvent).not.toContain("Maya Lin");
    expect(serializedEvent).not.toContain("Jonas Park");

    const mayaSent = await apiRequest(stack.app, "GET", "/friendships?view=sent", {
      token: maya.accessToken,
    });
    expect(mayaSent.status).toBe(200);
    const sentItems = asRecord(mayaSent.body)["items"] as Record<string, unknown>[];
    expect(sentItems).toHaveLength(1);
    expect(sentItems[0]).toMatchObject({
      direction: "sent",
      otherAccount: { id: jonas.account.id, displayName: "Jonas Park" },
    });
    expect(sentItems[0]).not.toHaveProperty("email");

    const jonasReceived = await apiRequest(
      stack.app,
      "GET",
      "/friendships?view=received",
      { token: jonas.accessToken },
    );
    expect(jonasReceived.status).toBe(200);
    const receivedItems = asRecord(jonasReceived.body)["items"] as Record<string, unknown>[];
    expect(receivedItems).toHaveLength(1);
    expect(receivedItems[0]).toMatchObject({
      direction: "received",
      otherAccount: { id: maya.account.id, displayName: "Maya Lin" },
    });

    const observerList = await apiRequest(stack.app, "GET", "/friendships", {
      token: observer.accessToken,
    });
    expect(observerList.status).toBe(200);
    expect(asRecord(observerList.body)["items"]).toEqual([]);

    expect(await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id)).toBe(
      false,
    );
    const serializedLogs = stack.logs.raw.join("");
    expect(serializedLogs).not.toContain("maya.lin@example.test");
    expect(serializedLogs).not.toContain("Jonas.Park@example.test");
    expect(serializedLogs).not.toContain("Maya Lin");
    expect(serializedLogs).not.toContain("Jonas Park");
  });

  it("returns 404 for unknown or inactive exact emails without creating friendship, notification, or event", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const inactive = await createOwner(stack, {
      email: "inactive@example.test",
      status: "deactivated",
    });

    for (const email of ["nobody@example.test", inactive.account.email]) {
      const response = await inviteViaApi(stack, maya, email);
      expect(response.status).toBe(404);
      expect(asRecord(response.body)["code"]).toBe("invite_email_not_found");
    }

    expect(await friendshipRows(stack)).toHaveLength(0);
    expect(await stack.db.select().from(notifications)).toHaveLength(0);
    expect(stack.analytics.records).toHaveLength(0);
  });

  it("rejects self, malformed, unknown-field, unauthenticated, and invalid-list requests", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });

    const self = await inviteViaApi(stack, maya, "MAYA@example.test");
    expect(self.status).toBe(422);
    expect(asRecord(self.body)["code"]).toBe("cannot_invite_self");

    const invalidBodies: unknown[] = [
      {},
      { email: "not-an-email" },
      { email: "  " },
      { email: jonas.account.email, extra: true },
      { email: 42 },
    ];
    for (const body of invalidBodies) {
      const response = await apiRequest(stack.app, "POST", "/friendships", {
        token: maya.accessToken,
        body,
      });
      expect(response.status).toBe(400);
      expect(asRecord(response.body)["code"]).toBe("invalid_request");
    }
    const malformed = await apiRequest(stack.app, "POST", "/friendships", {
      token: maya.accessToken,
      rawBody: "{",
    });
    expect(malformed.status).toBe(400);
    const unauthenticated = await inviteViaApi(
      { ...stack, app: stack.app },
      { ...maya, accessToken: "missing-token" },
      jonas.account.email,
    );
    expect(unauthenticated.status).toBe(401);

    for (const path of [
      "/friendships?view=unknown",
      "/friendships?view=all&view=sent",
      "/friendships?extra=1",
    ]) {
      const response = await apiRequest(stack.app, "GET", path, {
        token: maya.accessToken,
      });
      expect(response.status, path).toBe(400);
    }
    expect(
      (await apiRequest(stack.app, "GET", "/friendships")).status,
    ).toBe(401);
    expect(await friendshipRows(stack)).toHaveLength(0);
  });

  it("resends a pending invitation without duplicates, re-dispatches push, and returns active state without duplicate friendship", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    await stack.notificationService.registerDevice(jonas.account.id, {
      platform: "ios",
      pushToken: "push-token-resend-jonas",
    });

    const first = await inviteViaApi(stack, maya, jonas.account.email);
    expect(first.status).toBe(201);
    const friendshipId = friendshipOf(first.body)["id"] as string;
    expect(stack.pushDelivery.messages).toHaveLength(1);
    expect(stack.pushDelivery.messages[0]?.data?.["notificationId"]).toBeTruthy();
    expect(
      await stack.db.select().from(notifications).where(eq(notifications.accountId, jonas.account.id)),
    ).toHaveLength(1);

    stack.clock.advanceSeconds(5);
    const resend = await inviteViaApi(stack, maya, jonas.account.email, "corr-resend");
    expect(resend.status).toBe(200);
    expect(friendshipOf(resend.body)["id"]).toBe(friendshipId);
    expect(await friendshipRows(stack)).toHaveLength(1);
    expect(stack.pushDelivery.messages).toHaveLength(2);
    expect(stack.pushDelivery.messages[1]?.data?.["notificationId"]).toBe(
      stack.pushDelivery.messages[0]?.data?.["notificationId"],
    );
    expect(
      await stack.db.select().from(notifications).where(eq(notifications.accountId, jonas.account.id)),
    ).toHaveLength(1);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "friendship_invited",
      ),
    ).toHaveLength(1);

    const consent = await respondViaApi(stack, jonas, friendshipId, "consent");
    expect(consent.status).toBe(200);
    expect(friendshipOf(consent.body)["status"]).toBe("active");

    stack.clock.advanceSeconds(5);
    const activeInvite = await inviteViaApi(stack, maya, jonas.account.email);
    expect(activeInvite.status).toBe(200);
    expect(friendshipOf(activeInvite.body)["status"]).toBe("active");
    expect(activeInvite.text).not.toContain("Jonas");
    expect(await friendshipRows(stack)).toHaveLength(1);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "friendship_invited",
      ),
    ).toHaveLength(1);
    expect(stack.pushDelivery.messages).toHaveLength(2);
  });

  it("rolls back the friendship write when the in-transaction notification write fails", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const spy = vi
      .spyOn(stack.notificationService, "writeNotification")
      .mockRejectedValueOnce(new Error("notification write failed"));

    try {
      const response = await inviteViaApi(stack, maya, jonas.account.email);
      expect(response.status).toBe(500);
    } finally {
      spy.mockRestore();
    }

    expect(await friendshipRows(stack)).toHaveLength(0);
    expect(await stack.db.select().from(notifications)).toHaveLength(0);
    expect(stack.analytics.records).toHaveLength(0);
  });
});

describe("C-020 friendship consent responses (FEAT-002, EVT-003)", () => {
  it("records only the acting owner decision, activates on mutual consent, emits EVT-003 once, and notifies the other owner", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const outsider = await createOwner(stack, { email: "outsider@example.test" });

    const invited = await inviteViaApi(stack, maya, jonas.account.email);
    expect(invited.status).toBe(201);
    const invitedFriendship = friendshipOf(invited.body);
    const friendshipId = invitedFriendship["id"] as string;
    expect(sideConsent(invitedFriendship, maya.account.id)).toBe("consented");
    expect(sideConsent(invitedFriendship, jonas.account.id)).toBe("pending");

    const outsiderConsent = await respondViaApi(stack, outsider, friendshipId, "consent");
    expect(outsiderConsent.status).toBe(404);
    expect(outsiderConsent.body).toMatchObject({ code: "friendship_not_found" });
    const [beforeConsent] = await friendshipRows(stack);
    expect(beforeConsent?.status).toBe("pending");
    expect(beforeConsent?.accountAConsentStatus).toBe(
      beforeConsent?.accountAId === maya.account.id ? "consented" : "pending",
    );
    expect(beforeConsent?.accountBConsentStatus).toBe(
      beforeConsent?.accountBId === maya.account.id ? "consented" : "pending",
    );

    const consent = await respondViaApi(
      stack,
      jonas,
      friendshipId,
      "consent",
      "corr-activate-1",
    );
    expect(consent.status).toBe(200);
    const activeFriendship = friendshipOf(consent.body);
    expect(activeFriendship).toMatchObject({
      status: "active",
      accountAConsentStatus: "consented",
      accountBConsentStatus: "consented",
    });

    const activationEvents = stack.analytics.records.filter(
      (record) => record.event.event_name === "friendship_activated",
    );
    expect(activationEvents).toHaveLength(1);
    expect(activationEvents[0]?.correlationId).toBe("corr-activate-1");
    expect(activationEvents[0]?.event.properties).toEqual({ friendshipId });
    expect(activationEvents[0]?.event.user_id).toBe(jonas.account.id);
    expect(JSON.stringify(activationEvents[0]?.event)).not.toContain("maya@example.test");

    const mayaNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, maya.account.id));
    expect(mayaNotifications).toHaveLength(1);
    expect(mayaNotifications[0]).toMatchObject({
      accountId: maya.account.id,
      kind: "friendInvitation",
      friendshipId,
    });

    const repeatByJonas = await respondViaApi(stack, jonas, friendshipId, "consent");
    expect(repeatByJonas.status).toBe(200);
    const repeatByMaya = await respondViaApi(stack, maya, friendshipId, "consent");
    expect(repeatByMaya.status).toBe(200);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "friendship_activated",
      ),
    ).toHaveLength(1);
    expect(
      await stack.db.select().from(notifications).where(eq(notifications.accountId, maya.account.id)),
    ).toHaveLength(1);
    expect(await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id)).toBe(
      true,
    );
  });

  it("decline closes a pending invitation, blocks later consent, and re-invite reopens the same record", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });

    const invited = await inviteViaApi(stack, maya, jonas.account.email);
    const friendshipId = friendshipOf(invited.body)["id"] as string;

    const declined = await respondViaApi(stack, jonas, friendshipId, "decline");
    expect(declined.status).toBe(200);
    const declinedFriendship = friendshipOf(declined.body);
    expect(declinedFriendship["status"]).toBe("withdrawn");
    expect(sideConsent(declinedFriendship, jonas.account.id)).toBe("declined");
    expect(sideConsent(declinedFriendship, maya.account.id)).toBe("consented");

    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);
    expect((await respondViaApi(stack, jonas, friendshipId, "consent")).status).toBe(409);
    expect((await respondViaApi(stack, maya, friendshipId, "consent")).status).toBe(409);

    const notificationsBeforeReinvite = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, maya.account.id));
    expect(notificationsBeforeReinvite).toHaveLength(1);
    expect(notificationsBeforeReinvite[0]?.kind).toBe("friendInvitation");
    expect(notificationsBeforeReinvite[0]?.summary).toContain("declined");

    stack.clock.advanceSeconds(5);
    const reinvited = await inviteViaApi(stack, maya, jonas.account.email, "corr-reinvite");
    expect(reinvited.status).toBe(200);
    expect(friendshipOf(reinvited.body)["id"]).toBe(friendshipId);
    expect(friendshipOf(reinvited.body)["status"]).toBe("pending");
    expect(sideConsent(friendshipOf(reinvited.body), maya.account.id)).toBe("consented");
    expect(sideConsent(friendshipOf(reinvited.body), jonas.account.id)).toBe("pending");
    expect(await friendshipRows(stack)).toHaveLength(1);
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "friendship_invited",
      ),
    ).toHaveLength(2);

    const activated = await respondViaApi(stack, jonas, friendshipId, "consent");
    expect(activated.status).toBe(200);
    expect(friendshipOf(activated.body)["status"]).toBe("active");
    expect(
      stack.analytics.records.filter(
        (record) => record.event.event_name === "friendship_activated",
      ),
    ).toHaveLength(1);
  });

  it("withdraws only the acting owner consent, stops eligibility, and requires re-invitation and fresh consent", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);
    expect(await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id)).toBe(
      true,
    );

    stack.clock.advanceSeconds(5);
    const withdrawn = await respondViaApi(stack, maya, friendshipId, "withdraw");
    expect(withdrawn.status).toBe(200);
    const withdrawnFriendship = friendshipOf(withdrawn.body);
    expect(withdrawnFriendship["status"]).toBe("withdrawn");
    expect(sideConsent(withdrawnFriendship, maya.account.id)).toBe("withdrawn");
    expect(sideConsent(withdrawnFriendship, jonas.account.id)).toBe("consented");
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);

    const jonasNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, jonas.account.id));
    expect(
      jonasNotifications.some(
        (notification) =>
          notification.kind === "safety" &&
          notification.friendshipId === friendshipId,
      ),
    ).toBe(true);

    expect((await respondViaApi(stack, maya, friendshipId, "consent")).status).toBe(409);
    expect((await respondViaApi(stack, jonas, friendshipId, "consent")).status).toBe(409);

    stack.clock.advanceSeconds(5);
    const reinvited = await inviteViaApi(stack, maya, jonas.account.email);
    expect(reinvited.status).toBe(200);
    expect(friendshipOf(reinvited.body)["status"]).toBe("pending");
    expect((await respondViaApi(stack, jonas, friendshipId, "consent")).status).toBe(200);
    expect(await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id)).toBe(
      true,
    );
  });

  it("enforces consent state transitions and input validation with no partial changes", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);

    const declinedActive = await respondViaApi(stack, jonas, friendshipId, "decline");
    expect(declinedActive.status).toBe(409);
    const unknown = await respondViaApi(stack, maya, "missing-friendship", "consent");
    expect(unknown.status).toBe(404);
    expect((await respondViaApi(stack, maya, friendshipId, "withdraw")).status).toBe(200);
    expect((await respondViaApi(stack, maya, friendshipId, "withdraw")).status).toBe(409);

    const unclear = await inviteViaApi(stack, maya, "someone@example.test");
    expect(unclear.status).toBe(404);

    const invalidBodies: unknown[] = [
      {},
      { decision: "accept" },
      { decision: "consent", extra: true },
    ];
    for (const body of invalidBodies) {
      const response = await apiRequest(
        stack.app,
        "POST",
        `/friendships/${friendshipId}/consent`,
        { token: jonas.accessToken, body },
      );
      expect(response.status).toBe(400);
    }
    const unauthenticated = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/consent`,
      { body: { decision: "consent" } },
    );
    expect(unauthenticated.status).toBe(401);
    const malformed = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/consent`,
      { token: jonas.accessToken, rawBody: "[]" },
    );
    expect(malformed.status).toBe(400);
  });
});

describe("C-021 cancellation and removal (FEAT-002)", () => {
  it("cancels a pending sent invitation so the invited owner cannot activate it", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });

    const invited = await inviteViaApi(stack, maya, jonas.account.email);
    const friendshipId = friendshipOf(invited.body)["id"] as string;

    const cancelled = await apiRequest(stack.app, "DELETE", `/friendships/${friendshipId}`, {
      token: maya.accessToken,
      correlationId: "corr-cancel",
    });
    expect(cancelled.status).toBe(200);
    const cancelledFriendship = friendshipOf(cancelled.body);
    expect(cancelledFriendship["status"]).toBe("withdrawn");
    expect(sideConsent(cancelledFriendship, maya.account.id)).toBe("withdrawn");
    expect(sideConsent(cancelledFriendship, jonas.account.id)).toBe("pending");

    expect((await respondViaApi(stack, jonas, friendshipId, "consent")).status).toBe(409);
    expect(await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id)).toBe(
      false,
    );

    const jonasReceived = await apiRequest(
      stack.app,
      "GET",
      "/friendships?view=received",
      { token: jonas.accessToken },
    );
    expect(asRecord(jonasReceived.body)["items"]).toEqual([]);
    const jonasAll = await apiRequest(stack.app, "GET", "/friendships", {
      token: jonas.accessToken,
    });
    const allItems = asRecord(jonasAll.body)["items"] as Record<string, unknown>[];
    expect(allItems).toHaveLength(1);
    expect(asRecord(allItems[0]?.["friendship"])["status"]).toBe("withdrawn");

    const jonasNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, jonas.account.id));
    expect(jonasNotifications).toHaveLength(2);
    expect(
      jonasNotifications.some((notification) => notification.kind === "friendInvitation" && notification.summary.includes("withdrawn")),
    ).toBe(true);

    const repeated = await apiRequest(stack.app, "DELETE", `/friendships/${friendshipId}`, {
      token: maya.accessToken,
    });
    expect(repeated.status).toBe(200);
    expect(
      await stack.db.select().from(notifications).where(eq(notifications.accountId, jonas.account.id)),
    ).toHaveLength(2);
  });

  it("removes an active friend, changes only acting consent, and refuses contact", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const outsider = await createOwner(stack, { email: "outsider@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);

    const foreignDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
      { token: outsider.accessToken },
    );
    expect(foreignDelete.status).toBe(404);
    expect((await friendshipRows(stack))[0]?.status).toBe("active");

    stack.clock.advanceSeconds(5);
    const removed = await apiRequest(stack.app, "DELETE", `/friendships/${friendshipId}`, {
      token: jonas.accessToken,
    });
    expect(removed.status).toBe(200);
    const removedFriendship = friendshipOf(removed.body);
    expect(removedFriendship["status"]).toBe("withdrawn");
    expect(sideConsent(removedFriendship, jonas.account.id)).toBe("withdrawn");
    expect(sideConsent(removedFriendship, maya.account.id)).toBe("consented");
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);

    const mayaNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, maya.account.id));
    expect(
      mayaNotifications.some(
        (notification) =>
          notification.kind === "safety" &&
          notification.friendshipId === friendshipId &&
          notification.summary.includes("ended"),
      ),
    ).toBe(true);

    const unknown = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${randomMissingId()}`,
      { token: maya.accessToken },
    );
    expect(unknown.status).toBe(404);
    const unauthenticated = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
    );
    expect(unauthenticated.status).toBe(401);
  });

  it("prevents the blocked owner from clearing another owner block by deleting the friendship", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);

    const blocked = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken },
    );
    expect(blocked.status).toBe(200);

    const blockedOwnerDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
      { token: jonas.accessToken },
    );
    expect(blockedOwnerDelete.status).toBe(404);
    const [stillBlocked] = await friendshipRows(stack);
    expect(stillBlocked).toMatchObject({
      status: "blocked",
      blockedByAccountId: maya.account.id,
    });

    const blockerDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
      { token: maya.accessToken },
    );
    expect(blockerDelete.status).toBe(200);
    const blockerFriendship = friendshipOf(blockerDelete.body);
    expect(blockerFriendship["status"]).toBe("withdrawn");
    expect(blockerFriendship).not.toHaveProperty("blockedByAccountId");
  });
});

describe("C-022 block and unblock (FEAT-002, FEAT-011)", () => {
  it("blocks contact immediately, exposes blocked view only to the blocker, and is idempotent", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const observer = await createOwner(stack, { email: "observer@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);

    stack.clock.advanceSeconds(5);
    const blocked = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken, correlationId: "corr-block" },
    );
    expect(blocked.status).toBe(200);
    const blockedFriendship = friendshipOf(blocked.body);
    expect(blockedFriendship).toMatchObject({
      status: "blocked",
      blockedByAccountId: maya.account.id,
      accountAConsentStatus: "consented",
      accountBConsentStatus: "consented",
    });
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);
    expect((await respondViaApi(stack, jonas, friendshipId, "consent")).status).toBe(409);

    const mayaBlocked = await apiRequest(stack.app, "GET", "/friendships?view=blocked", {
      token: maya.accessToken,
    });
    const mayaBlockedItems = asRecord(mayaBlocked.body)["items"] as Record<string, unknown>[];
    expect(mayaBlockedItems).toHaveLength(1);
    expect(asRecord(mayaBlockedItems[0]?.["friendship"])["id"]).toBe(friendshipId);
    expect(mayaBlockedItems[0]?.["direction"]).toBe("sent");
    expect(mayaBlockedItems[0]?.["otherAccount"]).toMatchObject({
      id: jonas.account.id,
    });

    const jonasBlocked = await apiRequest(stack.app, "GET", "/friendships?view=blocked", {
      token: jonas.accessToken,
    });
    expect(asRecord(jonasBlocked.body)["items"]).toEqual([]);
    const observerBlocked = await apiRequest(stack.app, "GET", "/friendships?view=blocked", {
      token: observer.accessToken,
    });
    expect(asRecord(observerBlocked.body)["items"]).toEqual([]);

    const mayaNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, maya.account.id));
    expect(
      mayaNotifications.some(
        (notification) =>
          notification.kind === "safety" &&
          notification.friendshipId === friendshipId &&
          notification.summary.includes("blocked"),
      ),
    ).toBe(true);

    const notificationCountBeforeRepeat = mayaNotifications.length;
    const repeated = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken },
    );
    expect(repeated.status).toBe(200);
    expect(
      await stack.db.select().from(notifications).where(eq(notifications.accountId, maya.account.id)),
    ).toHaveLength(notificationCountBeforeRepeat);

    const otherBlock = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: jonas.accessToken },
    );
    expect(otherBlock.status).toBe(200);
    expect((await friendshipRows(stack))[0]?.blockedByAccountId).toBe(maya.account.id);

    const foreignBlock = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: observer.accessToken },
    );
    expect(foreignBlock.status).toBe(404);
    const unknownBlock = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${randomMissingId()}/block`,
      { token: maya.accessToken },
    );
    expect(unknownBlock.status).toBe(404);
    expect(
      (
        await apiRequest(stack.app, "POST", `/friendships/${friendshipId}/block`, {})
      ).status,
    ).toBe(401);
  });

  it("requires the blocker to unblock, resets both consents to pending, and requires fresh mutual consent", async () => {
    const stack = createFriendsTestStack({ db: testDatabase.db });
    const maya = await createOwner(stack, { email: "maya@example.test" });
    const jonas = await createOwner(stack, { email: "jonas@example.test" });
    const observer = await createOwner(stack, { email: "observer@example.test" });
    const friendshipId = await makeActiveFriends(stack, maya, jonas);

    const blocked = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken },
    );
    expect(blocked.status).toBe(200);

    const blockedOwnerUnblock = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: jonas.accessToken },
    );
    expect(blockedOwnerUnblock.status).toBe(409);
    expect(asRecord(blockedOwnerUnblock.body)["code"]).toBe("unblock_not_allowed");
    const foreignUnblock = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: observer.accessToken },
    );
    expect(foreignUnblock.status).toBe(404);
    expect((await friendshipRows(stack))[0]?.status).toBe("blocked");

    stack.clock.advanceSeconds(5);
    const unblocked = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken },
    );
    expect(unblocked.status).toBe(200);
    const unblockedFriendship = friendshipOf(unblocked.body);
    expect(unblockedFriendship).toMatchObject({
      status: "pending",
      accountAConsentStatus: "pending",
      accountBConsentStatus: "pending",
    });
    expect(unblockedFriendship).not.toHaveProperty("blockedByAccountId");
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);

    const mayaNotifications = await stack.db
      .select()
      .from(notifications)
      .where(eq(notifications.accountId, maya.account.id));
    expect(
      mayaNotifications.some(
        (notification) =>
          notification.kind === "safety" &&
          notification.summary.includes("unblocked"),
      ),
    ).toBe(true);

    const notBlocked = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: maya.accessToken },
    );
    expect(notBlocked.status).toBe(409);
    expect(asRecord(notBlocked.body)["code"]).toBe("not_blocked");

    const mayaConsent = await respondViaApi(stack, maya, friendshipId, "consent");
    expect(mayaConsent.status).toBe(200);
    expect(friendshipOf(mayaConsent.body)["status"]).toBe("pending");
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(false);

    const jonasConsent = await respondViaApi(stack, jonas, friendshipId, "consent");
    expect(jonasConsent.status).toBe(200);
    expect(friendshipOf(jonasConsent.body)["status"]).toBe("active");
    expect(
      await stack.friendsService.isAgentContactEligible(maya.account.id, jonas.account.id),
    ).toBe(true);
  });
});

function randomMissingId(): string {
  return `missing-${Date.now()}-${Math.random().toString(16).slice(2)}`;
}
