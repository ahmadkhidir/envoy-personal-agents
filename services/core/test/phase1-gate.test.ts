import { randomUUID } from "node:crypto";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { eq } from "drizzle-orm";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

import {
  AnalyticsEventSchema,
  findForbiddenContent,
} from "../src/analytics/index.js";
import { PostgresAuditLogStore } from "../src/audit/index.js";
import {
  DEFAULT_AUTH_SECURITY_POLICY,
} from "../src/accounts/auth/types.js";
import {
  accounts,
  deviceRegistrations,
  legalDocuments,
  notifications,
  ownerProfiles,
  personalAgents,
  policyRules,
  privacyRequests,
} from "../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  createAppTestDatabase,
  createAppTestStack,
  resetAppDatabase,
  signUpOwner,
  type AppTestDatabase,
  type AppTestStack,
} from "./app/helpers.js";
import {
  currentLegalAcceptanceInputs,
  registerTestIdentity,
} from "./accounts/helpers.js";

const REPO_ROOT = fileURLToPath(new URL("../../..", import.meta.url)).replace(/\/$/, "");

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

function eventsOf(stack: AppTestStack, eventName: string) {
  return stack.analytics.records
    .map((record) => record.event)
    .filter((event) => event.event_name === eventName);
}

function expectValidTelemetry(stack: AppTestStack): void {
  for (const record of stack.analytics.records) {
    expect(AnalyticsEventSchema.safeParse(record.event).success).toBe(true);
    expect(findForbiddenContent(record.event)).toEqual([]);
    expect(record.correlationId.length).toBeGreaterThan(0);
  }
}

async function patchMfa(stack: AppTestStack, token: string, enabled: boolean) {
  return apiRequest(stack.app, "PATCH", "/account", {
    token,
    body: { mfaEnabled: enabled },
  });
}

