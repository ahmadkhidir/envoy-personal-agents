import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import { ErrorResponseSchema } from "../../src/contracts/error.js";
import {
  legalDocuments,
  personalAgents,
  privacyRequests,
} from "../../src/db/schema.js";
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

describe("Phase 1 app contract conformance", () => {
  it("serves C-055 health without auth and enforces correlation id on every contract group", async () => {
    const stack = newStack();

    const health = await apiRequest(stack.app, "GET", "/health", {
      correlationId: "app-health-corr",
    });
    expect(health.status).toBe(200);
    expect(health.body).toEqual({ status: "ok" });

    const healthz = await apiRequest(stack.app, "GET", "/healthz");
    expect(healthz.status).toBe(200);
    expect(healthz.body).toEqual({ status: "ok" });

    const missing = await apiRequest(stack.app, "GET", "/legal-documents", {
      correlationId: "",
    });
    expect(missing.status).toBe(400);
    expectErrorEnvelope(missing.body, "invalid_correlation_id");
    expect(missing.body).not.toHaveProperty("correlationId");
  });

  it("C-002–C-006 auth provider route group validates requests, shapes, and session lifecycle", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, {
      email: "auth-conformance@example.test",
      displayName: "Auth Owner",
    });
    expect(owner.token).toMatch(/^envoy_at_/);
    expect(owner.identity.identity.email).toBe(owner.email);

    // Request validation rejects unknown/missing fields with the contract Error.
    const invalidSignUp = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: { identityAssertion: "unused", extra: "field" },
    });
    expect(invalidSignUp.status).toBe(400);
    expectErrorEnvelope(invalidSignUp.body, "invalid_request");
    expect(String(asRecord(invalidSignUp.body)["correlationId"])).toMatch(/^corr-/);

    const invalidSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: { identityAssertion: "unused", deviceLabel: "Phone" },
    });
    expect(invalidSignIn.status).toBe(400);
    expectErrorEnvelope(invalidSignIn.body, "invalid_request");

    const invalidContinuation = await apiRequest(
      stack.app,
      "POST",
      "/auth/sign-in/continuation",
      { body: {} },
    );
    expect(invalidContinuation.status).toBe(400);
    expectErrorEnvelope(invalidContinuation.body, "invalid_request");

    const invalidRecovery = await apiRequest(
      stack.app,
      "POST",
      "/auth/recovery/complete",
      { body: {} },
    );
    expect(invalidRecovery.status).toBe(401);
    expectErrorEnvelope(invalidRecovery.body, "invalid_identity_assertion");

    const invalidSignInAssertion = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: "unknown-assertion",
        deviceLabel: "Phone",
        platform: "ios",
      },
    });
    expect(invalidSignInAssertion.status).toBe(401);
    expectErrorEnvelope(invalidSignInAssertion.body, "invalid_identity_assertion");

    const rotated = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: owner.refreshToken },
    });
    expect(rotated.status).toBe(200);
    const rotatedBody = asRecord(rotated.body);
    expect(typeof rotatedBody["accessToken"]).toBe("string");
    expect(typeof rotatedBody["refreshToken"]).toBe("string");
    expect(typeof rotatedBody["expiresAt"]).toBe("string");
    expect(asRecord(rotatedBody["session"])["id"]).toBe(owner.sessionId);

    const rotatedToken = rotatedBody["accessToken"] as string;
    const signedOut = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: rotatedToken,
    });
    expect(signedOut.status).toBe(204);
    const afterSignOut = await apiRequest(stack.app, "GET", "/account", {
      token: rotatedToken,
    });
    expect(afterSignOut.status).toBe(401);
    expectErrorEnvelope(afterSignOut.body, "unauthorized");
  });

  it("C-007–C-010 exposes legal, onboarding, and personal-agent gates with owner-scoped auth", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);

    const documents = await apiRequest(stack.app, "GET", "/legal-documents");
    expect(documents.status).toBe(200);
    const documentItems = asRecord(documents.body)["items"] as Record<string, unknown>[];
    expect(documentItems).toHaveLength(3);
    expect(documentItems.map((item) => item["documentType"]).sort()).toEqual([
      "aiDisclosure",
      "privacy",
      "terms",
    ]);
    expect(documentItems.every((item) => typeof item["bodyText"] === "string")).toBe(true);

    const badQuery = await apiRequest(stack.app, "GET", "/legal-documents?documentType=cookies");
    expect(badQuery.status).toBe(400);
    expectErrorEnvelope(badQuery.body, "invalid_request");

    const statuses = await apiRequest(stack.app, "GET", "/account/legal-acceptances", {
      token: owner.token,
    });
    expect(statuses.status).toBe(200);
    const statusItems = asRecord(statuses.body)["items"] as Record<string, unknown>[];
    expect(statusItems).toHaveLength(3);
    expect(statusItems.every((item) => item["requiresAcceptance"] === false)).toBe(true);
    expect(statusItems.every((item) => typeof asRecord(item["currentDocument"])["id"] === "string")).toBe(
      true,
    );

    const onboarding = await apiRequest(stack.app, "GET", "/account/onboarding", {
      token: owner.token,
    });
    expect(onboarding.status).toBe(200);
    const stepItems = asRecord(onboarding.body)["steps"] as Record<string, unknown>[];
    expect(stepItems).toHaveLength(5);

    const completed = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.token,
    });
    expect(completed.status).toBe(200);
    const completedBody = asRecord(completed.body);
    expect(completedBody["id"]).toBe(owner.accountId);
    expect(typeof completedBody["onboardingCompletedAt"]).toBe("string");
    expect(completedBody).not.toHaveProperty("externalSubjectId");

    const agent = await apiRequest(stack.app, "GET", "/account/personal-agent", {
      token: owner.token,
    });
    expect(agent.status).toBe(200);
    expect(agent.body).toMatchObject({
      id: owner.personalAgentId,
      accountId: owner.accountId,
      status: "active",
    });

    const reprovision = await apiRequest(stack.app, "POST", "/account/personal-agent", {
      token: owner.token,
    });
    expect(reprovision.status).toBe(200);
    expect(asRecord(reprovision.body)["id"]).toBe(owner.personalAgentId);

    // Legal gate: a newly effective legal version refuses onboarding and agent
    // provisioning with the frozen 403 Error response.
    const now = stack.clock.now();
    await database.db.insert(legalDocuments).values({
      id: "legal_document_privacy_v2_app",
      documentType: "privacy",
      version: "v2",
      title: "Privacy v2",
      bodyText: "Synthetic updated privacy text.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });
    const legalBlockedOnboarding = await apiRequest(
      stack.app,
      "POST",
      "/account/onboarding",
      { token: owner.token },
    );
    expect(legalBlockedOnboarding.status).toBe(403);
    expectErrorEnvelope(legalBlockedOnboarding.body, "legal_gate_required");
    const legalBlockedAgent = await apiRequest(
      stack.app,
      "POST",
      "/account/personal-agent",
      { token: owner.token },
    );
    expect(legalBlockedAgent.status).toBe(403);
    expectErrorEnvelope(legalBlockedAgent.body, "legal_gate_required");

    await database.db
      .delete(legalDocuments)
      .where(eq(legalDocuments.id, "legal_document_privacy_v2_app"));
    await database.db
      .update(personalAgents)
      .set({ status: "paused" })
      .where(eq(personalAgents.accountId, owner.accountId));
    const pausedAgent = await apiRequest(stack.app, "POST", "/account/onboarding", {
      token: owner.token,
    });
    expect(pausedAgent.status).toBe(403);
    expectErrorEnvelope(pausedAgent.body, "agent_unavailable");

    const acceptance = await apiRequest(stack.app, "POST", "/account/legal-acceptances", {
      token: owner.token,
      body: { documentType: "terms", documentVersion: "not-current" },
    });
    expect(acceptance.status).toBe(409);
    expectErrorEnvelope(acceptance.body, "document_version_conflict");
  });

  it("C-011–C-018 self-service, privacy, and profile enforce validation and owner scoping", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "self-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "self-b@example.test" });

    const account = await apiRequest(stack.app, "GET", "/account", {
      token: ownerA.token,
    });
    expect(account.status).toBe(200);
    expect(account.body).toMatchObject({
      id: ownerA.accountId,
      email: ownerA.email,
      displayName: ownerA.displayName,
      mfaEnabled: false,
      status: "active",
      locale: "en-US",
    });
    expect(account.body).not.toHaveProperty("externalSubjectId");

    const updated = await apiRequest(stack.app, "PATCH", "/account", {
      token: ownerA.token,
      body: { displayName: "Updated Owner" },
    });
    expect(updated.status).toBe(200);
    expect(asRecord(updated.body)["displayName"]).toBe("Updated Owner");

    const invalidAccountUpdate = await apiRequest(stack.app, "PATCH", "/account", {
      token: ownerA.token,
      body: { displayName: "Updated Owner", unknown: true },
    });
    expect(invalidAccountUpdate.status).toBe(400);
    expectErrorEnvelope(invalidAccountUpdate.body, "invalid_request");

    const profileGet = await apiRequest(stack.app, "GET", "/account/profile", {
      token: ownerA.token,
    });
    expect(profileGet.status).toBe(200);
    const profileSaved = await apiRequest(stack.app, "PUT", "/account/profile", {
      token: ownerA.token,
      body: {
        availabilityText: "Evenings",
        preferencesText: "Brief replies",
        boundariesText: "No purchases",
      },
    });
    expect(profileSaved.status).toBe(200);
    expect(profileSaved.body).toMatchObject({
      accountId: ownerA.accountId,
      availabilityText: "Evenings",
      preferencesText: "Brief replies",
      boundariesText: "No purchases",
    });

    const ownerBSessions = await apiRequest(stack.app, "GET", "/account/sessions", {
      token: ownerB.token,
    });
    expect(ownerBSessions.status).toBe(200);
    const ownerBSessionItems = asRecord(ownerBSessions.body)["items"] as Record<string, unknown>[];
    expect(ownerBSessionItems.map((item) => item["id"])).toEqual([ownerB.sessionId]);

    const foreignRevoke = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${ownerA.sessionId}`,
      { token: ownerB.token },
    );
    expect(foreignRevoke.status).toBe(404);
    expectErrorEnvelope(foreignRevoke.body, "session_not_found");

    const secondSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: ownerA.identity.assertion,
        deviceLabel: "Second device",
        platform: "android",
      },
    });
    expect(secondSignIn.status).toBe(200);
    const secondSignInBody = asRecord(secondSignIn.body);
    expect(secondSignInBody["status"]).toBe("signedIn");
    const secondSession = asRecord(secondSignInBody["session"]);
    const secondSessionId = secondSession["id"] as string;
    expect(secondSessionId).not.toBe(ownerA.sessionId);

    const ownerASessions = await apiRequest(stack.app, "GET", "/account/sessions", {
      token: ownerA.token,
    });
    expect(ownerASessions.status).toBe(200);
    expect(
      (asRecord(ownerASessions.body)["items"] as Record<string, unknown>[]).map(
        (item) => item["id"],
      ),
    ).toEqual(expect.arrayContaining([ownerA.sessionId, secondSessionId]));

    const revokedOwnSession = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${secondSessionId}`,
      { token: ownerA.token },
    );
    expect(revokedOwnSession.status).toBe(200);
    expect(revokedOwnSession.body).toMatchObject({
      id: secondSessionId,
      status: "revoked",
    });
    expect(typeof asRecord(revokedOwnSession.body)["revokedAt"]).toBe("string");

    const invalidEmailChange = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: ownerA.token,
      body: { email: "not-an-email" },
    });
    expect(invalidEmailChange.status).toBe(400);
    expectErrorEnvelope(invalidEmailChange.body, "invalid_request");

    const startedEmailChange = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: ownerA.token,
      body: { email: "self-a-new@example.test" },
    });
    expect(startedEmailChange.status).toBe(200);
    expect(asRecord(startedEmailChange.body)["pendingEmail"]).toBe("self-a-new@example.test");
    expect(stack.emailDelivery.emailChangeMessages).toHaveLength(1);
    expect(stack.emailDelivery.emailChangeMessages[0]?.to).toBe("self-a-new@example.test");

    const verifiedEmailChange = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: ownerA.token,
      body: {
        verificationCode: stack.emailDelivery.emailChangeMessages[0]?.code,
      },
    });
    expect(verifiedEmailChange.status).toBe(200);
    expect(asRecord(verifiedEmailChange.body)["email"]).toBe("self-a-new@example.test");
    expect(asRecord(verifiedEmailChange.body)).not.toHaveProperty("pendingEmail");
    expect(stack.authAccountManager.emailCalls).toHaveLength(1);

    const resentEmailChange = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: ownerA.token,
      body: { email: "self-a-final@example.test" },
    });
    expect(resentEmailChange.status).toBe(200);
    const cancelledEmailChange = await apiRequest(
      stack.app,
      "DELETE",
      "/account/email-change",
      { token: ownerA.token },
    );
    expect(cancelledEmailChange.status).toBe(200);
    expect(asRecord(cancelledEmailChange.body)["email"]).toBe("self-a-new@example.test");
    expect(asRecord(cancelledEmailChange.body)).not.toHaveProperty("pendingEmail");

    const createdRequest = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: ownerA.token,
      body: { requestType: "export" },
    });
    expect(createdRequest.status).toBe(201);
    const createdBody = asRecord(createdRequest.body);
    expect(createdBody).toMatchObject({
      accountId: ownerA.accountId,
      requestType: "export",
      status: "open",
    });
    expect(createdBody).not.toHaveProperty("completedAt");
    const requestId = createdBody["id"] as string;

    const duplicateRequest = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: ownerA.token,
      body: { requestType: "export" },
    });
    expect(duplicateRequest.status).toBe(200);
    expect(asRecord(duplicateRequest.body)["id"]).toBe(requestId);

    const ownerBRequests = await apiRequest(stack.app, "GET", "/account/privacy-requests", {
      token: ownerB.token,
    });
    expect(ownerBRequests.status).toBe(200);
    expect(asRecord(ownerBRequests.body)["items"]).toEqual([]);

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
      { token: ownerA.token },
    );
    expect(exportResponse.status).toBe(200);
    expect(exportResponse.headers.get("content-type")).toContain("application/json");
    expect(exportResponse.headers.get("content-disposition")).toBe(
      `attachment; filename="envoy-export-${requestId}.json"`,
    );
    const exportBody = asRecord(exportResponse.body);
    expect(asRecord(exportBody["account"])["id"]).toBe(ownerA.accountId);
    expect(typeof exportBody["exportedAt"]).toBe("string");

    const foreignExport = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${requestId}/export`,
      { token: ownerB.token },
    );
    expect(foreignExport.status).toBe(404);
    expectErrorEnvelope(foreignExport.body, "privacy_request_not_found");

    const deactivated = await apiRequest(stack.app, "POST", "/account/deactivation", {
      token: ownerA.token,
    });
    expect(deactivated.status).toBe(200);
    expect(asRecord(deactivated.body)).toMatchObject({
      id: ownerA.accountId,
      status: "deactivated",
    });
    const afterDeactivation = await apiRequest(stack.app, "GET", "/account", {
      token: ownerA.token,
    });
    expect(afterDeactivation.status).toBe(401);
    expectErrorEnvelope(afterDeactivation.body, "unauthorized");

    const ownerToDelete = await signUpOwner(stack, { email: "self-delete@example.test" });
    const deleted = await apiRequest(stack.app, "DELETE", "/account", {
      token: ownerToDelete.token,
    });
    expect(deleted.status).toBe(204);
    const afterDeletion = await apiRequest(stack.app, "GET", "/account", {
      token: ownerToDelete.token,
    });
    expect(afterDeletion.status).toBe(401);
    expectErrorEnvelope(afterDeletion.body, "unauthorized");
  });

  it("C-019–C-024 friendships, consent, blocks, and groups enforce validation and owner scoping", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "friends-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "friends-b@example.test" });
    const ownerC = await signUpOwner(stack, { email: "friends-c@example.test" });

    const invalidInvite = await apiRequest(stack.app, "POST", "/friendships", {
      token: ownerA.token,
      body: { email: ownerB.email, extra: true },
    });
    expect(invalidInvite.status).toBe(400);
    expectErrorEnvelope(invalidInvite.body, "invalid_request");

    const invited = await apiRequest(stack.app, "POST", "/friendships", {
      token: ownerA.token,
      body: { email: ownerB.email },
    });
    expect(invited.status).toBe(201);
    const invitedBody = asRecord(invited.body);
    const friendship = asRecord(invitedBody["friendship"]);
    const friendshipId = friendship["id"] as string;
    expect(friendship["status"]).toBe("pending");
    expect(asRecord(invitedBody["otherAccount"])["id"]).toBe(ownerB.accountId);

    const received = await apiRequest(stack.app, "GET", "/friendships?view=received", {
      token: ownerB.token,
    });
    expect(received.status).toBe(200);
    const receivedItems = asRecord(received.body)["items"] as Record<string, unknown>[];
    expect(receivedItems.map((item) => asRecord(item["friendship"])["id"])).toEqual([
      friendshipId,
    ]);

    const ownerCList = await apiRequest(stack.app, "GET", "/friendships", {
      token: ownerC.token,
    });
    expect(ownerCList.status).toBe(200);
    expect(asRecord(ownerCList.body)["items"]).toEqual([]);

    const foreignConsent = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/consent`,
      { token: ownerC.token, body: { decision: "consent" } },
    );
    expect(foreignConsent.status).toBe(404);
    expectErrorEnvelope(foreignConsent.body, "friendship_not_found");

    const consent = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/consent`,
      { token: ownerB.token, body: { decision: "consent" } },
    );
    expect(consent.status).toBe(200);
    expect(asRecord(asRecord(consent.body)["friendship"])["status"]).toBe("active");

    const foreignBlock = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: ownerC.token },
    );
    expect(foreignBlock.status).toBe(404);
    expectErrorEnvelope(foreignBlock.body, "friendship_not_found");

    const foreignRemove = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
      { token: ownerC.token },
    );
    expect(foreignRemove.status).toBe(404);
    expectErrorEnvelope(foreignRemove.body, "friendship_not_found");

    const unblocked = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: ownerA.token },
    );
    expect(unblocked.status).toBe(409);
    expectErrorEnvelope(unblocked.body, "not_blocked");

    const invalidGroup = await apiRequest(stack.app, "POST", "/friend-groups", {
      token: ownerA.token,
      body: { name: "Close", memberAccountIds: [ownerB.accountId], extra: true },
    });
    expect(invalidGroup.status).toBe(400);
    expectErrorEnvelope(invalidGroup.body, "invalid_request");

    const createdGroup = await apiRequest(stack.app, "POST", "/friend-groups", {
      token: ownerA.token,
      body: { name: "Close", memberAccountIds: [ownerB.accountId] },
    });
    expect(createdGroup.status).toBe(201);
    const groupBody = asRecord(createdGroup.body);
    const groupId = asRecord(groupBody["friendGroup"])["id"] as string;
    expect(groupBody["members"]).toHaveLength(1);

    const foreignRename = await apiRequest(
      stack.app,
      "PATCH",
      `/friend-groups/${groupId}`,
      { token: ownerC.token, body: { name: "Hijack" } },
    );
    expect(foreignRename.status).toBe(404);
    expectErrorEnvelope(foreignRename.body, "friend_group_not_found");

    const foreignDelete = await apiRequest(
      stack.app,
      "DELETE",
      `/friend-groups/${groupId}`,
      { token: ownerC.token },
    );
    expect(foreignDelete.status).toBe(404);
    expectErrorEnvelope(foreignDelete.body, "friend_group_not_found");

    const renamed = await apiRequest(stack.app, "PATCH", `/friend-groups/${groupId}`, {
      token: ownerA.token,
      body: { name: "Inner circle" },
    });
    expect(renamed.status).toBe(200);
    expect(asRecord(asRecord(renamed.body)["friendGroup"])["name"]).toBe("Inner circle");

    const deleted = await apiRequest(stack.app, "DELETE", `/friend-groups/${groupId}`, {
      token: ownerA.token,
    });
    expect(deleted.status).toBe(204);

    const blocked = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: ownerA.token },
    );
    expect(blocked.status).toBe(200);
    expect(asRecord(asRecord(blocked.body)["friendship"])["status"]).toBe("blocked");

    const unblockedAfterBlock = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: ownerA.token },
    );
    expect(unblockedAfterBlock.status).toBe(200);
    expect(asRecord(asRecord(unblockedAfterBlock.body)["friendship"])["status"]).toBe("pending");

    const removed = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}`,
      { token: ownerA.token },
    );
    expect(removed.status).toBe(200);
    expect(asRecord(asRecord(removed.body)["friendship"])["status"]).toBe("withdrawn");
  });

  it("C-050–C-053 notifications and device registration enforce shapes and owner scoping", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "notify-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "notify-b@example.test" });

    const invalidDevice = await apiRequest(stack.app, "POST", "/devices", {
      token: ownerA.token,
      body: { platform: "ios" },
    });
    expect(invalidDevice.status).toBe(400);
    expectErrorEnvelope(invalidDevice.body, "invalid_request");

    const registered = await apiRequest(stack.app, "POST", "/devices", {
      token: ownerA.token,
      body: { platform: "ios", pushToken: "push-token-for-owner-a" },
    });
    expect(registered.status).toBe(201);
    const device = asRecord(registered.body);
    const deviceId = device["id"] as string;
    expect(device).toMatchObject({
      accountId: ownerA.accountId,
      platform: "ios",
      status: "active",
    });
    expect(device).not.toHaveProperty("pushToken");

    const foreignRevoke = await apiRequest(stack.app, "DELETE", `/devices/${deviceId}`, {
      token: ownerB.token,
    });
    expect(foreignRevoke.status).toBe(404);
    expectErrorEnvelope(foreignRevoke.body, "device_not_found");

    const emptyList = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerA.token,
    });
    expect(emptyList.status).toBe(200);
    expect(emptyList.body).toEqual({ items: [], unreadCount: 0 });

    const invalidFilter = await apiRequest(
      stack.app,
      "GET",
      "/notifications?filter=unread&unexpected=1",
      { token: ownerA.token },
    );
    expect(invalidFilter.status).toBe(400);
    expectErrorEnvelope(invalidFilter.body, "invalid_request");

    const written = await stack.services.notificationService.writeNotification({
      accountId: ownerA.accountId,
      sourceEventId: "app-conformance-notification",
      kind: "system",
      summary: "Review your account settings.",
    });
    expect(written.created).toBe(true);
    const notificationId = written.notification.id;

    const ownerAList = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerA.token,
    });
    expect(ownerAList.status).toBe(200);
    const ownerAListBody = asRecord(ownerAList.body);
    expect(ownerAListBody["unreadCount"]).toBe(1);
    expect((ownerAListBody["items"] as Record<string, unknown>[]).map((item) => item["id"])).toEqual([
      notificationId,
    ]);

    const ownerBList = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerB.token,
    });
    expect(ownerBList.status).toBe(200);
    expect(ownerBList.body).toEqual({ items: [], unreadCount: 0 });

    const foreignRead = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notificationId}/read`,
      { token: ownerB.token },
    );
    expect(foreignRead.status).toBe(404);
    expectErrorEnvelope(foreignRead.body, "notification_not_found");

    const markAllForB = await apiRequest(stack.app, "PUT", "/notifications", {
      token: ownerB.token,
    });
    expect(markAllForB.status).toBe(204);
    const stillUnread = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerA.token,
    });
    expect(asRecord(stillUnread.body)["unreadCount"]).toBe(1);

    const read = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notificationId}/read`,
      { token: ownerA.token },
    );
    expect(read.status).toBe(200);
    expect(typeof asRecord(read.body)["readAt"]).toBe("string");

    const markAllForA = await apiRequest(stack.app, "PUT", "/notifications", {
      token: ownerA.token,
    });
    expect(markAllForA.status).toBe(204);
    const afterRead = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerA.token,
    });
    expect(asRecord(afterRead.body)["unreadCount"]).toBe(0);

    const revoked = await apiRequest(stack.app, "DELETE", `/devices/${deviceId}`, {
      token: ownerA.token,
    });
    expect(revoked.status).toBe(204);
  });

  it("C-054 safety reports validate request shape and keep history reporter-scoped", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "safety-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "safety-b@example.test" });
    const ownerC = await signUpOwner(stack, { email: "safety-c@example.test" });

    const invited = await apiRequest(stack.app, "POST", "/friendships", {
      token: ownerA.token,
      body: { email: ownerB.email },
    });
    const friendshipId = asRecord(asRecord(invited.body)["friendship"])["id"] as string;

    const invalidReport = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: ownerA.token,
      body: { reportedFriendshipId: friendshipId, extra: true },
    });
    expect(invalidReport.status).toBe(400);
    expectErrorEnvelope(invalidReport.body, "invalid_request");

    const emptyTarget = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: ownerA.token,
      body: {},
    });
    expect(emptyTarget.status).toBe(422);
    expectErrorEnvelope(emptyTarget.body, "report_target_required");

    const foreignTarget = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: ownerC.token,
      body: { reportedFriendshipId: friendshipId },
    });
    expect(foreignTarget.status).toBe(404);
    expectErrorEnvelope(foreignTarget.body, "report_target_not_found");

    const filed = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: ownerA.token,
      body: {
        reportedFriendshipId: friendshipId,
        reasonCode: "unwantedContact",
        descriptionText: "Repeated unwanted contact.",
      },
    });
    expect(filed.status).toBe(201);
    const filedBody = asRecord(filed.body);
    expect(filedBody).toMatchObject({
      reporterAccountId: ownerA.accountId,
      reportedFriendshipId: friendshipId,
      reasonCode: "unwantedContact",
      status: "open",
    });
    expect(filedBody).not.toHaveProperty("closedAt");

    const ownerAList = await apiRequest(stack.app, "GET", "/safety-reports", {
      token: ownerA.token,
    });
    expect(ownerAList.status).toBe(200);
    expect((asRecord(ownerAList.body)["items"] as Record<string, unknown>[]).map((item) => item["id"])).toEqual(
      [filedBody["id"]],
    );

    for (const token of [ownerB.token, ownerC.token]) {
      const list = await apiRequest(stack.app, "GET", "/safety-reports", { token });
      expect(list.status).toBe(200);
      expect(list.body).toEqual({ items: [] });
    }
  });

  it("maps unexpected domain failures to the contract Error without leaking details or PII in logs", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, {
      email: "log-owner@example.test",
      displayName: "Log Owner",
    });

    await apiRequest(stack.app, "PATCH", "/account", {
      token: owner.token,
      body: {
        displayName: "Updated PII Name",
        newCredential: "SuperSecretCredentialSentinel!",
      },
    });
    await apiRequest(stack.app, "POST", "/devices", {
      token: owner.token,
      body: { platform: "android", pushToken: "PushTokenSentinel-abc123" },
    });
    const report = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: owner.token,
      body: {
        reportedAccountId: owner.accountId,
        descriptionText: "ReportDescriptionSentinel",
      },
    });
    expect(report.status).toBe(201);

    Object.defineProperty(stack.services.privacyService, "listPrivacyRequests", {
      value: async () => {
        throw new Error(
          "database leaked secret=LaunchedTokenSentinel for log-owner@example.test",
        );
      },
    });
    const failed = await apiRequest(stack.app, "GET", "/account/privacy-requests", {
      token: owner.token,
      correlationId: "app-error-corr",
    });
    expect(failed.status).toBe(500);
    expectErrorEnvelope(failed.body, "internal_error", "app-error-corr");
    expect(failed.text).not.toContain("LaunchedTokenSentinel");
    expect(failed.text).not.toContain("log-owner@example.test");

    const serializedLogs = stack.logs.raw.join("");
    for (const sentinel of [
      "log-owner@example.test",
      "Log Owner",
      "Updated PII Name",
      "SuperSecretCredentialSentinel!",
      "PushTokenSentinel-abc123",
      "ReportDescriptionSentinel",
      "LaunchedTokenSentinel",
      owner.token,
      owner.refreshToken,
      owner.identity.assertion,
      "Test phone",
    ]) {
      expect(serializedLogs).not.toContain(sentinel);
    }

    const entries = stack.logs.entries;
    expect(entries.length).toBeGreaterThan(0);
    expect(entries.every((entry) => typeof entry["correlationId"] === "string")).toBe(true);
    expect(
      entries.some(
        (entry) =>
          entry["event"] === "request.completed" && entry["correlationId"] === "app-error-corr",
      ),
    ).toBe(true);
    expect(
      entries.some(
        (entry) =>
          entry["event"] === "request.error" &&
          entry["correlationId"] === "app-error-corr" &&
          entry["code"] === "internal_error",
      ),
    ).toBe(true);
  });
});
