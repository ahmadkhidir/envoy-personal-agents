import type {
  Account,
  FriendGroup,
  FriendGroupMember,
  Friendship,
  PolicyRule,
} from "../db/schema.js";

/** Transport-only AccountSummary projection (C-019, C-023, C-024). */
export interface AccountSummaryView {
  readonly id: string;
  readonly displayName: string;
}

/** Transport projection of Friendship (schema.md Friendship, C-019–C-022). */
export interface FriendshipEntityView {
  readonly id: string;
  readonly accountAId: string;
  readonly accountBId: string;
  readonly accountAConsentStatus: Friendship["accountAConsentStatus"];
  readonly accountBConsentStatus: Friendship["accountBConsentStatus"];
  readonly blockedByAccountId?: string;
  readonly status: Friendship["status"];
  readonly createdAt: string;
  readonly updatedAt: string;
}

export type FriendshipDirection = "sent" | "received";

/** Transport projection of Friendship with the other owner and side (C-019–C-022). */
export interface FriendshipView {
  readonly friendship: FriendshipEntityView;
  readonly otherAccount: AccountSummaryView;
  readonly direction: FriendshipDirection;
}

export function projectAccountSummary(
  account: Pick<Account, "id" | "displayName">,
): AccountSummaryView {
  return { id: account.id, displayName: account.displayName };
}

export function projectFriendship(friendship: Friendship): FriendshipEntityView {
  const view: {
    id: string;
    accountAId: string;
    accountBId: string;
    accountAConsentStatus: Friendship["accountAConsentStatus"];
    accountBConsentStatus: Friendship["accountBConsentStatus"];
    blockedByAccountId?: string;
    status: Friendship["status"];
    createdAt: string;
    updatedAt: string;
  } = {
    id: friendship.id,
    accountAId: friendship.accountAId,
    accountBId: friendship.accountBId,
    accountAConsentStatus: friendship.accountAConsentStatus,
    accountBConsentStatus: friendship.accountBConsentStatus,
    status: friendship.status,
    createdAt: friendship.createdAt.toISOString(),
    updatedAt: friendship.updatedAt.toISOString(),
  };
  if (friendship.blockedByAccountId !== null) {
    view.blockedByAccountId = friendship.blockedByAccountId;
  }
  return view;
}

/**
 * Transport-only side derived from the acting owner's consent and the other
 * owner's consent (C-019 FriendshipView.direction). The schema stores no
 * invitation-origin column, so an active or fully-reset pending pair renders
 * as `sent` for either participant while invitations awaiting the acting
 * owner's response render as `received`.
 */
export function friendshipDirection(
  friendship: Friendship,
  actingAccountId: string,
): FriendshipDirection {
  const actingIsA = friendship.accountAId === actingAccountId;
  const actingConsent = actingIsA
    ? friendship.accountAConsentStatus
    : friendship.accountBConsentStatus;
  const otherConsent = actingIsA
    ? friendship.accountBConsentStatus
    : friendship.accountAConsentStatus;
  return otherConsent === "consented" && actingConsent !== "consented"
    ? "received"
    : "sent";
}

export function projectFriendshipView(
  friendship: Friendship,
  otherAccount: Pick<Account, "id" | "displayName">,
  actingAccountId: string,
): FriendshipView {
  return {
    friendship: projectFriendship(friendship),
    otherAccount: projectAccountSummary(otherAccount),
    direction: friendshipDirection(friendship, actingAccountId),
  };
}

/** Transport projection of FriendGroup (schema.md FriendGroup, C-023, C-024). */
export interface FriendGroupEntityView {
  readonly id: string;
  readonly ownerAccountId: string;
  readonly name: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

/** Transport projection of FriendGroupMember (schema.md FriendGroupMember). */
export interface FriendGroupMembershipView {
  readonly id: string;
  readonly friendGroupId: string;
  readonly memberAccountId: string;
  readonly createdAt: string;
}

export interface FriendGroupMemberView {
  readonly membership: FriendGroupMembershipView;
  readonly member: AccountSummaryView;
}

/** Transport projection of FriendGroup with member accounts (C-023, C-024). */
export interface FriendGroupView {
  readonly friendGroup: FriendGroupEntityView;
  readonly members: readonly FriendGroupMemberView[];
}

export function projectFriendGroup(group: FriendGroup): FriendGroupEntityView {
  return {
    id: group.id,
    ownerAccountId: group.ownerAccountId,
    name: group.name,
    createdAt: group.createdAt.toISOString(),
    updatedAt: group.updatedAt.toISOString(),
  };
}

export function projectFriendGroupMembership(
  membership: FriendGroupMember,
): FriendGroupMembershipView {
  return {
    id: membership.id,
    friendGroupId: membership.friendGroupId,
    memberAccountId: membership.memberAccountId,
    createdAt: membership.createdAt.toISOString(),
  };
}

export function projectFriendGroupView(
  group: FriendGroup,
  members: readonly {
    readonly membership: FriendGroupMember;
    readonly account: Pick<Account, "id" | "displayName">;
  }[],
): FriendGroupView {
  return {
    friendGroup: projectFriendGroup(group),
    members: members.map(({ membership, account }) => ({
      membership: projectFriendGroupMembership(membership),
      member: projectAccountSummary(account),
    })),
  };
}

/** Fallback semantics reported by C-024 delete for actions covered by deleted rules. */
export const FRIEND_GROUP_DELETE_FALLBACK = "nextMatchingRuleOrDeny" as const;

/** One scoped PolicyRule removed with a deleted FriendGroup. */
export interface DeletedScopedPolicyRule {
  readonly id: string;
  readonly actionCategory: PolicyRule["actionCategory"];
  readonly effect: PolicyRule["effect"];
}

/** Structured outcome of C-024 deletion for callers and verification. */
export interface FriendGroupDeletionResult {
  readonly friendGroupId: string;
  readonly deletedMembershipCount: number;
  readonly deletedPolicyRules: readonly DeletedScopedPolicyRule[];
  readonly fallbackSemantics: typeof FRIEND_GROUP_DELETE_FALLBACK;
}
