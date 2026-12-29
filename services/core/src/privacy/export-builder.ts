import { randomUUID } from "node:crypto";

import { asc, eq, inArray, or } from "drizzle-orm";

import {
  accounts,
  actionLogEntries,
  approvalRequests,
  confirmedMemories,
  connectedAccounts,
  connectedActions,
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
  threadMessages,
  threadParticipants,
} from "../db/schema.js";
import {
  projectExportAccount,
  projectExportActionLogEntry,
  projectExportApproval,
  projectExportConfirmedMemory,
  projectExportConnectedAccount,
  projectExportConnectedAction,
  projectExportFriendGroup,
  projectExportFriendGroupMember,
  projectExportFriendThread,
  projectExportFriendship,
  projectExportLegalAcceptance,
  projectExportModelUsageRecord,
  projectExportNotification,
  projectExportOwnerProfile,
  projectExportOwnerSession,
  projectExportPaymentMethod,
  projectExportPersonalAgent,
  projectExportPolicyRule,
  projectExportPrivacyRequest,
  projectExportResponseDesign,
  projectExportSafetyReport,
  projectExportSessionMessage,
  projectExportThreadMessage,
  projectExportThreadParticipant,
} from "./projections.js";
import {
  PrivacyExportUnavailableError,
  type PrivacyDatabase,
} from "./types.js";

/** Transport-only PrivacyExport envelope delivered by C-017 (FEAT-014). */
export interface PrivacyExportEnvelope {
  readonly exportedAt: string;
  readonly account: Record<string, unknown>;
  readonly personalAgent: Record<string, unknown>;
  readonly ownerProfile: Record<string, unknown>;
  readonly legalAcceptances: readonly Record<string, unknown>[];
  readonly friendships: readonly Record<string, unknown>[];
  readonly friendGroups: readonly Record<string, unknown>[];
  readonly friendGroupMembers: readonly Record<string, unknown>[];
  readonly ownerSessions: readonly Record<string, unknown>[];
  readonly sessionMessages: readonly Record<string, unknown>[];
  readonly friendThreads: readonly Record<string, unknown>[];
  readonly threadParticipants: readonly Record<string, unknown>[];
  readonly threadMessages: readonly Record<string, unknown>[];
  readonly confirmedMemories: readonly Record<string, unknown>[];
  readonly policyRules: readonly Record<string, unknown>[];
  readonly responseDesign: Record<string, unknown>;
  readonly approvals: readonly Record<string, unknown>[];
  readonly connectedAccounts: readonly Record<string, unknown>[];
  readonly connectedActions: readonly Record<string, unknown>[];
  readonly actionLogEntries: readonly Record<string, unknown>[];
  readonly notifications: readonly Record<string, unknown>[];
  readonly safetyReports: readonly Record<string, unknown>[];
  readonly privacyRequests: readonly Record<string, unknown>[];
  readonly paymentMethods: readonly Record<string, unknown>[];
  readonly modelUsageRecords: readonly Record<string, unknown>[];
}

/**
 * Assemble the completed privacy export for one owner (C-017, FEAT-014).
 *
 * Every query is scoped to `accountId`. Provider secrets, credential
 * material, payment provider references, push tokens, and short-lived
 * authentication artifacts are never selected into the envelope: the
 * ConnectedAccount and PaymentMethod projections omit their provider
 * references and DeviceRegistration/AccountSession are not export categories.
 *
 * The single OwnerProfile and ResponseDesign records are created with empty
 * values when a new account has not saved them yet so the frozen PrivacyExport
 * envelope always carries its required object categories.
 */