describe("Phase 1 gate: auth, onboarding, and sign-in gates (FEAT-001, FEAT-012, FEAT-014, C-002–C-010)", () => {
  it(
    "completes the verified sign-up → C-002 → onboarding journey with one personal agent, idempotency, and EVT-001/EVT-016",
    async () => {
      const stack = newStack();
      const email = `gate-signup-${randomUUID().slice(0, 8)}@example.test`;
      const identity = registerTestIdentity(stack.verifier, stack.clock, { email });
      const legalAcceptances = await currentLegalAcceptanceInputs(
        stack.services.legalService,
      );
      const signUpBody = {
        identityAssertion: identity.assertion,
        displayName: "Maya Gate",
        locale: "en-US",
        ageConfirmed: true,
        legalAcceptances,
        deviceLabel: "Maya iPhone",
        platform: "ios",
      } as const;

      const signUp = await apiRequest(stack.app, "POST", "/auth/sign-up", {
        body: signUpBody,
        correlationId: "gate-signup-journey",
      });
      expect(signUp.status).toBe(201);
      const signUpResult = asRecord(signUp.body);
      const account = asRecord(signUpResult["account"]);
      const session = asRecord(signUpResult["session"]);
      const agent = asRecord(signUpResult["personalAgent"]);
      expect(account).toMatchObject({
        email,
        displayName: "Maya Gate",
        status: "active",
        locale: "en-US",
      });
      expect(account).not.toHaveProperty("externalSubjectId");
      expect(agent).toMatchObject({
        accountId: account["id"],
        status: "active",
      });
      expect(session).toMatchObject({ status: "active", deviceLabel: "Maya iPhone" });
      expect(signUpResult["accessToken"]).toMatch(/^envoy_at_/);
      expect(signUpResult["refreshToken"]).toMatch(/^envoy_rt_/);
      expect(
        (signUpResult["legalAcceptances"] as Record<string, unknown>[]).map(
          (acceptance) => acceptance["documentType"],
        ),
      ).toEqual(expect.arrayContaining(["terms", "privacy", "aiDisclosure"]));

      const token = signUpResult["accessToken"] as string;
      const onboarding = await apiRequest(stack.app, "GET", "/account/onboarding", {
        token,
      });
      expect(onboarding.status).toBe(200);
      expect(asRecord(onboarding.body)["steps"]).toEqual(
        expect.arrayContaining([
          { step: "ownerProfile", complete: false },
          { step: "agentControls", complete: false },
          { step: "memory", complete: false },
          { step: "friendConnections", complete: false },
          { step: "paymentMethods", complete: false },
        ]),
      );
      const completed = await apiRequest(stack.app, "POST", "/account/onboarding", {
        token,
      });
      expect(completed.status).toBe(200);
      expect(asRecord(completed.body)["status"]).toBe("active");
      expect(typeof asRecord(completed.body)["onboardingCompletedAt"]).toBe("string");
      const completedAgain = await apiRequest(stack.app, "POST", "/account/onboarding", {
        token,
      });
      expect(completedAgain.status).toBe(200);

      const duplicate = await apiRequest(stack.app, "POST", "/auth/sign-up", {
        body: signUpBody,
      });
      expect(duplicate.status).toBe(409);
      const accountRows = await database.db
        .select()
        .from(accounts)
        .where(eq(accounts.id, account["id"] as string));
      const agentRows = await database.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, account["id"] as string));
      expect(accountRows).toHaveLength(1);
      expect(agentRows).toHaveLength(1);

      expect(eventsOf(stack, "account_created")).toHaveLength(1);
      expect(eventsOf(stack, "onboarding_completed")).toHaveLength(1);
      expect(eventsOf(stack, "account_created")[0]?.properties).toEqual({
        accountId: account["id"],
      });
      expectValidTelemetry(stack);
      const serialized = JSON.stringify(stack.analytics.records);
      for (const sentinel of [email, "Maya Gate", identity.assertion, token]) {
        expect(serialized).not.toContain(sentinel);
      }
    },
    60_000,
  );

  it("refuses unverified, underage, and stale-legal sign-up without creating accounts or personal agents", async () => {
    const stack = newStack();
    const legalAcceptances = await currentLegalAcceptanceInputs(
      stack.services.legalService,
    );
    const base = {
      displayName: "Gate Visitor",
      locale: "en-US",
      ageConfirmed: true,
      legalAcceptances,
      deviceLabel: "Visitor phone",
      platform: "ios",
    } as const;

    const unverified = registerTestIdentity(stack.verifier, stack.clock, {
      email: "gate-unverified@example.test",
      emailVerified: false,
    });
    const unverifiedResponse = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: { ...base, identityAssertion: unverified.assertion },
    });
    expect(unverifiedResponse.status).toBe(422);

    const underage = registerTestIdentity(stack.verifier, stack.clock, {
      email: "gate-underage@example.test",
    });
    const underageResponse = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        ...base,
        identityAssertion: underage.assertion,
        ageConfirmed: false,
      },
    });
    expect(underageResponse.status).toBe(422);

    const stale = registerTestIdentity(stack.verifier, stack.clock, {
      email: "gate-stale-legal@example.test",
    });
    const staleResponse = await apiRequest(stack.app, "POST", "/auth/sign-up", {
      body: {
        ...base,
        identityAssertion: stale.assertion,
        legalAcceptances: legalAcceptances.map((acceptance) =>
          acceptance.documentType === "terms"
            ? { ...acceptance, documentVersion: "not-current" }
            : acceptance,
        ),
      },
    });
    expect(staleResponse.status).toBe(422);

    expect(await database.db.select().from(accounts)).toHaveLength(0);
    expect(await database.db.select().from(personalAgents)).toHaveLength(0);
    expect(stack.analytics.records).toHaveLength(0);
  });

  it("enforces the MFA gate with email delivery, wrong-code retry, and lockout retry-after (C-003/C-004, NFR-011)", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { email: "gate-mfa@example.test" });
    const enabled = await patchMfa(stack, owner.token, true);
    expect(enabled.status).toBe(200);
    expect(asRecord(enabled.body)["mfaEnabled"]).toBe(true);

    const started = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "MFA phone",
        platform: "ios",
      },
    });
    expect(started.status).toBe(200);
    const startedBody = asRecord(started.body);
    expect(startedBody["status"]).toBe("mfaRequired");
    expect(startedBody).not.toHaveProperty("accessToken");
    const challengeId = startedBody["mfaChallengeId"] as string;
    expect(typeof challengeId).toBe("string");
    expect(stack.emailDelivery.mfaMessages).toHaveLength(1);
    const delivered = stack.emailDelivery.mfaMessages[0];
    expect(delivered?.to).toBe("gate-mfa@example.test");
    expect(delivered?.code).toMatch(/^\d{6}$/);
    const wrongCode = delivered?.code === "000000" ? "000001" : "000000";

    for (let attempt = 1; attempt <= DEFAULT_AUTH_SECURITY_POLICY.mfaMaxAttempts - 1; attempt += 1) {
      const wrong = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
        body: { step: "mfa", mfaChallengeId: challengeId, code: wrongCode },
      });
      expect(wrong.status, `attempt ${attempt}`).toBe(401);
      expect(asRecord(wrong.body)["code"]).toBe("invalid_mfa_code");
    }
    const locked = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code: wrongCode },
    });
    expect(locked.status).toBe(429);
    expect(asRecord(locked.body)).toMatchObject({
      code: "mfa_locked",
      retryAfterSeconds: DEFAULT_AUTH_SECURITY_POLICY.mfaLockoutSeconds,
    });
    stack.clock.advanceSeconds(DEFAULT_AUTH_SECURITY_POLICY.mfaLockoutSeconds + 1);

    const signedIn = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "mfa",
        mfaChallengeId: challengeId,
        code: delivered?.code as string,
      },
    });
    expect(signedIn.status).toBe(200);
    const signedInBody = asRecord(signedIn.body);
    expect(signedInBody["status"]).toBe("signedIn");
    expect(asRecord(signedInBody["account"])["id"]).toBe(owner.accountId);
    expect(asRecord(signedInBody["personalAgent"])["id"]).toBe(owner.personalAgentId);
    const token = signedInBody["accessToken"] as string;
    expect((await apiRequest(stack.app, "GET", "/account", { token })).status).toBe(200);

    const reused = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: { step: "mfa", mfaChallengeId: challengeId, code: delivered?.code as string },
    });
    expect(reused.status).toBe(401);
    expect(asRecord(reused.body)["code"]).toBe("invalid_mfa_challenge");
  });

  it("pauses sign-in for legal re-acceptance, records each current acceptance, and emits EVT-022 once", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { email: "gate-legal@example.test" });
    const now = stack.clock.now();
    await database.db.insert(legalDocuments).values({
      id: "legal_document_privacy_v2_gate",
      documentType: "privacy",
      version: "2.0",
      title: "Privacy Policy v2",
      bodyText: "Updated privacy terms for the Phase 1 gate.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });

    const signIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Legal phone",
        platform: "ios",
      },
    });
    expect(signIn.status).toBe(200);
    const signInBody = asRecord(signIn.body);
    expect(signInBody["status"]).toBe("legalReacceptanceRequired");
    expect(signInBody).not.toHaveProperty("accessToken");
    const pending = signInBody["pendingLegalDocuments"] as Record<string, unknown>[];
    expect(pending).toHaveLength(1);
    expect(pending[0]).toMatchObject({
      documentType: "privacy",
      version: "2.0",
      title: "Privacy Policy v2",
    });
    expect(typeof signInBody["reacceptanceToken"]).toBe("string");

    // C-011 legal gate: owner account mutations stay refused until acceptance.
    const blockedPatch = await apiRequest(stack.app, "PATCH", "/account", {
      token: owner.token,
      body: { displayName: "Blocked While Legal Pending" },
    });
    expect(blockedPatch.status).toBe(403);
    expect(asRecord(blockedPatch.body)["code"]).toBe("legal_gate_required");
    const blockedDelete = await apiRequest(stack.app, "DELETE", "/account", {
      token: owner.token,
    });
    expect(blockedDelete.status).toBe(403);
    expect(asRecord(blockedDelete.body)["code"]).toBe("legal_gate_required");
    const unchangedAccount = await apiRequest(stack.app, "GET", "/account", {
      token: owner.token,
    });
    expect(unchangedAccount.status).toBe(200);
    expect(asRecord(unchangedAccount.body)["displayName"]).toBe(owner.displayName);
    expect(asRecord(unchangedAccount.body)["status"]).toBe("active");

    const continued = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken: signInBody["reacceptanceToken"],
        documentType: "privacy",
        documentVersion: "2.0",
      },
    });
    expect(continued.status).toBe(200);
    expect(asRecord(continued.body)["status"]).toBe("signedIn");
    const token = asRecord(continued.body)["accessToken"] as string;
    // Frozen-timestamp acceptance must lift the gate deterministically.
    const allowedPatch = await apiRequest(stack.app, "PATCH", "/account", {
      token,
      body: { displayName: "Legal Gate Unblocked" },
    });
    expect(allowedPatch.status).toBe(200);
    expect(asRecord(allowedPatch.body)["displayName"]).toBe("Legal Gate Unblocked");
    const statuses = await apiRequest(stack.app, "GET", "/account/legal-acceptances", {
      token,
    });
    expect(statuses.status).toBe(200);
    const privacyStatus = (asRecord(statuses.body)["items"] as Record<string, unknown>[]).find(
      (item) => asRecord(item["currentDocument"])["documentType"] === "privacy",
    );
    expect(privacyStatus).toMatchObject({ requiresAcceptance: false });
    expect(asRecord(privacyStatus?.["accepted"])["documentVersion"]).toBe("2.0");

    const legalEvents = eventsOf(stack, "legal_reacceptance_completed");
    expect(legalEvents).toHaveLength(1);
    expect(legalEvents[0]?.properties).toMatchObject({
      accountId: owner.accountId,
      documentType: "privacy",
    });
    expectValidTelemetry(stack);
  });

  it("pauses sign-in for a deactivated account, reactivates from C-004, and emits EVT-023", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { email: "gate-reactivate@example.test" });
    const deactivated = await apiRequest(stack.app, "POST", "/account/deactivation", {
      token: owner.token,
    });
    expect(deactivated.status).toBe(200);
    expect(asRecord(deactivated.body)["status"]).toBe("deactivated");
    expect((await apiRequest(stack.app, "GET", "/account", { token: owner.token })).status).toBe(401);

    const signIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Reactivate phone",
        platform: "android",
      },
    });
    expect(signIn.status).toBe(200);
    const signInBody = asRecord(signIn.body);
    expect(signInBody["status"]).toBe("reactivationRequired");
    expect(typeof signInBody["reactivationToken"]).toBe("string");

    const reactivated = await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "reactivation",
        reactivationToken: signInBody["reactivationToken"],
      },
    });
    expect(reactivated.status).toBe(200);
    expect(asRecord(reactivated.body)["status"]).toBe("signedIn");
    const [account] = await database.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(account?.status).toBe("active");
    expect(eventsOf(stack, "account_reactivated")).toHaveLength(1);
    expect(eventsOf(stack, "account_reactivated")[0]?.properties).toEqual({
      accountId: owner.accountId,
    });
    expectValidTelemetry(stack);
  });
});

