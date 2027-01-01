import { and, eq, inArray, isNull, ne, or } from "drizzle-orm";

import {
  accounts,
  friendThreads,
  friendships,
  personalAgents,
  threadParticipants,
} from "../db/schema.js";
import type {
  EligibleFriend,
  OrchestratorDatabase,
  OwnedFriendThread,
} from "./types.js";

/**
 * Active mutual friends eligible to be named in a friend-thread or
 * add-participant proposal (FEAT-002, FEAT-004). Only active, mutually
 * consented friendships with no block and active personal agents are returned;
 * withdrawn, pending, blocked, or deleted contacts never enter a proposal.
 */
export async function loadEligibleFriends(
  db: OrchestratorDatabase,
  ownerAccountId: string,
): Promise<EligibleFriend[]> {
  const rows = await db
    .select({ friendship: friendships })
    .from(friendships)
    .where(
      and(
        or(
          eq(friendships.accountAId, ownerAccountId),
          eq(friendships.accountBId, ownerAccountId),
        ),
        eq(friendships.status, "active"),
        eq(friendships.accountAConsentStatus, "consented"),
        eq(friendships.accountBConsentStatus, "consented"),
        isNull(friendships.blockedByAccountId),
      ),
    );

  const friendIds = [
    ...new Set(
      rows.map((row) =>
        row.friendship.accountAId === ownerAccountId
          ? row.friendship.accountBId
          : row.friendship.accountAId,
      ),
    ),
  ];
  if (friendIds.length === 0) {
    return [];
  }

  const accountRows = await db
    .select({
      accountId: accounts.id,
      displayName: accounts.displayName,
      personalAgentId: personalAgents.id,
    })
    .from(accounts)
    .innerJoin(personalAgents, eq(personalAgents.accountId, accounts.id))
    .where(
      and(
        inArray(accounts.id, friendIds),
        ne(accounts.id, ownerAccountId),
        eq(accounts.status, "active"),
        eq(personalAgents.status, "active"),
      ),
    );

  const byAccount = new Map<string, EligibleFriend>();
  for (const row of accountRows) {
    byAccount.set(row.accountId, {
      accountId: row.accountId,
      personalAgentId: row.personalAgentId,
      displayName: row.displayName,
    });
  }
  return [...byAccount.values()].sort(
    (left, right) =>
      left.displayName.localeCompare(right.displayName) ||
      left.accountId.localeCompare(right.accountId),
  );
}

/**
 * Existing friend threads the acting owner has confirmed participation in,
 * not closed (FEAT-004, FEAT-005). Used only to ground add-participant
 * proposals in an owner-visible thread.
 */
export async function loadOwnedThreads(
  db: OrchestratorDatabase,
  ownerAccountId: string,
): Promise<OwnedFriendThread[]> {
  const rows = await db
    .select({
      friendThreadId: friendThreads.id,
      purpose: friendThreads.purpose,
      status: friendThreads.status,
    })
    .from(friendThreads)
    .innerJoin(
      threadParticipants,
      eq(threadParticipants.friendThreadId, friendThreads.id),
    )
    .where(
      and(
        eq(threadParticipants.accountId, ownerAccountId),
        eq(threadParticipants.joiningStatus, "confirmed"),
        ne(friendThreads.status, "closed"),
      ),
    );

  const byThread = new Map<string, OwnedFriendThread>();
  for (const row of rows) {
    if (row.status === "closed") {
      continue;
    }
    byThread.set(row.friendThreadId, {
      friendThreadId: row.friendThreadId,
      purpose: row.purpose,
      status: row.status,
    });
  }
  return [...byThread.values()].sort((left, right) =>
    left.friendThreadId.localeCompare(right.friendThreadId),
  );
}

/**
 * Resolve model-named friend-thread participants against the owner's eligible
 * friends. Any unknown, withdrawn, blocked, or duplicate name rejects the
 * whole proposal so no non-consenting contact is ever proposed.
 */
export function resolveProposalParticipants(
  requested: readonly string[],
  eligibleFriends: readonly EligibleFriend[],
): EligibleFriend[] | null {
  if (requested.length === 0) {
    return null;
  }
  const resolved: EligibleFriend[] = [];
  const seen = new Set<string>();
  for (const raw of requested) {
    const needle = raw.trim().toLowerCase();
    const match = eligibleFriends.find(
      (friend) =>
        friend.accountId.toLowerCase() === needle ||
        friend.displayName.trim().toLowerCase() === needle,
    );
    if (match === undefined) {
      return null;
    }
    if (!seen.has(match.accountId)) {
      seen.add(match.accountId);
      resolved.push(match);
    }
  }
  return resolved.length === 0 ? null : resolved;
}

export interface ResolvedAddParticipantTarget {
  readonly thread: OwnedFriendThread;
  readonly friend: EligibleFriend;
}

/**
 * Resolve an add-participant proposal against owner-visible threads and
 * eligible mutual friends, rejecting unknown threads, non-consenting or
 * unknown accounts, and friends already participating in the thread.
 */
export async function resolveAddParticipantTarget(
  db: OrchestratorDatabase,
  requested: { readonly friendThreadId: string; readonly accountId: string },
  eligibleFriends: readonly EligibleFriend[],
  ownedThreads: readonly OwnedFriendThread[],
): Promise<ResolvedAddParticipantTarget | null> {
  const thread = ownedThreads.find(
    (candidate) => candidate.friendThreadId === requested.friendThreadId,
  );
  if (thread === undefined) {
    return null;
  }
  const needle = requested.accountId.trim().toLowerCase();
  const friend = eligibleFriends.find(
    (candidate) =>
      candidate.accountId.toLowerCase() === needle ||
      candidate.displayName.trim().toLowerCase() === needle,
  );
  if (friend === undefined) {
    return null;
  }
  const existing = await db
    .select({ id: threadParticipants.id })
    .from(threadParticipants)
    .where(
      and(
        eq(threadParticipants.friendThreadId, thread.friendThreadId),
        eq(threadParticipants.accountId, friend.accountId),
        inArray(threadParticipants.joiningStatus, ["invited", "confirmed"]),
      ),
    )
    .limit(1);
  if (existing.length > 0) {
    return null;
  }
  return { thread, friend };
}