export async function buildPrivacyExport(
  executor: PrivacyDatabase,
  accountId: string,
  now: Date,
): Promise<PrivacyExportEnvelope> {
  const [account] = await executor
    .select()
    .from(accounts)
    .where(eq(accounts.id, accountId))
    .limit(1);
  if (account === undefined) {
    throw new PrivacyExportUnavailableError();
  }

  const [personalAgent] = await executor
    .select()
    .from(personalAgents)
    .where(eq(personalAgents.accountId, accountId))
    .limit(1);
  if (personalAgent === undefined) {
    throw new PrivacyExportUnavailableError();
  }

  let [ownerProfile] = await executor
    .select()
    .from(ownerProfiles)
    .where(eq(ownerProfiles.accountId, accountId))
    .limit(1);
  if (ownerProfile === undefined) {
    await executor
      .insert(ownerProfiles)
      .values({
        id: randomUUID(),
        accountId,
        availabilityText: "",
        preferencesText: "",
        boundariesText: "",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoNothing({ target: ownerProfiles.accountId });
    [ownerProfile] = await executor
      .select()
      .from(ownerProfiles)
      .where(eq(ownerProfiles.accountId, accountId))
      .limit(1);
  }
  if (ownerProfile === undefined) {
    throw new PrivacyExportUnavailableError();
  }

  let [responseDesign] = await executor
    .select()
    .from(responseDesigns)
    .where(eq(responseDesigns.accountId, accountId))
    .limit(1);
  if (responseDesign === undefined) {
    await executor
      .insert(responseDesigns)
      .values({
        id: randomUUID(),
        accountId,
        personalAgentId: personalAgent.id,
        instructionText: "",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoNothing();
    [responseDesign] = await executor
      .select()
      .from(responseDesigns)
      .where(eq(responseDesigns.accountId, accountId))
      .limit(1);
  }
  if (responseDesign === undefined) {
    throw new PrivacyExportUnavailableError();
  }

  const legalAcceptanceRows = await executor
    .select()
    .from(legalAcceptances)
    .where(eq(legalAcceptances.accountId, accountId))
    .orderBy(asc(legalAcceptances.createdAt), asc(legalAcceptances.id));

  const friendshipRows = await executor
    .select()
    .from(friendships)
    .where(
      or(
        eq(friendships.accountAId, accountId),
        eq(friendships.accountBId, accountId),
      ),
    )
    .orderBy(asc(friendships.createdAt), asc(friendships.id));

  const friendGroupRows = await executor
    .select()
    .from(friendGroups)
    .where(eq(friendGroups.ownerAccountId, accountId))
    .orderBy(asc(friendGroups.createdAt), asc(friendGroups.id));
  const ownedGroupIds = friendGroupRows.map((row) => row.id);
  const groupMembersById = new Map<string, (typeof friendGroupMembers.$inferSelect)>();
  if (ownedGroupIds.length > 0) {
    const ownedMembers = await executor
      .select()
      .from(friendGroupMembers)
      .where(inArray(friendGroupMembers.friendGroupId, ownedGroupIds));
    for (const member of ownedMembers) {
      groupMembersById.set(member.id, member);
    }
  }
  const ownMemberships = await executor
    .select()
    .from(friendGroupMembers)
    .where(eq(friendGroupMembers.memberAccountId, accountId));
  for (const member of ownMemberships) {
    groupMembersById.set(member.id, member);
  }
  const friendGroupMemberRows = [...groupMembersById.values()].sort((left, right) => {
    const byTime = left.createdAt.getTime() - right.createdAt.getTime();
    return byTime !== 0 ? byTime : left.id.localeCompare(right.id);
  });

  const ownerSessionRows = await executor
    .select()
    .from(ownerSessions)
    .where(eq(ownerSessions.accountId, accountId))
    .orderBy(asc(ownerSessions.createdAt), asc(ownerSessions.id));
  const ownerSessionIds = ownerSessionRows.map((row) => row.id);
  const sessionMessageRows =
    ownerSessionIds.length === 0
      ? []
      : await executor
          .select()
          .from(sessionMessages)
          .where(inArray(sessionMessages.ownerSessionId, ownerSessionIds))
          .orderBy(asc(sessionMessages.createdAt), asc(sessionMessages.id));

  const ownThreadParticipation = await executor
    .select({ friendThreadId: threadParticipants.friendThreadId })
    .from(threadParticipants)
    .where(eq(threadParticipants.accountId, accountId));
  const threadIds = [...new Set(ownThreadParticipation.map((row) => row.friendThreadId))].sort();
  const friendThreadRows =
    threadIds.length === 0
      ? []
      : await executor
          .select()
          .from(friendThreads)
          .where(inArray(friendThreads.id, threadIds))
          .orderBy(asc(friendThreads.createdAt), asc(friendThreads.id));
  const threadParticipantRows =
    threadIds.length === 0
      ? []
      : await executor
          .select()
          .from(threadParticipants)
          .where(inArray(threadParticipants.friendThreadId, threadIds))
          .orderBy(asc(threadParticipants.createdAt), asc(threadParticipants.id));
  const threadMessageRows =
    threadIds.length === 0
      ? []
      : await executor
          .select()
          .from(threadMessages)
          .where(inArray(threadMessages.friendThreadId, threadIds))
          .orderBy(asc(threadMessages.createdAt), asc(threadMessages.id));

  const confirmedMemoryRows = await executor
    .select()
    .from(confirmedMemories)
    .where(eq(confirmedMemories.accountId, accountId))
    .orderBy(asc(confirmedMemories.confirmedAt), asc(confirmedMemories.id));

  const policyRuleRows = await executor
    .select()
    .from(policyRules)
    .where(eq(policyRules.accountId, accountId))
    .orderBy(asc(policyRules.createdAt), asc(policyRules.id));

  const approvalRows = await executor
    .select()
    .from(approvalRequests)
    .where(eq(approvalRequests.accountId, accountId))
    .orderBy(asc(approvalRequests.createdAt), asc(approvalRequests.id));

  const connectedAccountRows = await executor
    .select()
    .from(connectedAccounts)
    .where(eq(connectedAccounts.accountId, accountId))
    .orderBy(asc(connectedAccounts.connectedAt), asc(connectedAccounts.id));
  const connectedAccountIds = connectedAccountRows.map((row) => row.id);
  const connectedActionRows = await executor
    .select()
    .from(connectedActions)
    .where(
      connectedAccountIds.length === 0
        ? eq(connectedActions.personalAgentId, personalAgent.id)
        : or(
            inArray(connectedActions.connectedAccountId, connectedAccountIds),
            eq(connectedActions.personalAgentId, personalAgent.id),
          ),
    )
    .orderBy(asc(connectedActions.createdAt), asc(connectedActions.id));

  const actionLogRows = await executor
    .select()
    .from(actionLogEntries)
    .where(eq(actionLogEntries.accountId, accountId))
    .orderBy(asc(actionLogEntries.createdAt), asc(actionLogEntries.id));

  const notificationRows = await executor
    .select()
    .from(notifications)
    .where(eq(notifications.accountId, accountId))
    .orderBy(asc(notifications.createdAt), asc(notifications.id));

  const safetyReportRows = await executor
    .select()
    .from(safetyReports)
    .where(
      or(
        eq(safetyReports.reporterAccountId, accountId),
        eq(safetyReports.reportedAccountId, accountId),
      ),
    )
    .orderBy(asc(safetyReports.createdAt), asc(safetyReports.id));

  const privacyRequestRows = await executor
    .select()
    .from(privacyRequests)
    .where(eq(privacyRequests.accountId, accountId))
    .orderBy(asc(privacyRequests.requestedAt), asc(privacyRequests.id));

  const paymentMethodRows = await executor
    .select()
    .from(paymentMethods)
    .where(eq(paymentMethods.accountId, accountId))
    .orderBy(asc(paymentMethods.connectedAt), asc(paymentMethods.id));

  const modelUsageRows = await executor
    .select()
    .from(modelUsageRecords)
    .where(eq(modelUsageRecords.accountId, accountId))
    .orderBy(asc(modelUsageRecords.createdAt), asc(modelUsageRecords.id));

  return {
    exportedAt: now.toISOString(),
    account: projectExportAccount(account),
    personalAgent: projectExportPersonalAgent(personalAgent),
    ownerProfile: projectExportOwnerProfile(ownerProfile),
    legalAcceptances: legalAcceptanceRows.map(projectExportLegalAcceptance),
    friendships: friendshipRows.map(projectExportFriendship),
    friendGroups: friendGroupRows.map(projectExportFriendGroup),
    friendGroupMembers: friendGroupMemberRows.map(projectExportFriendGroupMember),
    ownerSessions: ownerSessionRows.map(projectExportOwnerSession),
    sessionMessages: sessionMessageRows.map(projectExportSessionMessage),
    friendThreads: friendThreadRows.map(projectExportFriendThread),
    threadParticipants: threadParticipantRows.map(projectExportThreadParticipant),
    threadMessages: threadMessageRows.map(projectExportThreadMessage),
    confirmedMemories: confirmedMemoryRows.map(projectExportConfirmedMemory),
    policyRules: policyRuleRows.map(projectExportPolicyRule),
    responseDesign: projectExportResponseDesign(responseDesign),
    approvals: approvalRows.map(projectExportApproval),
    connectedAccounts: connectedAccountRows.map(projectExportConnectedAccount),
    connectedActions: connectedActionRows.map(projectExportConnectedAction),
    actionLogEntries: actionLogRows.map(projectExportActionLogEntry),
    notifications: notificationRows.map(projectExportNotification),
    safetyReports: safetyReportRows.map(projectExportSafetyReport),
    privacyRequests: privacyRequestRows.map(projectExportPrivacyRequest),
    paymentMethods: paymentMethodRows.map(projectExportPaymentMethod),
    modelUsageRecords: modelUsageRows.map(projectExportModelUsageRecord),
  };
}
