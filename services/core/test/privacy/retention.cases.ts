import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";
import { describe, expect, it } from "vitest";

import {
  accounts,
  accountSessions,
  actionLogEntries,
  approvalRequests,
  confirmedMemories,
  connectedAccounts,
  deviceRegistrations,
  friendGroupMembers,
  friendGroups,
  friendThreads,
  friendships,
  legalAcceptances,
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
  threadParticipants,
} from "../../src/db/schema.js";
import {
  apiRequest,
  asRecord,
  signUpOwner,
  type SelfServiceStack,
  type SelfServiceTestContext,
} from "../accounts/self-service/helpers.js";

export function registerAccountDeletionRetentionTests(
  context: SelfServiceTestContext,
): void {
const testDatabase = { get db() { return context.db.db; } };

function newStack(): SelfServiceStack {
  return context.createStack({
    emailChangeCodeGenerator: () => "123456",
  });
}

describe("account deletion retention", () => {
  it("applies immediate NFR retention rules, keeps retained records, and leaves other owners untouched", async () => {
    const stack = newStack();
    const ownerA = await signUpOwner(stack, { email: "delete-a@example.test" });
    const ownerB = await signUpOwner(stack, { email: "keep-b@example.test" });
    const now = stack.clock.now();

    await apiRequest(stack.app, "PUT", "/account/profile", {
      token: ownerA.token,
      body: {
        availabilityText: "A availability",
        preferencesText: "A preferences",
        boundariesText: "A boundaries",
      },
    });
    await apiRequest(stack.app, "PUT", "/account/profile", {
      token: ownerB.token,
      body: {
        availabilityText: "B availability",
        preferencesText: "B preferences",
        boundariesText: "B boundaries",
      },
    });

    await testDatabase.db.insert(responseDesigns).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        instructionText: "A response design",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        instructionText: "B response design",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const sessionA = await testDatabase.db
      .insert(ownerSessions)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        title: "A session",
        previewText: "A preview",
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    const sessionB = await testDatabase.db
      .insert(ownerSessions)
      .values({
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        title: "B session",
        previewText: "B preview",
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    await testDatabase.db.insert(sessionMessages).values([
      {
        id: randomUUID(),
        ownerSessionId: sessionA[0]?.id as string,
        senderKind: "owner",
        senderAccountId: ownerA.accountId,
        body: "A session message",
        createdAt: now,
      },
      {
        id: randomUUID(),
        ownerSessionId: sessionB[0]?.id as string,
        senderKind: "owner",
        senderAccountId: ownerB.accountId,
        body: "B session message",
        createdAt: now,
      },
    ]);

    const thread = await testDatabase.db
      .insert(friendThreads)
      .values({
        id: randomUUID(),
        purpose: "Shared thread",
        status: "active",
        negotiationStatus: "confirmed",
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    const threadId = thread[0]?.id as string;
    await testDatabase.db.insert(threadParticipants).values([
      {
        id: randomUUID(),
        friendThreadId: threadId,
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
        friendThreadId: threadId,
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        joiningStatus: "confirmed",
        controlMode: "agentActive",
        confirmedAt: now,
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const aFirst = ownerA.accountId.localeCompare(ownerB.accountId) < 0;
    const friendshipId = randomUUID();
    await testDatabase.db.insert(friendships).values({
      id: friendshipId,
      accountAId: aFirst ? ownerA.accountId : ownerB.accountId,
      accountBId: aFirst ? ownerB.accountId : ownerA.accountId,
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
        name: "A group",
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
    await testDatabase.db.insert(friendGroupMembers).values([
      {
        id: randomUUID(),
        friendGroupId: groupA[0]?.id as string,
        memberAccountId: ownerB.accountId,
        createdAt: now,
      },
      {
        id: randomUUID(),
        friendGroupId: groupB[0]?.id as string,
        memberAccountId: ownerA.accountId,
        createdAt: now,
      },
      {
        id: randomUUID(),
        friendGroupId: groupB[0]?.id as string,
        memberAccountId: ownerB.accountId,
        createdAt: now,
      },
    ]);

    await testDatabase.db.insert(confirmedMemories).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        label: "A memory",
        detailText: "A memory text",
        status: "active",
        confirmedAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        label: "B memory",
        detailText: "B memory text",
        status: "active",
        confirmedAt: now,
        updatedAt: now,
      },
    ]);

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
        scopeType: "allFriends",
        effect: "allow",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    const connectedA = await testDatabase.db
      .insert(connectedAccounts)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        provider: "google",
        providerAccountLabel: "A Gmail",
        externalAccountId: "ext-a",
        secretReference: "A_CONNECTED_SECRET_SENTINEL",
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
        provider: "google",
        providerAccountLabel: "B Gmail",
        externalAccountId: "ext-b",
        secretReference: "B_CONNECTED_SECRET_SENTINEL",
        status: "connected",
        connectedAt: now,
        updatedAt: now,
      })
      .returning();

    const paymentA = await testDatabase.db
      .insert(paymentMethods)
      .values({
        id: randomUUID(),
        accountId: ownerA.accountId,
        provider: "stripe",
        providerReference: "A_PAYMENT_REF_SENTINEL",
        label: "A Visa",
        brand: "Visa",
        last4: "4242",
        isDefault: true,
        status: "active",
        connectedAt: now,
        updatedAt: now,
      })
      .returning();
    const paymentB = await testDatabase.db
      .insert(paymentMethods)
      .values({
        id: randomUUID(),
        accountId: ownerB.accountId,
        provider: "stripe",
        providerReference: "B_PAYMENT_REF_SENTINEL",
        label: "B Visa",
        brand: "Visa",
        last4: "4444",
        isDefault: true,
        status: "active",
        connectedAt: now,
        updatedAt: now,
      })
      .returning();

    await testDatabase.db.insert(deviceRegistrations).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        platform: "ios",
        pushToken: "A_PUSH_TOKEN_SENTINEL",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        platform: "android",
        pushToken: "B_PUSH_TOKEN_SENTINEL",
        status: "active",
        createdAt: now,
        updatedAt: now,
      },
    ]);

    await testDatabase.db.insert(approvalRequests).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "A approval",
        counterpartyLabel: "Shop",
        status: "pending",
        createdAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        actionCategory: "purchases",
        actionType: "purchase",
        actionSummary: "B approval",
        counterpartyLabel: "Shop",
        status: "pending",
        createdAt: now,
      },
    ]);
    await testDatabase.db.insert(actionLogEntries).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        actorKind: "personalAgent",
        summary: "A action log",
        outcome: "completed",
        undoStatus: "notApplicable",
        createdAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        personalAgentId: ownerB.personalAgentId,
        actorKind: "personalAgent",
        summary: "B action log",
        outcome: "completed",
        undoStatus: "notApplicable",
        createdAt: now,
      },
    ]);
    await testDatabase.db.insert(safetyReports).values([
      {
        id: randomUUID(),
        reporterAccountId: ownerA.accountId,
        reasonCode: "spam",
        status: "open",
        createdAt: now,
      },
      {
        id: randomUUID(),
        reporterAccountId: ownerB.accountId,
        reasonCode: "spam",
        status: "open",
        createdAt: now,
      },
    ]);
    await testDatabase.db.insert(notifications).values([
      {
        id: randomUUID(),
        accountId: ownerA.accountId,
        kind: "system",
        summary: "A_NOTIFICATION_CONTENT_SENTINEL",
        createdAt: now,
      },
      {
        id: randomUUID(),
        accountId: ownerB.accountId,
        kind: "system",
        summary: "B notification",
        createdAt: now,
      },
    ]);
    await testDatabase.db.insert(modelUsageRecords).values([
      {
        id: randomUUID(),
        featureId: "FEAT-003",
        accountId: ownerA.accountId,
        personalAgentId: ownerA.personalAgentId,
        provider: "OpenCode Go",
        modelVersion: "Muse Ember 1.1",
        inputTokens: 10,
        outputTokens: 5,
        costMinor: 1,
        costCurrency: "USD",
        createdAt: now,
      },
    ]);
    const privacyRequest = await apiRequest(stack.app, "POST", "/account/privacy-requests", {
      token: ownerA.token,
      body: { requestType: "export" },
    });
    const privacyRequestId = asRecord(privacyRequest.body)["id"] as string;
    await apiRequest(stack.app, "POST", "/account/email-change", {
      token: ownerA.token,
      body: { email: "pending-delete@example.test" },
    });
    expect(await stack.emailChangeCodes.find(ownerA.accountId, now)).not.toBeNull();

    const deleted = await apiRequest(stack.app, "DELETE", "/account", { token: ownerA.token });
    expect(deleted.status).toBe(204);

    // Account, agent, and sessions.
    const accountA = (
      await testDatabase.db.select().from(accounts).where(eq(accounts.id, ownerA.accountId))
    )[0];
    expect(accountA?.status).toBe("deleted");
    const accountB = (
      await testDatabase.db.select().from(accounts).where(eq(accounts.id, ownerB.accountId))
    )[0];
    expect(accountB?.status).toBe("active");

    const agentA = (
      await testDatabase.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, ownerA.accountId))
    )[0];
    expect(agentA?.status).toBe("paused");
    const agentB = (
      await testDatabase.db
        .select()
        .from(personalAgents)
        .where(eq(personalAgents.accountId, ownerB.accountId))
    )[0];
    expect(agentB?.status).toBe("active");

    const sessionsA = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, ownerA.accountId));
    expect(sessionsA.length).toBeGreaterThan(0);
    expect(sessionsA.every((row) => row.status === "revoked")).toBe(true);
    expect(sessionsA.every((row) => row.revokedAt?.toISOString() === now.toISOString())).toBe(true);
    const sessionsB = await testDatabase.db
      .select()
      .from(accountSessions)
      .where(eq(accountSessions.accountId, ownerB.accountId));
    expect(sessionsB.every((row) => row.status === "active")).toBe(true);
    expect((await apiRequest(stack.app, "GET", "/account", { token: ownerA.token })).status).toBe(401);

    // Devices: push token deleted immediately (NFR-044).
    const deviceA = (
      await testDatabase.db
        .select()
        .from(deviceRegistrations)
        .where(eq(deviceRegistrations.accountId, ownerA.accountId))
    )[0];
    expect(deviceA?.status).toBe("revoked");
    expect(deviceA?.pushToken).toBe(`revoked:${deviceA?.id}`);
    const deviceB = (
      await testDatabase.db
        .select()
        .from(deviceRegistrations)
        .where(eq(deviceRegistrations.accountId, ownerB.accountId))
    )[0];
    expect(deviceB?.status).toBe("active");
    expect(deviceB?.pushToken).toBe("B_PUSH_TOKEN_SENTINEL");

    // Connected accounts and payment methods: references scrubbed (NFR-034, NFR-042).
    const connectedRowA = (
      await testDatabase.db
        .select()
        .from(connectedAccounts)
        .where(eq(connectedAccounts.accountId, ownerA.accountId))
    )[0];
    expect(connectedRowA?.status).toBe("revoked");
    expect(connectedRowA?.revokedAt?.toISOString()).toBe(now.toISOString());
    expect(connectedRowA?.secretReference).toBe(`revoked:${connectedA[0]?.id}`);
    expect(connectedRowA?.secretReference).not.toContain("A_CONNECTED_SECRET_SENTINEL");
    const connectedRowB = (
      await testDatabase.db
        .select()
        .from(connectedAccounts)
        .where(eq(connectedAccounts.accountId, ownerB.accountId))
    )[0];
    expect(connectedRowB?.status).toBe("connected");
    expect(connectedRowB?.secretReference).toBe("B_CONNECTED_SECRET_SENTINEL");
    expect(connectedRowB?.id).toBe(connectedB[0]?.id);

    const paymentRowA = (
      await testDatabase.db
        .select()
        .from(paymentMethods)
        .where(eq(paymentMethods.accountId, ownerA.accountId))
    )[0];
    expect(paymentRowA?.status).toBe("revoked");
    expect(paymentRowA?.revokedAt?.toISOString()).toBe(now.toISOString());
    expect(paymentRowA?.providerReference).toBe(`revoked:${paymentA[0]?.id}`);
    expect(paymentRowA?.providerReference).not.toContain("A_PAYMENT_REF_SENTINEL");
    const paymentRowB = (
      await testDatabase.db
        .select()
        .from(paymentMethods)
        .where(eq(paymentMethods.accountId, ownerB.accountId))
    )[0];
    expect(paymentRowB?.status).toBe("active");
    expect(paymentRowB?.providerReference).toBe("B_PAYMENT_REF_SENTINEL");
    expect(paymentRowB?.id).toBe(paymentB[0]?.id);

    // Deleted categories (NFR-028, NFR-030, NFR-032, NFR-041).
    expect(
      await testDatabase.db
        .select()
        .from(ownerProfiles)
        .where(eq(ownerProfiles.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(ownerProfiles)
        .where(eq(ownerProfiles.accountId, ownerB.accountId)),
    ).toHaveLength(1);

    expect(
      await testDatabase.db
        .select()
        .from(ownerSessions)
        .where(eq(ownerSessions.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(sessionMessages)
        .where(eq(sessionMessages.ownerSessionId, sessionA[0]?.id as string)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(ownerSessions)
        .where(eq(ownerSessions.accountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(sessionMessages)
        .where(eq(sessionMessages.ownerSessionId, sessionB[0]?.id as string)),
    ).toHaveLength(1);

    expect(
      await testDatabase.db
        .select()
        .from(confirmedMemories)
        .where(eq(confirmedMemories.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(confirmedMemories)
        .where(eq(confirmedMemories.accountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(policyRules)
        .where(eq(policyRules.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(policyRules)
        .where(eq(policyRules.accountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(responseDesigns)
        .where(eq(responseDesigns.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(responseDesigns)
        .where(eq(responseDesigns.accountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(friendGroups)
        .where(eq(friendGroups.ownerAccountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(friendGroups)
        .where(eq(friendGroups.ownerAccountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, groupA[0]?.id as string)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.memberAccountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, groupB[0]?.id as string)),
    ).toHaveLength(1);

    // NFR-029 friendship withdrawal and NFR-031 thread participation.
    const friendship = (
      await testDatabase.db.select().from(friendships).where(eq(friendships.id, friendshipId))
    )[0];
    expect(friendship?.status).toBe("withdrawn");
    if (aFirst) {
      expect(friendship?.accountAConsentStatus).toBe("withdrawn");
      expect(friendship?.accountBConsentStatus).toBe("consented");
    } else {
      expect(friendship?.accountBConsentStatus).toBe("withdrawn");
      expect(friendship?.accountAConsentStatus).toBe("consented");
    }
    const participants = await testDatabase.db
      .select()
      .from(threadParticipants)
      .where(eq(threadParticipants.friendThreadId, threadId));
    const participantA = participants.find((row) => row.accountId === ownerA.accountId);
    const participantB = participants.find((row) => row.accountId === ownerB.accountId);
    expect(participantA?.joiningStatus).toBe("left");
    expect(participantB?.joiningStatus).toBe("confirmed");

    // NFR-040: notification content is deleted on account deletion, while the
    // other owner's notifications remain intact.
    expect(
      await testDatabase.db
        .select()
        .from(notifications)
        .where(eq(notifications.accountId, ownerA.accountId)),
    ).toHaveLength(0);
    expect(
      await testDatabase.db
        .select()
        .from(notifications)
        .where(eq(notifications.accountId, ownerB.accountId)),
    ).toHaveLength(1);
    expect(JSON.stringify(await testDatabase.db.select().from(notifications))).not.toContain(
      "A_NOTIFICATION_CONTENT_SENTINEL",
    );

    // Retained categories (NFR-033, NFR-035, NFR-043) and private artifact purge (NFR-048).
    expect(
      await testDatabase.db
        .select()
        .from(privacyRequests)
        .where(eq(privacyRequests.id, privacyRequestId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(actionLogEntries)
        .where(eq(actionLogEntries.accountId, ownerA.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(approvalRequests)
        .where(eq(approvalRequests.accountId, ownerA.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(safetyReports)
        .where(eq(safetyReports.reporterAccountId, ownerA.accountId)),
    ).toHaveLength(1);
    expect(
      await testDatabase.db
        .select()
        .from(legalAcceptances)
        .where(eq(legalAcceptances.accountId, ownerA.accountId)),
    ).toHaveLength(3);
    expect(
      await testDatabase.db
        .select()
        .from(modelUsageRecords)
        .where(eq(modelUsageRecords.accountId, ownerA.accountId)),
    ).toHaveLength(1);
    expect(await stack.emailChangeCodes.find(ownerA.accountId, now)).toBeNull();
  });
});

}
