import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";
import { describe, expect, it } from "vitest";

import {
  InMemoryAuditLogStore,
  PostgresAuditLogStore,
} from "../../src/audit/index.js";
import {
  actionLogEntries,
  approvalRequests,
  auditRecords,
  confirmedMemories,
  connectedAccounts,
  connectedActions,
  deviceRegistrations,
  friendGroupMembers,
  friendGroups,
  friendThreads,
  friendships,
  modelUsageRecords,
  notifications,
  ownerProfiles,
  ownerSessions,
  paymentMethods,
  personalAgents,
  policyRules,
  privacyRequests,
  responseDesigns,
  safetyReports,
  sessionMessages,
  threadMessages,
  threadParticipants,
} from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  signUpOwner,
  type SelfServiceStack,
  type SelfServiceTestContext,
} from "../accounts/self-service/helpers.js";

export function registerPrivacyRequestAndExportTests(
  context: SelfServiceTestContext,
): void {
const testDatabase = { get db() { return context.db.db; } };

const ENVELOPE_KEYS = [
  "account",
  "actionLogEntries",
  "approvals",
  "confirmedMemories",
  "connectedAccounts",
  "connectedActions",
  "exportedAt",
  "friendGroupMembers",
  "friendGroups",
  "friendThreads",
  "friendships",
  "legalAcceptances",
  "modelUsageRecords",
  "notifications",
  "ownerProfile",
  "ownerSessions",
  "paymentMethods",
  "personalAgent",
  "policyRules",
  "privacyRequests",
  "responseDesign",
  "safetyReports",
  "sessionMessages",
  "threadMessages",
  "threadParticipants",
];

const EXCLUDED_SENTINELS = [
  "SENTINEL_CONNECTED_SECRET_A",
  "SENTINEL_CONNECTED_SECRET_B",
  "SENTINEL_PAYMENT_PROVIDER_REF_A",
  "SENTINEL_PAYMENT_PROVIDER_REF_B",
  "SENTINEL_PUSH_TOKEN_A",
  "SENTINEL_PUSH_TOKEN_B",
];

function newStack(): SelfServiceStack {
  return context.createStack({
    emailChangeCodeGenerator: () => "654321",
  });
}

async function createPrivacyRequest(
  stack: SelfServiceStack,
  token: string,
  requestType: "access" | "export" | "correction" | "erasure",
) {
  return apiRequest(stack.app, "POST", "/account/privacy-requests", {
    token,
    body: { requestType },
  });
}

async function completeRequest(requestId: string): Promise<void> {
  const now = new Date("2026-12-29T12:30:00.000Z");
  await testDatabase.db
    .update(privacyRequests)
    .set({ status: "completed", completedAt: now, updatedAt: now })
    .where(eq(privacyRequests.id, requestId));
}

function collectKeys(value: unknown, found: Set<string> = new Set()): Set<string> {
  if (Array.isArray(value)) {
    for (const item of value) {
      collectKeys(item, found);
    }
    return found;
  }
  if (value !== null && typeof value === "object") {
    for (const [key, nested] of Object.entries(value)) {
      found.add(key);
      collectKeys(nested, found);
    }
  }
  return found;
}

describe("C-016 privacy requests", () => {
  it("creates open requests, dedupes open same-type submissions, lists owner requests, and emits EVT-019 once", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);
    const other = await signUpOwner(stack);
    stack.analytics.records.length = 0;

    const empty = await apiRequest(stack.app, "GET", "/account/privacy-requests", {
      token: owner.token,
    });
    expect(empty.status).toBe(200);
    expect(asRecord(empty.body)["items"]).toEqual([]);

    const created = await createPrivacyRequest(stack, owner.token, "export");
    expect(created.status).toBe(201);
    const createdBody = asRecord(created.body);
    expect(createdBody["accountId"]).toBe(owner.accountId);
    expect(createdBody["requestType"]).toBe("export");
    expect(createdBody["status"]).toBe("open");
    expect(typeof createdBody["requestedAt"]).toBe("string");
    expect("completedAt" in createdBody).toBe(false);

    const events = stack.analytics.records
      .map((record) => record.event)
      .filter((event) => event.event_name === "privacy_request_submitted");
    expect(events).toHaveLength(1);
    expect(asRecord(events[0]?.properties)).toEqual({
      privacyRequestId: createdBody["id"],
      requestType: "export",
    });

    const duplicate = await createPrivacyRequest(stack, owner.token, "export");
    expect(duplicate.status).toBe(200);
    expect(asRecord(duplicate.body)["id"]).toBe(createdBody["id"]);
    expect(
      stack.analytics.records
        .map((record) => record.event)
        .filter((event) => event.event_name === "privacy_request_submitted"),
    ).toHaveLength(1);

    const access = await createPrivacyRequest(stack, owner.token, "access");
    expect(access.status).toBe(201);
    expect(asRecord(access.body)["id"]).not.toBe(createdBody["id"]);

    const list = await apiRequest(stack.app, "GET", "/account/privacy-requests", {
      token: owner.token,
    });
    expect(list.status).toBe(200);
    const items = asRecord(list.body)["items"] as Record<string, unknown>[];
    expect(items).toHaveLength(2);
    expect(new Set(items.map((item) => item["requestType"]))).toEqual(new Set(["export", "access"]));

    const otherList = await apiRequest(stack.app, "GET", "/account/privacy-requests", {
      token: other.token,
    });
    expect(asRecord(otherList.body)["items"]).toEqual([]);
    const otherCreated = await createPrivacyRequest(stack, other.token, "export");
    expect(otherCreated.status).toBe(201);
    expect(asRecord(otherCreated.body)["id"]).not.toBe(createdBody["id"]);

    // A closed request no longer dedupes a new open submission of that type.
    await completeRequest(createdBody["id"] as string);
    const reopened = await createPrivacyRequest(stack, owner.token, "export");
    expect(reopened.status).toBe(201);
    expect(asRecord(reopened.body)["id"]).not.toBe(createdBody["id"]);

    expect((await createPrivacyRequest(stack, owner.token, "invalid" as "export")).status).toBe(400);
    const extra = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: owner.token,
      body: { requestType: "export", reason: "because" },
    });
    expect(extra.status).toBe(400);
    expect((await apiRequest(stack.app, "GET", "/account/privacy-requests")).status).toBe(401);
    expect(
      (
        await apiRequest(stack.app, "POST", "/account/privacy-requests", {
          body: { requestType: "export" },
        })
      ).status,
    ).toBe(401);
  });
});