describe("Phase 1 gate: recovery and friends journeys (FEAT-002, FEAT-011, FEAT-013, C-005/C-019–C-024/C-050–C-054)", () => {
  it("completes C-005 recovery with a fresh assertion, revokes sessions and devices, and emits EVT-021", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, { email: "gate-recovery@example.test" });
    const secondSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Recovery tablet",
        platform: "android",
      },
    });
    expect(secondSignIn.status).toBe(200);
    const secondToken = asRecord(secondSignIn.body)["accessToken"] as string;
    const registered = await apiRequest(stack.app, "POST", "/devices", {
      token: owner.token,
      body: { platform: "ios", pushToken: "gate-recovery-push-token" },
    });
    expect(registered.status).toBe(201);
    const device = asRecord(registered.body);
    expect(device).not.toHaveProperty("pushToken");

    const fresh = registerTestIdentity(stack.verifier, stack.clock, {
      externalSubjectId: owner.identity.identity.externalSubjectId,
      email: owner.email,
    });
    const recovered = await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: fresh.assertion },
      correlationId: "gate-recovery-complete",
    });
    expect(recovered.status).toBe(204);
    expect(recovered.text).toBe("");

    expect((await apiRequest(stack.app, "GET", "/account", { token: owner.token })).status).toBe(401);
    expect((await apiRequest(stack.app, "GET", "/account", { token: secondToken })).status).toBe(401);
    const rotated = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: owner.refreshToken },
    });
    expect(rotated.status).toBe(401);
    const [deviceRow] = await database.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, device["id"] as string));
    expect(deviceRow?.status).toBe("revoked");
    expect(deviceRow?.pushToken).not.toContain("gate-recovery-push-token");
    expect(deviceRow?.pushToken).toMatch(/^revoked:/);
    expect(JSON.stringify(stack.logs.raw.join(""))).not.toContain(
      "gate-recovery-push-token",
    );

    const recoveryEvents = eventsOf(stack, "account_recovery_completed");
    expect(recoveryEvents).toHaveLength(1);
    expect(recoveryEvents[0]?.properties).toEqual({ accountId: owner.accountId });
    const recoveryRecord = stack.analytics.records.find(
      (record) => record.event.event_name === "account_recovery_completed",
    );
    expect(recoveryRecord?.correlationId).toBe("gate-recovery-complete");
    expectValidTelemetry(stack);
    expect(JSON.stringify(stack.analytics.records)).not.toContain(owner.email);
    expect(JSON.stringify(stack.logs.raw.join(""))).not.toContain(owner.email);
  });

  it("completes invite → consent activation → groups/delete cascade → block/unblock → safety report → notifications journey", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, {
      email: "gate-friends-a@example.test",
      displayName: "Maya Gate A",
    });
    const ownerB = await signUpOwner(stack, {
      email: "gate-friends-b@example.test",
      displayName: "Sam Gate B",
    });
    const ownerC = await signUpOwner(stack, {
      email: "gate-friends-c@example.test",
      displayName: "Alex Gate C",
    });

    const invited = await apiRequest(stack.app, "POST", "/friendships", {
      token: ownerA.token,
      body: { email: ownerB.email },
    });
    expect(invited.status).toBe(201);
    const pendingFriendship = asRecord(asRecord(invited.body)["friendship"]);
    const friendshipId = pendingFriendship["id"] as string;
    expect(pendingFriendship).toMatchObject({ status: "pending" });
    expect(eventsOf(stack, "friendship_invited")).toHaveLength(1);

    const ownerBNotifications = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerB.token,
    });
    expect(ownerBNotifications.status).toBe(200);
    const notificationItems = asRecord(ownerBNotifications.body)["items"] as Record<
      string,
      unknown
    >[];
    expect(notificationItems).toHaveLength(1);
    expect(notificationItems[0]).toMatchObject({
      kind: "friendInvitation",
      friendshipId,
    });
    expect(asRecord(ownerBNotifications.body)["unreadCount"]).toBe(1);
    const notificationId = notificationItems[0]?.["id"] as string;
    const markedRead = await apiRequest(
      stack.app,
      "PUT",
      `/notifications/${notificationId}/read`,
      { token: ownerB.token },
    );
    expect(markedRead.status).toBe(200);
    expect(typeof asRecord(markedRead.body)["readAt"]).toBe("string");
    expect(eventsOf(stack, "notification_opened")).toHaveLength(1);
    expect(eventsOf(stack, "notification_opened")[0]?.properties).toEqual({
      notificationId,
      notificationKind: "friendInvitation",
    });

    const consent = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/consent`,
      { token: ownerB.token, body: { decision: "consent" } },
    );
    expect(consent.status).toBe(200);
    expect(asRecord(asRecord(consent.body)["friendship"])["status"]).toBe("active");
    expect(eventsOf(stack, "friendship_activated")).toHaveLength(1);

    const outsiderGroup = await apiRequest(stack.app, "POST", "/friend-groups", {
      token: ownerA.token,
      body: { name: "Not allowed", memberAccountIds: [ownerC.accountId] },
    });
    expect(outsiderGroup.status).toBe(422);
    const createdGroup = await apiRequest(stack.app, "POST", "/friend-groups", {
      token: ownerA.token,
      body: { name: "Weekend crew", memberAccountIds: [ownerB.accountId] },
    });
    expect(createdGroup.status).toBe(201);
    const groupView = asRecord(createdGroup.body);
    const groupId = asRecord(groupView["friendGroup"])["id"] as string;
    expect(groupView["members"]).toHaveLength(1);
    const now = stack.clock.now();
    await database.db.insert(policyRules).values([
      {
        id: "gate-policy-group-scoped",
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actionCategory: "messaging",
        scopeType: "friendGroup",
        scopeFriendGroupId: groupId,
        effect: "allow",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: "gate-policy-broader",
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actionCategory: "messaging",
        scopeType: "allFriends",
        effect: "deny",
        createdAt: now,
        updatedAt: now,
      },
    ]);
    const deletedGroup = await apiRequest(
      stack.app,
      "DELETE",
      `/friend-groups/${groupId}`,
      { token: ownerA.token },
    );
    expect(deletedGroup.status).toBe(204);
    expect(
      await database.db
        .select()
        .from(policyRules)
        .where(eq(policyRules.scopeFriendGroupId, groupId)),
    ).toHaveLength(0);
    expect(
      await database.db
        .select()
        .from(policyRules)
        .where(eq(policyRules.id, "gate-policy-broader")),
    ).toHaveLength(1);

    const blocked = await apiRequest(
      stack.app,
      "POST",
      `/friendships/${friendshipId}/block`,
      { token: ownerA.token },
    );
    expect(blocked.status).toBe(200);
    expect(asRecord(asRecord(blocked.body)["friendship"])["status"]).toBe("blocked");
    const blockedOwnerUnblock = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: ownerB.token },
    );
    expect(blockedOwnerUnblock.status).toBe(409);
    const unblocked = await apiRequest(
      stack.app,
      "DELETE",
      `/friendships/${friendshipId}/block`,
      { token: ownerA.token },
    );
    expect(unblocked.status).toBe(200);
    const unblockedFriendship = asRecord(asRecord(unblocked.body)["friendship"]);
    expect(unblockedFriendship).toMatchObject({
      status: "pending",
      accountAConsentStatus: "pending",
      accountBConsentStatus: "pending",
    });

    const safetyReport = await apiRequest(stack.app, "POST", "/safety-reports", {
      token: ownerA.token,
      body: {
        reportedFriendshipId: friendshipId,
        reasonCode: "unwantedContact",
        descriptionText: "GATE_REPORT_DESCRIPTION_SENTINEL",
      },
    });
    expect(safetyReport.status).toBe(201);
    expect(asRecord(safetyReport.body)).toMatchObject({
      reporterAccountId: ownerA.accountId,
      reportedFriendshipId: friendshipId,
      status: "open",
    });
    const ownerAHistory = await apiRequest(stack.app, "GET", "/safety-reports", {
      token: ownerA.token,
    });
    expect(ownerAHistory.status).toBe(200);
    expect((asRecord(ownerAHistory.body)["items"] as unknown[]).length).toBe(1);
    const ownerBHistory = await apiRequest(stack.app, "GET", "/safety-reports", {
      token: ownerB.token,
    });
    expect(ownerBHistory.body).toEqual({ items: [] });
    expect(JSON.stringify(stack.logs.raw.join(""))).not.toContain(
      "GATE_REPORT_DESCRIPTION_SENTINEL",
    );

    const registered = await apiRequest(stack.app, "POST", "/devices", {
      token: ownerA.token,
      body: { platform: "ios", pushToken: "gate-device-token-sentinel" },
    });
    expect(registered.status).toBe(201);
    const deviceId = asRecord(registered.body)["id"] as string;
    const foreignRevoke = await apiRequest(
      stack.app,
      "DELETE",
      `/devices/${deviceId}`,
      { token: ownerB.token },
    );
    expect(foreignRevoke.status).toBe(404);
    const revoked = await apiRequest(stack.app, "DELETE", `/devices/${deviceId}`, {
      token: ownerA.token,
    });
    expect(revoked.status).toBe(204);
    expect(eventsOf(stack, "friendship_invited")).toHaveLength(1);
    expect(eventsOf(stack, "friendship_activated")).toHaveLength(1);
    expectValidTelemetry(stack);
  });
});

describe("Phase 1 gate: account self-service, privacy, settings, and export (FEAT-014, C-011–C-018)", () => {
  it("completes profile, email change, credential, MFA, sessions, privacy export, and deletion journey", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack, {
      email: "gate-settings@example.test",
      displayName: "Gate Settings Owner",
    });

    const profileUpdate = await apiRequest(stack.app, "PATCH", "/account", {
      token: owner.token,
      body: { displayName: "Gate Owner Renamed", locale: "de-DE" },
    });
    expect(profileUpdate.status).toBe(200);
    expect(asRecord(profileUpdate.body)).toMatchObject({
      displayName: "Gate Owner Renamed",
      locale: "de-DE",
    });
    const settingsEvents = eventsOf(stack, "account_settings_updated");
    expect(settingsEvents.map((event) => event.properties["changedField"])).toEqual(
      expect.arrayContaining(["displayName", "locale"]),
    );
    const emptyName = await apiRequest(stack.app, "PATCH", "/account", {
      token: owner.token,
      body: { displayName: "   " },
    });
    expect(emptyName.status).toBe(422);

    const startedEmail = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "gate-settings-new@example.test" },
    });
    expect(startedEmail.status).toBe(200);
    expect(asRecord(startedEmail.body)["pendingEmail"]).toBe(
      "gate-settings-new@example.test",
    );
    expect(stack.emailDelivery.emailChangeMessages).toHaveLength(1);
    const firstCode = stack.emailDelivery.emailChangeMessages[0]?.code as string;
    const wrongCode = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: "000000" },
    });
    expect(wrongCode.status).toBe(409);
    const resentEmail = await apiRequest(stack.app, "POST", "/account/email-change", {
      token: owner.token,
      body: { email: "gate-settings-new@example.test" },
    });
    expect(resentEmail.status).toBe(200);
    expect(stack.emailDelivery.emailChangeMessages).toHaveLength(2);
    const secondCode = stack.emailDelivery.emailChangeMessages[1]?.code as string;
    expect(secondCode).not.toBe(firstCode);
    const oldCode = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: firstCode },
    });
    expect(oldCode.status).toBe(409);
    const verifiedEmail = await apiRequest(stack.app, "PUT", "/account/email-change", {
      token: owner.token,
      body: { verificationCode: secondCode },
    });
    expect(verifiedEmail.status).toBe(200);
    expect(asRecord(verifiedEmail.body)["email"]).toBe("gate-settings-new@example.test");
    expect(asRecord(verifiedEmail.body)).not.toHaveProperty("pendingEmail");
    expect(stack.authAccountManager.emailCalls.at(-1)).toEqual({
      externalSubjectId: owner.identity.identity.externalSubjectId,
      email: "gate-settings-new@example.test",
    });
    const secondSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Second settings device",
        platform: "android",
      },
    });
    expect(secondSignIn.status).toBe(200);
    const secondSession = asRecord(asRecord(secondSignIn.body)["session"]);
    const secondToken = asRecord(secondSignIn.body)["accessToken"] as string;

    const credentialUpdate = await apiRequest(stack.app, "PATCH", "/account", {
      token: owner.token,
      body: { newCredential: "GateCredentialSentinel!123" },
    });
    expect(credentialUpdate.status).toBe(200);
    expect(typeof asRecord(credentialUpdate.body)["credentialUpdatedAt"]).toBe("string");
    expect(stack.authAccountManager.credentialCalls.at(-1)).toEqual({
      externalSubjectId: owner.identity.identity.externalSubjectId,
      newCredential: "GateCredentialSentinel!123",
    });
    expect((await apiRequest(stack.app, "GET", "/account", { token: owner.token })).status).toBe(200);
    expect((await apiRequest(stack.app, "GET", "/account", { token: secondToken })).status).toBe(401);
    expect(
      await database.db
        .select()
        .from(accounts)
        .where(eq(accounts.id, owner.accountId))
        .then((rows) => rows[0]?.status),
    ).toBe("active");

    const activeSessions = await apiRequest(stack.app, "GET", "/account/sessions", {
      token: owner.token,
    });
    expect(activeSessions.status).toBe(200);
    expect(asRecord(activeSessions.body)["items"]).toEqual(
      expect.arrayContaining([expect.objectContaining({ id: owner.sessionId, status: "active" })]),
    );
    const thirdSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Third settings device",
        platform: "ios",
      },
    });
    const thirdSessionId = asRecord(asRecord(thirdSignIn.body)["session"])["id"] as string;
    const revokedSession = await apiRequest(
      stack.app,
      "DELETE",
      `/account/sessions/${thirdSessionId}`,
      { token: owner.token },
    );
    expect(revokedSession.status).toBe(200);
    expect(asRecord(revokedSession.body)).toMatchObject({
      id: thirdSessionId,
      status: "revoked",
    });
    const revokedList = await apiRequest(
      stack.app,
      "GET",
      "/account/sessions?status=revoked",
      { token: owner.token },
    );
    expect(
      (asRecord(revokedList.body)["items"] as Record<string, unknown>[]).map(
        (item) => item["id"],
      ),
    ).toContain(thirdSessionId);

    // C-006 sign-out with a supplied device registration deletes its push token (NFR-044).
    const registeredDevice = await apiRequest(stack.app, "POST", "/devices", {
      token: owner.token,
      body: { platform: "ios", pushToken: "gate-settings-push-token" },
    });
    expect(registeredDevice.status).toBe(201);
    const settingsDeviceId = asRecord(registeredDevice.body)["id"] as string;
    const signOutSession = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: owner.identity.assertion,
        deviceLabel: "Sign-out device",
        platform: "ios",
      },
    });
    expect(signOutSession.status).toBe(200);
    const signOutToken = asRecord(signOutSession.body)["accessToken"] as string;
    const signedOut = await apiRequest(stack.app, "DELETE", "/auth/session", {
      token: signOutToken,
      body: { deviceRegistrationId: settingsDeviceId },
    });
    expect(signedOut.status).toBe(204);
    const [signedOutDevice] = await database.db
      .select()
      .from(deviceRegistrations)
      .where(eq(deviceRegistrations.id, settingsDeviceId));
    expect(signedOutDevice?.status).toBe("revoked");
    expect(signedOutDevice?.pushToken).not.toContain("gate-settings-push-token");
    expect(signedOutDevice?.pushToken).toMatch(/^revoked:/);

    const privacyRequest = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: owner.token,
      body: { requestType: "export" },
    });
    expect(privacyRequest.status).toBe(201);
    const requestBody = asRecord(privacyRequest.body);
    expect(requestBody).toMatchObject({
      accountId: owner.accountId,
      requestType: "export",
      status: "open",
    });
    const requestId = requestBody["id"] as string;
    const duplicateRequest = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: owner.token,
      body: { requestType: "export" },
    });
    expect(duplicateRequest.status).toBe(200);
    expect(asRecord(duplicateRequest.body)["id"]).toBe(requestId);
    expect(eventsOf(stack, "privacy_request_submitted")).toHaveLength(1);
    const notReady = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${requestId}/export`,
      { token: owner.token },
    );
    expect(notReady.status).toBe(409);
    await database.db
      .update(privacyRequests)
      .set({
        status: "completed",
        completedAt: stack.clock.now(),
        updatedAt: stack.clock.now(),
      })
      .where(eq(privacyRequests.id, requestId));
    const exported = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${requestId}/export`,
      { token: owner.token },
    );
    expect(exported.status).toBe(200);
    expect(exported.headers.get("content-type")).toContain("application/json");
    expect(exported.headers.get("content-disposition")).toBe(
      `attachment; filename="envoy-export-${requestId}.json"`,
    );
    const exportBody = asRecord(exported.body);
    for (const key of [
      "exportedAt",
      "account",
      "personalAgent",
      "ownerProfile",
      "legalAcceptances",
      "friendships",
      "friendGroups",
      "friendGroupMembers",
      "ownerSessions",
      "sessionMessages",
      "friendThreads",
      "threadParticipants",
      "threadMessages",
      "confirmedMemories",
      "policyRules",
      "responseDesign",
      "approvals",
      "connectedAccounts",
      "connectedActions",
      "actionLogEntries",
      "notifications",
      "safetyReports",
      "privacyRequests",
      "paymentMethods",
      "modelUsageRecords",
    ]) {
      expect(exportBody, key).toHaveProperty(key);
    }
    expect(asRecord(exportBody["account"])["id"]).toBe(owner.accountId);
    expect(exported.text).not.toContain("GateCredentialSentinel!123");

    // NFR-019: export download appends a durable hash-chained private audit record.
    expect(stack.services.privacyService.auditStore).toBeInstanceOf(
      PostgresAuditLogStore,
    );
    const restartedAuditStore = new PostgresAuditLogStore(database.db);
    const exportAudit = await restartedAuditStore.list({
      accountId: owner.accountId,
    });
    const downloadAudit = exportAudit.find(
      (record) => record.eventType === "privacy_export_download",
    );
    expect(downloadAudit).toMatchObject({
      eventType: "privacy_export_download",
      actor: owner.accountId,
      actorKind: "owner",
      accountId: owner.accountId,
      privacyRequestId: requestId,
    });
    expect(typeof downloadAudit?.correlationId).toBe("string");
    expect((downloadAudit?.correlationId ?? "").length).toBeGreaterThan(0);
    expect(await restartedAuditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: exportAudit.length,
    });
    expect(exported.text).not.toContain("privacy_export_download");

    // NFR-040: notification content for the owner is present before deletion...
    await stack.services.notificationService.writeNotification({
      accountId: owner.accountId,
      sourceEventId: "gate-settings-notification",
      kind: "system",
      summary: "Gate notification summary sentinel",
    });
    expect(
      await database.db
        .select()
        .from(notifications)
        .where(eq(notifications.accountId, owner.accountId)),
    ).toHaveLength(1);

    await apiRequest(stack.app, "PUT", "/account/profile", {
      token: owner.token,
      body: {
        availabilityText: "Weekday evenings",
        preferencesText: "Brief updates",
        boundariesText: "No purchases without approval",
      },
    });
    const deleted = await apiRequest(stack.app, "DELETE", "/account", {
      token: owner.token,
    });
    expect(deleted.status).toBe(204);
    expect((await apiRequest(stack.app, "GET", "/account", { token: owner.token })).status).toBe(401);
    const [deletedAccount] = await database.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, owner.accountId));
    expect(deletedAccount?.status).toBe("deleted");
    expect(
      await database.db
        .select()
        .from(ownerProfiles)
        .where(eq(ownerProfiles.accountId, owner.accountId)),
    ).toHaveLength(0);
    const [pausedAgent] = await database.db
      .select()
      .from(personalAgents)
      .where(eq(personalAgents.accountId, owner.accountId));
    expect(pausedAgent?.status).toBe("paused");
    // NFR-040: account deletion removes the owner's notification content.
    expect(
      await database.db
        .select()
        .from(notifications)
        .where(eq(notifications.accountId, owner.accountId)),
    ).toHaveLength(0);
    // NFR-019/NFR-033: private audit records are retained after deletion.
    const retainedAudit = await new PostgresAuditLogStore(database.db).list({
      accountId: owner.accountId,
    });
    expect(retainedAudit).toEqual(exportAudit);
    expect(await new PostgresAuditLogStore(database.db).verifyChain()).toEqual({
      valid: true,
      recordCount: exportAudit.length,
    });
    expectValidTelemetry(stack);
    const serialized = JSON.stringify(stack.analytics.records);
    for (const sentinel of [
      "Gate Owner Renamed",
      "gate-settings-new@example.test",
      "GateCredentialSentinel!123",
    ]) {
      expect(serialized).not.toContain(sentinel);
    }
  }, 60_000);
});

describe("Phase 1 gate: telemetry, privacy, and NFR checks", () => {
  it("emits EVT-001/002/003/016/017/018/019/021/022/023 with schema-valid payloads and no PII or message bodies", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, {
      email: "gate-telemetry-a@example.test",
      displayName: "Gate Telemetry Alpha",
    });
    const ownerB = await signUpOwner(stack, {
      email: "gate-telemetry-b@example.test",
      displayName: "Gate Telemetry Bravo",
    });
    const ownerC = await signUpOwner(stack, {
      email: "gate-telemetry-c@example.test",
      displayName: "Gate Telemetry Charlie",
    });
    const ownerD = await signUpOwner(stack, {
      email: "gate-telemetry-d@example.test",
      displayName: "Gate Telemetry Delta",
    });

    await apiRequest(stack.app, "POST", "/account/onboarding", { token: ownerA.token });
    await apiRequest(stack.app, "PATCH", "/account", {
      token: ownerA.token,
      body: { displayName: "Gate Telemetry Renamed" },
    });
    await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: ownerA.token,
      body: { requestType: "access" },
    });
    const invited = await apiRequest(stack.app, "POST", "/friendships", {
      token: ownerA.token,
      body: { email: ownerB.email },
    });
    const friendshipId = asRecord(asRecord(invited.body)["friendship"])["id"] as string;
    await apiRequest(stack.app, "POST", `/friendships/${friendshipId}/consent`, {
      token: ownerB.token,
      body: { decision: "consent" },
    });
    const notificationsB = await apiRequest(stack.app, "GET", "/notifications", {
      token: ownerB.token,
    });
    const notificationId = (asRecord(notificationsB.body)["items"] as Record<string, unknown>[])[0]?.[
      "id"
    ] as string;
    await apiRequest(stack.app, "PUT", `/notifications/${notificationId}/read`, {
      token: ownerB.token,
    });

    const now = stack.clock.now();
    await database.db.insert(legalDocuments).values({
      id: "legal_document_privacy_v2_telemetry",
      documentType: "privacy",
      version: "2.0",
      title: "Privacy Policy v2",
      bodyText: "Updated privacy terms for the telemetry gate.",
      effectiveAt: now,
      createdAt: now,
      updatedAt: now,
    });
    const legalSignIn = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: ownerB.identity.assertion,
        deviceLabel: "Telemetry phone",
        platform: "ios",
      },
    });
    const reacceptanceToken = asRecord(legalSignIn.body)["reacceptanceToken"];
    await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "legalReacceptance",
        reacceptanceToken,
        documentType: "privacy",
        documentVersion: "2.0",
      },
    });

    const fresh = registerTestIdentity(stack.verifier, stack.clock, {
      externalSubjectId: ownerC.identity.identity.externalSubjectId,
      email: ownerC.email,
    });
    await apiRequest(stack.app, "POST", "/auth/recovery/complete", {
      body: { identityAssertion: fresh.assertion },
    });

    await apiRequest(stack.app, "POST", "/account/deactivation", {
      token: ownerD.token,
    });
    const reactivation = await apiRequest(stack.app, "POST", "/auth/sign-in", {
      body: {
        identityAssertion: ownerD.identity.assertion,
        deviceLabel: "Telemetry reactivate",
        platform: "ios",
      },
    });
    await apiRequest(stack.app, "POST", "/auth/sign-in/continuation", {
      body: {
        step: "reactivation",
        reactivationToken: asRecord(reactivation.body)["reactivationToken"],
      },
    });

    expectValidTelemetry(stack);
    const names = new Set(stack.analytics.records.map((record) => record.event.event_name));
    for (const name of [
      "account_created",
      "friendship_invited",
      "friendship_activated",
      "onboarding_completed",
      "notification_opened",
      "account_settings_updated",
      "privacy_request_submitted",
      "account_recovery_completed",
      "legal_reacceptance_completed",
      "account_reactivated",
    ]) {
      expect(names, name).toContain(name);
    }
    expect(eventsOf(stack, "account_created")).toHaveLength(4);
    expect(eventsOf(stack, "legal_reacceptance_completed")[0]?.properties).toEqual({
      accountId: ownerB.accountId,
      documentType: "privacy",
    });

    const serialized = JSON.stringify(stack.analytics.records);
    for (const sentinel of [
      ownerA.email,
      ownerB.email,
      ownerC.email,
      ownerD.email,
      "Gate Telemetry Alpha",
      "Gate Telemetry Bravo",
      "Gate Telemetry Charlie",
      "Gate Telemetry Delta",
      "Gate Telemetry Renamed",
      ownerA.token,
      ownerB.refreshToken,
      "Maya invited you",
    ]) {
      expect(serialized).not.toContain(sentinel);
    }
    for (const record of stack.analytics.records) {
      expect(findForbiddenContent(record.event)).toEqual([]);
      expect(record.event.properties).not.toHaveProperty("summary");
      expect(record.event.properties).not.toHaveProperty("descriptionText");
      expect(record.event.properties).not.toHaveProperty("email");
    }
  }, 60_000);

  it("enforces the 30-day idle session expiry and MFA defaults (NFR-011, NFR-017, NFR-048)", async () => {
    expect(DEFAULT_AUTH_SECURITY_POLICY.sessionIdleTtlSeconds).toBe(30 * 24 * 60 * 60);
    expect(DEFAULT_AUTH_SECURITY_POLICY.accessTokenTtlSeconds).toBeLessThanOrEqual(
      DEFAULT_AUTH_SECURITY_POLICY.sessionIdleTtlSeconds,
    );
    expect(DEFAULT_AUTH_SECURITY_POLICY.mfaCodeTtlSeconds).toBeLessThanOrEqual(30 * 60);
    expect(DEFAULT_AUTH_SECURITY_POLICY.mfaMaxAttempts).toBeGreaterThanOrEqual(3);
    expect(DEFAULT_AUTH_SECURITY_POLICY.mfaLockoutSeconds).toBeGreaterThan(0);

    const stack = newStack();
    const owner = await signUpOwner(stack, { email: "gate-ttl@example.test" });
    stack.clock.advanceSeconds(30 * 24 * 60 * 60 - 60);
    const beforeExpiry = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: owner.refreshToken },
    });
    expect(beforeExpiry.status).toBe(200);
    const rotated = asRecord(beforeExpiry.body);
    const refreshedToken = rotated["accessToken"] as string;
    stack.clock.advanceSeconds(30 * 24 * 60 * 60 + 60);
    const expired = await apiRequest(stack.app, "GET", "/account", {
      token: refreshedToken,
    });
    expect(expired.status).toBe(401);
    const oldRefresh = await apiRequest(stack.app, "POST", "/auth/session", {
      body: { refreshToken: rotated["refreshToken"] },
    });
    expect(oldRefresh.status).toBe(401);
  });

  it("keeps provider secrets out of the mobile client and source, and documents the Supabase Free upgrade gate (NFR-015, NFR-047, ADR-003)", () => {
    const forbiddenMobilePatterns = [
      /RESEND_API_KEY/,
      /FIREBASE_PRIVATE_KEY/,
      /FCM_PRIVATE_KEY/,
      /DATABASE_URL/,
      /BEGIN (?:RSA )?PRIVATE KEY/,
      /service_account/,
      /client_secret/,
    ];
    const collectDart = (directory: string): string[] => {
      const results: string[] = [];
      for (const entry of readdirSync(directory)) {
        const path = join(directory, entry);
        const stat = statSync(path);
        if (stat.isDirectory()) {
          results.push(...collectDart(path));
        } else if (path.endsWith(".dart")) {
          results.push(path);
        }
      }
      return results;
    };
    for (const file of collectDart(join(REPO_ROOT, "apps/mobile/lib"))) {
      const source = readFileSync(file, "utf8");
      for (const pattern of forbiddenMobilePatterns) {
        expect(source, `${file} contains ${pattern}`).not.toMatch(pattern);
      }
    }

    const collectSource = (directory: string): string[] => {
      const results: string[] = [];
      for (const entry of readdirSync(directory)) {
        const path = join(directory, entry);
        const stat = statSync(path);
        if (stat.isDirectory()) {
          results.push(...collectSource(path));
        } else if (path.endsWith(".ts") && !path.endsWith(".test.ts")) {
          results.push(path);
        }
      }
      return results;
    };
    const processEnvReaders = collectSource(join(REPO_ROOT, "services/core/src"))
      .filter((file) => readFileSync(file, "utf8").includes("process.env"))
      .map((file) => file.replace(`${REPO_ROOT}/`, ""));
    expect(processEnvReaders).toEqual(["services/core/src/config/index.ts"]);

    const adr = readFileSync(
      join(REPO_ROOT, ".decisions/ADR-003-provider-bindings.md"),
      "utf8",
    );
    expect(adr).toMatch(/Supabase PostgreSQL 16 Free/);
    expect(adr).toMatch(/500 MB/);
    expect(adr).toMatch(/Upgrade to Supabase Pro \(or migrate\) before market launch/);
    expect(adr).toMatch(/NFR-047 launch gate/);
    expect(adr).toMatch(/no automatic backups/);
    const rootAgents = readFileSync(join(REPO_ROOT, "AGENTS.md"), "utf8");
    expect(rootAgents).toMatch(/Supabase PostgreSQL 16 Free \(upgrade to Pro before market launch\)/);
  });

  it("contains no TODO, stub, or placeholder markers in Phase 1 product source (Definition of Done)", () => {
    const marker = /\b(?:TODO|FIXME|XXX|HACK)\b|not implemented|coming soon|just for now/i;
    const collect = (directory: string, extensions: readonly string[]): string[] => {
      const results: string[] = [];
      for (const entry of readdirSync(directory)) {
        const path = join(directory, entry);
        const stat = statSync(path);
        if (stat.isDirectory()) {
          results.push(...collect(path, extensions));
        } else if (extensions.some((extension) => path.endsWith(extension))) {
          results.push(path);
        }
      }
      return results;
    };
    const files = [
      ...collect(join(REPO_ROOT, "services/core/src"), [".ts", ".mts"]),
      ...collect(join(REPO_ROOT, "evaluations/src"), [".ts"]),
      ...collect(join(REPO_ROOT, "apps/mobile/lib"), [".dart"]),
    ];
    const violations: string[] = [];
    for (const file of files) {
      const lines = readFileSync(file, "utf8").split("\n");
      lines.forEach((line, index) => {
        if (marker.test(line)) {
          violations.push(`${file.replace(`${REPO_ROOT}/`, "")}:${index + 1}: ${line.trim()}`);
        }
      });
    }
    expect(violations).toEqual([]);
  });
});
