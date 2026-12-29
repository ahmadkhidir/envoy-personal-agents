import { and, eq, isNotNull, isNull, ne, sql } from "drizzle-orm";

import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import {
  accountSessions,
  confirmedMemories,
  connectedAccounts,
  deviceRegistrations,
  friendGroupMembers,
  friendGroups,
  friendships,
  notifications,
  ownerProfiles,
  ownerSessions,
  paymentMethods,
  personalAgents,
  policyRules,
  responseDesigns,
  schema,
  threadParticipants,
} from "../db/schema.js";

type RetentionDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/**
 * Apply the NFR retention rules that take effect on account deletion
 * (FEAT-014, NFR-028 through NFR-036, NFR-041 through NFR-045).
 *
 * Immediate obligations applied here:
 * - personal agent actions stop (`PersonalAgent.status = paused`, FEAT-001);
 * - active AccountSession rows are revoked and retained for the 12-month
 *   security-audit window (NFR-045);
 * - DeviceRegistration push tokens are deleted immediately (NFR-044);
 * - ConnectedAccount secret references and PaymentMethod provider references
 *   are scrubbed and revoked (NFR-034, NFR-042);
 * - OwnerProfile, OwnerSession content, ConfirmedMemory, PolicyRule,
 *   ResponseDesign, Notification content, and FriendGroup rows owned by the
 *   account are deleted (NFR-028, NFR-030, NFR-032, NFR-040, NFR-041);
 * - Friendship consent on the deleted side is withdrawn (NFR-029) and thread
 *   participation is marked left/declined so agent context excludes it
 *   (NFR-031);
 * - ActionLogEntry, ApprovalRequest, PrivacyRequest, SafetyReport, and private
 *   audit records are retained for their documented retention windows
 *   (NFR-019, NFR-033, NFR-035, NFR-043). Private audit records live outside
 *   the public owner tables and are never cascaded by account deletion.
 */
export async function applyAccountDeletionRetention(
  executor: RetentionDatabase,
  accountId: string,
  now: Date,
): Promise<void> {
  await executor
    .update(personalAgents)
    .set({ status: "paused", updatedAt: now })
    .where(eq(personalAgents.accountId, accountId));

  await executor
    .update(accountSessions)
    .set({ status: "revoked", revokedAt: now, updatedAt: now })
    .where(
      and(eq(accountSessions.accountId, accountId), eq(accountSessions.status, "active")),
    );

  // NFR-044: revoke every device registration and delete the push token now.
  await executor
    .update(deviceRegistrations)
    .set({
      status: "revoked",
      pushToken: sql<string>`'revoked:' || ${deviceRegistrations.id}`,
      updatedAt: now,
    })
    .where(eq(deviceRegistrations.accountId, accountId));

  // NFR-034: revoke connected accounts and scrub the Secrets Store reference.
  await executor
    .update(connectedAccounts)
    .set({
      status: "revoked",
      revokedAt: now,
      secretReference: sql<string>`'revoked:' || ${connectedAccounts.id}`,
      updatedAt: now,
    })
    .where(eq(connectedAccounts.accountId, accountId));

  // NFR-042: revoke payment methods and delete the provider reference now.
  await executor
    .update(paymentMethods)
    .set({
      status: "revoked",
      revokedAt: now,
      providerReference: sql<string>`'revoked:' || ${paymentMethods.id}`,
      updatedAt: now,
    })
    .where(eq(paymentMethods.accountId, accountId));

  await executor.delete(ownerProfiles).where(eq(ownerProfiles.accountId, accountId));
  // NFR-040: notification content is deleted on account deletion.
  await executor.delete(notifications).where(eq(notifications.accountId, accountId));
  // Owner-session deletion cascades SessionMessage rows (NFR-030).
  await executor.delete(ownerSessions).where(eq(ownerSessions.accountId, accountId));
  await executor.delete(confirmedMemories).where(eq(confirmedMemories.accountId, accountId));
  await executor.delete(policyRules).where(eq(policyRules.accountId, accountId));
  await executor.delete(responseDesigns).where(eq(responseDesigns.accountId, accountId));
  await executor.delete(friendGroups).where(eq(friendGroups.ownerAccountId, accountId));
  await executor
    .delete(friendGroupMembers)
    .where(eq(friendGroupMembers.memberAccountId, accountId));

  // NFR-029: withdraw consent on the deleted side; blocked relationships stay
  // intact as safety records until their retention window ends.
  await executor
    .update(friendships)
    .set({ accountAConsentStatus: "withdrawn", status: "withdrawn", updatedAt: now })
    .where(
      and(eq(friendships.accountAId, accountId), ne(friendships.status, "blocked")),
    );
  await executor
    .update(friendships)
    .set({ accountBConsentStatus: "withdrawn", status: "withdrawn", updatedAt: now })
    .where(
      and(eq(friendships.accountBId, accountId), ne(friendships.status, "blocked")),
    );

  // NFR-031: a deleting owner's participation leaves agent context.
  await executor
    .update(threadParticipants)
    .set({ joiningStatus: "left", updatedAt: now })
    .where(
      and(
        eq(threadParticipants.accountId, accountId),
        isNotNull(threadParticipants.confirmedAt),
      ),
    );
  await executor
    .update(threadParticipants)
    .set({ joiningStatus: "declined", updatedAt: now })
    .where(
      and(
        eq(threadParticipants.accountId, accountId),
        isNull(threadParticipants.confirmedAt),
      ),
    );
}