describe("C-017 privacy export", () => {
  it("delivers a completed export as an attachment containing each owner category and no excluded data", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "owner-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "owner-b@example.test" });
    const ownerC = await signUpOwner(stack, { email: "owner-c@example.test" });
    const now = stack.clock.now();

    await apiRequest(stack.app, "PUT", "/account/profile", {
      token: ownerA.token,
      body: {
        availabilityText: "Weekdays after 6pm",
        preferencesText: "Direct and brief",
        boundariesText: "No purchases above 20 EUR",
      },
    });
    const [designA, sessionA, threadAB, threadBC, reportA, reportAboutA, reportUnrelated] =
      await Promise.all([
        testDatabase.db
          .insert(responseDesigns)
          .values({
            id: randomUUID(),
            accountId: ownerA.accountId,
            personalAgentId: ownerA.personalAgentId,
            instructionText: "Keep replies short for export",
            createdAt: now,
            updatedAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(ownerSessions)
          .values({
            id: randomUUID(),
            accountId: ownerA.accountId,
            personalAgentId: ownerA.personalAgentId,
            title: "Morning check-in",
            previewText: "Latest message preview",
            status: "active",
            createdAt: now,
            updatedAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(friendThreads)
          .values({
            id: randomUUID(),
            purpose: "Plan dinner together",
            status: "active",
            negotiationStatus: "confirmed",
            createdAt: now,
            updatedAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(friendThreads)
          .values({
            id: randomUUID(),
            purpose: "Plan a weekend trip",
            status: "active",
            negotiationStatus: "proposed",
            createdAt: now,
            updatedAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(safetyReports)
          .values({
            id: randomUUID(),
            reporterAccountId: ownerA.accountId,
            reportedAccountId: ownerB.accountId,
            reasonCode: "spam",
            descriptionText: "Report from A",
            status: "open",
            createdAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(safetyReports)
          .values({
            id: randomUUID(),
            reporterAccountId: ownerB.accountId,
            reportedAccountId: ownerA.accountId,
            reasonCode: "unwantedContact",
            descriptionText: "Report about A",
            status: "open",
            createdAt: now,
          })
          .returning(),
        testDatabase.db
          .insert(safetyReports)
          .values({
            id: randomUUID(),
            reporterAccountId: ownerB.accountId,
            reportedAccountId: ownerC.accountId,
            reasonCode: "other",
            descriptionText: "Unrelated report",
            status: "open",
            createdAt: now,
          })
          .returning(),
      ]);

    const sessionIdA = sessionA[0]?.id as string;
    await testDatabase.db.insert(sessionMessages).values([
      {
        id: randomUUID(),
        ownerSessionId: sessionIdA,
        senderKind: "owner",
        senderAccountId: ownerA.accountId,
        body: "What is on my calendar today?",
        createdAt: now,
      },
      {
        id: randomUUID(),
        ownerSessionId: sessionIdA,
        senderKind: "personalAgent",
        senderAccountId: ownerA.accountId,
        senderPersonalAgentId: ownerA.personalAgentId,
        body: "You have one meeting at ten.",
        createdAt: new Date(now.getTime() + 1000),
      },
    ]);
    const sessionB = await testDatabase.db
      .insert(ownerSessions)
      .values({
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        title: "B private session",
        previewText: "B private preview",
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    await testDatabase.db.insert(sessionMessages).values({
      id: randomUUID(),
      ownerSessionId: sessionB[0]?.id as string,
      senderKind: "owner",
      senderAccountId: ownerB.accountId,
      body: "B private message",
      createdAt: now,
    });

    const threadABId = threadAB[0]?.id as string;
    const threadBCId = threadBC[0]?.id as string;
    await testDatabase.db.insert(threadParticipants).values([
      {
        id: randomUUID(),
        friendThreadId: threadABId,
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        joiningStatus: "confirmed",
        controlMode: "agentActive",
        confirmedAt: now,
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        friendThreadId: threadABId,
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        joiningStatus: "confirmed",
        controlMode: "agentActive",
        confirmedAt: now,
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        friendThreadId: threadBCId,
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        joiningStatus: "confirmed",
        controlMode: "agentActive",
        confirmedAt: now,
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        friendThreadId: threadBCId,
        accountId: ownerC.accountId,
        personalAgentId: ownerC.personalAgentId,
        joiningStatus: "confirmed",
        controlMode: "agentActive",
        confirmedAt: now,
        createdAt: now,
        updatedAt: now,
      },
    ]);
    await testDatabase.db.insert(threadMessages).values([
      {
        id: randomUUID(),
        friendThreadId: threadABId,
        senderKind: "personalAgent",
        senderAccountId: ownerA.accountId,
        senderPersonalAgentId: ownerA.personalAgentId,
        body: "A's agent proposes Friday.",
        createdAt: now,
      },
      {
        id: randomUUID(),
        friendThreadId: threadABId,
        senderKind: "personalAgent",
        senderAccountId: ownerB.accountId,
        senderPersonalAgentId: ownerB.personalAgentId,
        body: "B's agent agrees to Friday.",
        createdAt: new Date(now.getTime() + 1000),
      },
      {
        id: randomUUID(),
        friendThreadId: threadBCId,
        senderKind: "personalAgent",
        senderAccountId: ownerB.accountId,
        senderPersonalAgentId: ownerB.personalAgentId,
        body: "B and C private thread message",
        createdAt: now,
      },
    ]);

    const [firstId, secondId] = [
      ownerA.accountId.localeCompare(ownerB.accountId) < 0 ? ownerA.accountId : ownerB.accountId,
      ownerA.accountId.localeCompare(ownerB.accountId) < 0 ? ownerB.accountId : ownerA.accountId,
    ];
    const friendshipId = randomUUID();
    await testDatabase.db.insert(friendships).values({
      id: friendshipId,
      accountAId: firstId,
      accountBId: secondId,
      accountAConsentStatus: "consented",
      accountBConsentStatus: "consented",
      status: "active",
      createdAt: now,
      updatedAt: now,
    });

    const groupA = await testDatabase.db
      .insert(friendGroups)
      .values({
        id: randomUUID(),
        ownerAccountId: ownerA.accountId,
        name: "Close friends",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    const groupB = await testDatabase.db
      .insert(friendGroups)
      .values({
        id: randomUUID(),
        ownerAccountId: ownerB.accountId,
        name: "B group",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    const groupAId = groupA[0]?.id as string;
    const groupBId = groupB[0]?.id as string;
    const memberIds = [randomUUID(), randomUUID(), randomUUID(), randomUUID()];
    await testDatabase.db.insert(friendGroupMembers).values([
      {
        id: memberIds[0] as string,
        friendGroupId: groupAId,
        memberAccountId: ownerB.accountId,
        createdAt: now,
      },
      {
        id: memberIds[1] as string,
        friendGroupId: groupAId,
        memberAccountId: ownerC.accountId,
        createdAt: now,
      },
      {
        id: memberIds[2] as string,
        friendGroupId: groupBId,
        memberAccountId: ownerA.accountId,
        createdAt: now,
      },
      {
        id: memberIds[3] as string,
        friendGroupId: groupBId,
        memberAccountId: ownerC.accountId,
        createdAt: now,
      },
    ]);

    const memoryA = await testDatabase.db
      .insert(confirmedMemories)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        label: "Drink preference",
        detailText: "Likes green tea",
        status: "active",
        confirmedAt: now,
        updatedAt: now,
      })
      .returning();
    await testDatabase.db.insert(confirmedMemories).values({
      id: randomUUID(),
      accountId: ownerB.accountId,
      personalAgentId: ownerB.personalAgentId,
      label: "B memory",
      detailText: "B private memory",
      status: "active",
      confirmedAt: now,
      updatedAt: now,
    });

    await testDatabase.db.insert(policyRules).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actionCategory: "messaging",
        scopeType: "allFriends",
        effect: "allow",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        actionCategory: "messaging",
        scopeType: "friend",
        scopeAccountId: ownerA.accountId,
        effect: "deny",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const approvalA = await testDatabase.db
      .insert(approvalRequests)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        ownerSessionId: sessionIdA,
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "Buy a birthday gift for Sam",
        counterpartyLabel: "Bookshop",
        amountMinor: 2500,
        amountCurrency: "EUR",
        approvalReason: "overSpendLimit",
        status: "pending",
        createdAt: now,
      })
      .returning();
    await testDatabase.db.insert(approvalRequests).values({
      id: randomUUID(),
      accountId: ownerB.accountId,
      personalAgentId: ownerB.personalAgentId,
      actionCategory: "purchases",
      actionType: "purchase",
      actionSummary: "B private approval",
      counterpartyLabel: "Other shop",
      status: "pending",
      createdAt: now,
    });

    const connectedA = await testDatabase.db
      .insert(connectedAccounts)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        provider: "google",
        providerAccountLabel: "A Gmail",
        externalAccountId: "ext-account-a",
        secretReference: "SENTINEL_CONNECTED_SECRET_A",
        status: "connected",
        connectedAt: now,
        updatedAt: now,
      })
      .returning();
    const connectedB = await testDatabase.db
      .insert(connectedAccounts)
      .values({
        id: randomUUID(),
        accountId: ownerB.accountId,
        provider: "microsoft",
        providerAccountLabel: "B Outlook",
        externalAccountId: "ext-account-b",
        secretReference: "SENTINEL_CONNECTED_SECRET_B",
        status: "connected",
        connectedAt: now,
        updatedAt: now,
      })
      .returning();
    const connectedActionA = await testDatabase.db
      .insert(connectedActions)
      .values({
        id: randomUUID(),
        connectedAccountId: connectedA[0]?.id as string,
        approvalRequestId: approvalA[0]?.id as string,
        personalAgentId: ownerA.personalAgentId,
        actionType: "emailSend",
        targetSummary: "Email Sam about dinner",
        idempotencyKey: `idem-${randomUUID()}`,
        status: "executed",
        resultSummary: "Message sent",
        createdAt: now,
        completedAt: now,
      })
      .returning();
    await testDatabase.db.insert(connectedActions).values({
      id: randomUUID(),
      connectedAccountId: connectedB[0]?.id as string,
      personalAgentId: ownerB.personalAgentId,
      actionType: "emailSend",
      targetSummary: "B private action",
      idempotencyKey: `idem-${randomUUID()}`,
      status: "proposed",
      createdAt: now,
    });

    await testDatabase.db.insert(actionLogEntries).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actorKind: "personalAgent",
        ownerSessionId: sessionIdA,
        connectedActionId: connectedActionA[0]?.id as string,
        summary: "Sent the dinner email",
        outcome: "completed",
        undoStatus: "available",
        createdAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        actorKind: "personalAgent",
        summary: "B private action log",
        outcome: "completed",
        undoStatus: "notApplicable",
        createdAt: now,
      },
    ]);

    await testDatabase.db.insert(notifications).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        kind: "actionResult",
        summary: "Your agent sent an email to Sam.",
        actingPersonalAgentId: ownerA.personalAgentId,
        connectedActionId: connectedActionA[0]?.id as string,
        createdAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        kind: "system",
        summary: "B private notification",
        createdAt: now,
      },
    ]);

    await testDatabase.db.insert(paymentMethods).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        provider: "stripe",
        providerReference: "SENTINEL_PAYMENT_PROVIDER_REF_A",
        label: "Visa 4242",
        brand: "Visa",
        last4: "4242",
        isDefault: true,
        status: "active",
        connectedAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        provider: "stripe",
        providerReference: "SENTINEL_PAYMENT_PROVIDER_REF_B",
        label: "B Mastercard",
        brand: "Mastercard",
        last4: "4444",
        isDefault: false,
        status: "active",
        connectedAt: now,
        updatedAt: now,
      },
    ]);

    const modelUsageA = await testDatabase.db
      .insert(modelUsageRecords)
      .values({
        id: randomUUID(),
        featureId: "FEAT-003",
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        ownerSessionId: sessionIdA,
        provider: "OpenCode Go",
        modelVersion: "Muse Ember 1.1",
        inputTokens: 120,
        outputTokens: 45,
        costMinor: 3,
        costCurrency: "USD",
        createdAt: now,
      })
      .returning();
    await testDatabase.db.insert(modelUsageRecords).values([
      {
        id: randomUUID(),
        featureId: "FEAT-003",
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        provider: "OpenCode Go",
        modelVersion: "Muse Ember 1.1",
        inputTokens: 10,
        outputTokens: 5,
        costMinor: 1,
        costCurrency: "USD",
        createdAt: now,
      },
      {
        id: randomUUID(),
        featureId: "FEAT-005",
        provider: "OpenCode Go",
        modelVersion: "Muse Ember 1.1",
        inputTokens: 1,
        outputTokens: 1,
        costMinor: 1,
        costCurrency: "USD",
        createdAt: now,
      },
    ]);

    await testDatabase.db.insert(deviceRegistrations).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        platform: "ios",
        pushToken: "SENTINEL_PUSH_TOKEN_A",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    // Start an email change so a private email-change code artifact exists
    // while the export is generated; the artifact must never be exported.
    await apiRequest(stack.app, "POST", "/account/email-change", {
      token: ownerA.token,
      body: { email: "pending-a2@example.test" },
    });

    const accessRequest = await createPrivacyRequest(stack, ownerA.token, "access");
    expect(accessRequest.status).toBe(201);
    const exportRequest = await createPrivacyRequest(stack, ownerA.token, "export");
    expect(exportRequest.status).toBe(201);
    const exportRequestId = asRecord(exportRequest.body)["id"] as string;
    await completeRequest(exportRequestId);
    const ownerBExport = await createPrivacyRequest(stack, ownerB.token, "export");
    const ownerBExportId = asRecord(ownerBExport.body)["id"] as string;
    await completeRequest(ownerBExportId);

    const download = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: ownerA.token },
    );
    expect(download.status).toBe(200);
    expect(download.headers.get("content-type") ?? "").toMatch(/^application\/json/);
    expect(download.headers.get("content-disposition")).toBe(
      `attachment; filename="envoy-export-${exportRequestId}.json"`,
    );
    const rawText = download.text;
    for (const sentinel of EXCLUDED_SENTINELS) {
      expect(rawText).not.toContain(sentinel);
    }
    const payload = JSON.parse(rawText) as Record<string, unknown>;
    expect(Object.keys(payload).sort()).toEqual(ENVELOPE_KEYS);

    const keys = collectKeys(payload);
    for (const forbiddenKey of [
      "secretReference",
      "providerReference",
      "pushToken",
      "codeHash",
      "accessTokenHash",
      "refreshTokenHash",
      "password",
      "credentialVerifier",
    ]) {
      expect(keys.has(forbiddenKey)).toBe(false);
    }

    expect(payload["exportedAt"]).toBe(now.toISOString());
    const account = payload["account"] as Record<string, unknown>;
    expect(account["id"]).toBe(ownerA.accountId);
    expect(account["externalSubjectId"]).toBe(ownerA.externalSubjectId);
    expect(account["email"]).toBe("owner-a@example.test");
    expect(account["pendingEmail"]).toBe("pending-a2@example.test");
    expect(account["displayName"]).toBe(ownerA.displayName);

    const personalAgent = payload["personalAgent"] as Record<string, unknown>;
    expect(personalAgent["id"]).toBe(ownerA.personalAgentId);
    expect(personalAgent["accountId"]).toBe(ownerA.accountId);

    const ownerProfile = payload["ownerProfile"] as Record<string, unknown>;
    expect(ownerProfile["availabilityText"]).toBe("Weekdays after 6pm");
    expect(ownerProfile["preferencesText"]).toBe("Direct and brief");
    expect(ownerProfile["boundariesText"]).toBe("No purchases above 20 EUR");

    const legalAcceptances = payload["legalAcceptances"] as Record<string, unknown>[];
    expect(legalAcceptances).toHaveLength(3);
    expect(legalAcceptances.every((row) => row["accountId"] === ownerA.accountId)).toBe(true);

    const exportedFriendships = payload["friendships"] as Record<string, unknown>[];
    expect(exportedFriendships.map((row) => row["id"])).toEqual([friendshipId]);

    const exportedGroups = payload["friendGroups"] as Record<string, unknown>[];
    expect(exportedGroups.map((row) => row["id"])).toEqual([groupAId]);
    const exportedMembers = payload["friendGroupMembers"] as Record<string, unknown>[];
    expect(new Set(exportedMembers.map((row) => row["id"]))).toEqual(
      new Set(memberIds.slice(0, 3)),
    );

    const exportedOwnerSessions = payload["ownerSessions"] as Record<string, unknown>[];
    expect(exportedOwnerSessions.map((row) => row["id"])).toEqual([sessionIdA]);
    const exportedSessionMessages = payload["sessionMessages"] as Record<string, unknown>[];
    expect(exportedSessionMessages).toHaveLength(2);
    expect(exportedSessionMessages.every((row) => row["ownerSessionId"] === sessionIdA)).toBe(true);

    const exportedThreads = payload["friendThreads"] as Record<string, unknown>[];
    expect(exportedThreads.map((row) => row["id"])).toEqual([threadABId]);
    const exportedParticipants = payload["threadParticipants"] as Record<string, unknown>[];
    expect(exportedParticipants).toHaveLength(2);
    expect(exportedParticipants.every((row) => row["friendThreadId"] === threadABId)).toBe(true);
    const exportedThreadMessages = payload["threadMessages"] as Record<string, unknown>[];
    expect(exportedThreadMessages).toHaveLength(2);
    expect(exportedThreadMessages.every((row) => row["friendThreadId"] === threadABId)).toBe(true);

    const exportedMemories = payload["confirmedMemories"] as Record<string, unknown>[];
    expect(exportedMemories.map((row) => row["id"])).toEqual([memoryA[0]?.id]);

    const exportedRules = payload["policyRules"] as Record<string, unknown>[];
    expect(exportedRules).toHaveLength(1);
    expect(exportedRules[0]?.["accountId"]).toBe(ownerA.accountId);
    expect(exportedRules[0]?.["scopeType"]).toBe("allFriends");

    const exportedDesign = payload["responseDesign"] as Record<string, unknown>;
    expect(exportedDesign["instructionText"]).toBe("Keep replies short for export");
    expect(exportedDesign["accountId"]).toBe(ownerA.accountId);

    const exportedApprovals = payload["approvals"] as Record<string, unknown>[];
    expect(exportedApprovals.map((row) => row["id"])).toEqual([approvalA[0]?.id]);

    const exportedAccounts = payload["connectedAccounts"] as Record<string, unknown>[];
    expect(exportedAccounts).toHaveLength(1);
    expect(exportedAccounts[0]?.["id"]).toBe(connectedA[0]?.id);
    expect(exportedAccounts[0]?.["providerAccountLabel"]).toBe("A Gmail");
    expect("secretReference" in (exportedAccounts[0] ?? {})).toBe(false);

    const exportedActions = payload["connectedActions"] as Record<string, unknown>[];
    expect(exportedActions.map((row) => row["id"])).toEqual([connectedActionA[0]?.id]);

    const exportedLogs = payload["actionLogEntries"] as Record<string, unknown>[];
    expect(exportedLogs).toHaveLength(1);
    expect(exportedLogs[0]?.["accountId"]).toBe(ownerA.accountId);
    expect(exportedLogs[0]?.["summary"]).toBe("Sent the dinner email");

    const exportedNotifications = payload["notifications"] as Record<string, unknown>[];
    expect(exportedNotifications).toHaveLength(1);
    expect(exportedNotifications[0]?.["accountId"]).toBe(ownerA.accountId);

    const exportedReports = payload["safetyReports"] as Record<string, unknown>[];
    expect(new Set(exportedReports.map((row) => row["id"]))).toEqual(
      new Set([reportA[0]?.id, reportAboutA[0]?.id]),
    );
    expect(exportedReports.some((row) => row["id"] === reportUnrelated[0]?.id)).toBe(false);

    const exportedRequests = payload["privacyRequests"] as Record<string, unknown>[];
    expect(new Set(exportedRequests.map((row) => row["id"]))).toEqual(
      new Set([asRecord(accessRequest.body)["id"], exportRequestId]),
    );
    expect(exportedRequests.some((row) => row["id"] === ownerBExportId)).toBe(false);

    const exportedPaymentMethods = payload["paymentMethods"] as Record<string, unknown>[];
    expect(exportedPaymentMethods).toHaveLength(1);
    expect(exportedPaymentMethods[0]?.["last4"]).toBe("4242");
    expect(exportedPaymentMethods[0]?.["brand"]).toBe("Visa");
    expect("providerReference" in (exportedPaymentMethods[0] ?? {})).toBe(false);

    const exportedUsage = payload["modelUsageRecords"] as Record<string, unknown>[];
    expect(exportedUsage.map((row) => row["id"])).toEqual([modelUsageA[0]?.id]);
    expect(exportedUsage[0]?.["costMinor"]).toBe(3);

    // The design row inserted explicitly is the one exported (same id).
    expect(exportedDesign["id"]).toBe(designA[0]?.id);
    expect(ownerA.accountId).not.toBe(ownerB.accountId);
  });

  it("creates empty profile and response design records for a fresh account export", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);
    const exportRequest = await createPrivacyRequest(stack, owner.token, "export");
    const exportRequestId = asRecord(exportRequest.body)["id"] as string;
    await completeRequest(exportRequestId);

    const download = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: owner.token },
    );
    expect(download.status).toBe(200);
    const payload = JSON.parse(download.text) as Record<string, unknown>;
    const profile = payload["ownerProfile"] as Record<string, unknown>;
    expect(profile["accountId"]).toBe(owner.accountId);
    expect(profile["availabilityText"]).toBe("");
    expect(profile["preferencesText"]).toBe("");
    expect(profile["boundariesText"]).toBe("");
    const design = payload["responseDesign"] as Record<string, unknown>;
    expect(design["accountId"]).toBe(owner.accountId);
    expect(design["personalAgentId"]).toBe(owner.personalAgentId);
    expect(design["instructionText"]).toBe("");
    expect(payload["ownerSessions"]).toEqual([]);
    expect(payload["friendThreads"]).toEqual([]);
    expect((payload["legalAcceptances"] as unknown[]).length).toBe(3);
    expect((payload["privacyRequests"] as unknown[]).length).toBe(1);

    const storedProfile = await testDatabase.db
      .select()
      .from(ownerProfiles)
      .where(eq(ownerProfiles.accountId, owner.accountId));
    expect(storedProfile).toHaveLength(1);
  });

  it("writes a tamper-evident private audit record on export download without exporting it", async () => {
    const stack = newStack();
    const owner = await signUpOwner(stack);
    const other = await signUpOwner(stack);
    const exportRequest = await createPrivacyRequest(stack, owner.token, "export");
    const exportRequestId = asRecord(exportRequest.body)["id"] as string;

    const notReady = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: owner.token },
    );
    expect(notReady.status).toBe(409);
    expect(await stack.privacyService.auditStore.list()).toEqual([]);

    await completeRequest(exportRequestId);
    const download = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: owner.token, correlationId: "privacy-export-audit-corr" },
    );
    expect(download.status).toBe(200);
    const payload = JSON.parse(download.text) as Record<string, unknown>;
    expect(Object.keys(payload).sort()).toEqual(ENVELOPE_KEYS);

    const records = await stack.privacyService.auditStore.list();
    expect(records).toHaveLength(1);
    expect(records[0]).toMatchObject({
      sequence: 1,
      eventType: "privacy_export_download",
      actor: owner.accountId,
      actorKind: "owner",
      accountId: owner.accountId,
      privacyRequestId: exportRequestId,
      timestamp: stack.clock.now().toISOString(),
      correlationId: "privacy-export-audit-corr",
    });
    expect(records[0]?.previousHash).toBe("0".repeat(64));
    expect(records[0]?.hash).toMatch(/^[a-f0-9]{64}$/);
    expect(await stack.privacyService.auditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: 1,
    });
    expect(download.text).not.toContain("privacy_export_download");
    expect(download.text).not.toContain(records[0]?.hash ?? "");
    expect(payload).not.toHaveProperty("auditRecords");
    expect(payload).not.toHaveProperty("auditLog");

    const foreignDownload = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: other.token },
    );
    expect(foreignDownload.status).toBe(404);
    expect(await stack.privacyService.auditStore.list()).toHaveLength(1);

    const secondDownload = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: owner.token, correlationId: "privacy-export-audit-corr-2" },
    );
    expect(secondDownload.status).toBe(200);
    const chained = await stack.privacyService.auditStore.list();
    expect(chained).toHaveLength(2);
    expect(chained[1]?.sequence).toBe(2);
    expect(chained[1]?.previousHash).toBe(chained[0]?.hash);
    expect(chained[1]?.privacyRequestId).toBe(exportRequestId);
    expect(await stack.privacyService.auditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: 2,
    });
  });

  it("uses the durable Postgres audit store by default, stays injectable, and retains records after account deletion (NFR-019, NFR-033)", async () => {
    const defaultStack = newStack();
    expect(defaultStack.privacyService.auditStore).toBeInstanceOf(PostgresAuditLogStore);
    const owner = await signUpOwner(defaultStack);
    const exportRequest = await createPrivacyRequest(defaultStack, owner.token, "export");
    const exportRequestId = asRecord(exportRequest.body)["id"] as string;
    await completeRequest(exportRequestId);
    const download = await apiRequest(
      defaultStack.app,
      "GET",
      `/account/privacy-requests/${exportRequestId}/export`,
      { token: owner.token, correlationId: "privacy-export-retention-corr" },
    );
    expect(download.status).toBe(200);
    const exportedText = download.text;
    const recordsBeforeDelete = await defaultStack.privacyService.auditStore.list({
      accountId: owner.accountId,
    });
    expect(recordsBeforeDelete).toHaveLength(1);
    expect(exportedText).not.toContain(recordsBeforeDelete[0]?.hash ?? "");
    expect(exportedText).not.toContain("privacy_export_download");

    const deleted = await apiRequest(defaultStack.app, "DELETE", "/account", {
      token: owner.token,
    });
    expect(deleted.status).toBe(204);

    // NFR-033: private audit records are retained, not cascaded with the account.
    const recordsAfterDelete = await defaultStack.privacyService.auditStore.list({
      accountId: owner.accountId,
    });
    expect(recordsAfterDelete).toEqual(recordsBeforeDelete);
    expect(await defaultStack.privacyService.auditStore.verifyChain()).toEqual({
      valid: true,
      recordCount: recordsAfterDelete.length,
    });

    const injected = new InMemoryAuditLogStore();
    const injectedStack = context.createStack({ auditStore: injected });
    const injectedOwner = await signUpOwner(injectedStack);
    const injectedRequest = await createPrivacyRequest(
      injectedStack,
      injectedOwner.token,
      "export",
    );
    const injectedRequestId = asRecord(injectedRequest.body)["id"] as string;
    await completeRequest(injectedRequestId);
    const injectedDownload = await apiRequest(
      injectedStack.app,
      "GET",
      `/account/privacy-requests/${injectedRequestId}/export`,
      { token: injectedOwner.token },
    );
    expect(injectedDownload.status).toBe(200);
    expect(await injected.list()).toHaveLength(1);
    // The injected store must not write to the default Postgres store.
    expect(
      await testDatabase.db
        .select()
        .from(auditRecords)
        .where(eq(auditRecords.accountId, injectedOwner.accountId)),
    ).toHaveLength(0);
  });

  it("returns owner-scoped 404 and non-ready 409 without mutating request status", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack);
    const ownerB = await signUpOwner(stack);

    const openExport = await createPrivacyRequest(stack, ownerA.token, "export");
    const openExportId = asRecord(openExport.body)["id"] as string;

    const notReady = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${openExportId}/export`,
      { token: ownerA.token },
    );
    expect(notReady.status).toBe(409);
    const stillOpen = await testDatabase.db
      .select()
      .from(privacyRequests)
      .where(eq(privacyRequests.id, openExportId));
    expect(stillOpen[0]?.status).toBe("open");

    const accessRequest = await createPrivacyRequest(stack, ownerA.token, "access");
    const accessId = asRecord(accessRequest.body)["id"] as string;
    await completeRequest(accessId);
    const nonExport = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${accessId}/export`,
      { token: ownerA.token },
    );
    expect(nonExport.status).toBe(409);

    await completeRequest(openExportId);
    const foreign = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${openExportId}/export`,
      { token: ownerB.token },
    );
    expect(foreign.status).toBe(404);
    const missing = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${randomUUID()}/export`,
      { token: ownerA.token },
    );
    expect(missing.status).toBe(404);
    expect(
      (await apiRequest(stack.app, "GET", `/account/privacy-requests/${openExportId}/export`)).status,
    ).toBe(401);

    const ownerC = await signUpOwner(stack);
    const unavailableRequest = await createPrivacyRequest(stack, ownerC.token, "export");
    const unavailableId = asRecord(unavailableRequest.body)["id"] as string;
    await completeRequest(unavailableId);
    await testDatabase.db
      .delete(personalAgents)
      .where(eq(personalAgents.accountId, ownerC.accountId));

    const unavailable = await apiRequest(
      stack.app,
      "GET",
      `/account/privacy-requests/${unavailableId}/export`,
      { token: ownerC.token },
    );
    expect(unavailable.status).toBe(409);
    const row = await testDatabase.db
      .select()
      .from(privacyRequests)
      .where(eq(privacyRequests.id, unavailableId));
    expect(row[0]?.status).toBe("completed");
  });
});

}
