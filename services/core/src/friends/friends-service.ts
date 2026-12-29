import { randomUUID } from "node:crypto";

import { and, asc, desc, eq, inArray, or, sql } from "drizzle-orm";
import type { ZodType } from "zod";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import {
  accounts,
  friendGroupMembers,
  friendGroups,
  friendships,
  policyRules,
} from "../db/schema.js";
import type {
  Account,
  FriendGroup,
  Friendship,
} from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import type { RecordNotificationInput } from "../notifications/contracts.js";
import type { NotificationService } from "../notifications/notification-service.js";
import type { NotificationView } from "../notifications/projections.js";
import { emitFriendAnalyticsEvent, type FriendEventName } from "./analytics.js";
import {
  CreateFriendGroupRequestSchema,
  InviteFriendRequestSchema,
  ListFriendshipsQuerySchema,
  RespondToFriendshipConsentRequestSchema,
  UpdateFriendGroupRequestSchema,
  type CreateFriendGroupRequest,
  type InviteFriendRequest,
  type ListFriendshipsQuery,
  type RespondToFriendshipConsentRequest,
  type UpdateFriendGroupRequest,
} from "./contracts.js";
import {
  FRIEND_GROUP_DELETE_FALLBACK,
  projectFriendshipView,
  projectFriendGroupView,
  type AccountSummaryView,
  type FriendGroupDeletionResult,
  type FriendGroupView,
  type FriendshipView,
} from "./projections.js";
import type { FriendsDatabase, FriendsRequestContext } from "./types.js";

export type FriendshipListView = NonNullable<ListFriendshipsQuery["view"]>;

export interface FriendsServiceDependencies {
  readonly db: FriendsDatabase;
  readonly notificationService: NotificationService;
  readonly analytics: AnalyticsDispatcher;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

export interface InviteFriendResult {
  readonly view: FriendshipView;
  readonly created: boolean;
}

interface AnalyticsPlan {
  readonly eventName: FriendEventName;
  readonly accountId: string;
  readonly friendshipId: string;
  readonly occurredAt: Date;
}

interface TransactionOutcome<T> {
  readonly result: T;
  readonly notification?: NotificationView;
  readonly analytics?: AnalyticsPlan;
}

function parseInput<T>(schema: ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return result.data;
}

function canonicalPair(first: string, second: string): readonly [string, string] {
  return first < second ? [first, second] : [second, first];
}

function isParticipant(friendship: Friendship, accountId: string): boolean {
  return friendship.accountAId === accountId || friendship.accountBId === accountId;
}

function consentFor(friendship: Friendship, accountId: string): Friendship["accountAConsentStatus"] {
  return friendship.accountAId === accountId
    ? friendship.accountAConsentStatus
    : friendship.accountBConsentStatus;
}

function otherAccountIdFor(friendship: Friendship, accountId: string): string {
  return friendship.accountAId === accountId
    ? friendship.accountBId
    : friendship.accountAId;
}

function notFoundFriendship(): HttpError {
  return new HttpError(404, "friendship_not_found", "The requested resource was not found.");
}

function notFoundFriendGroup(): HttpError {
  return new HttpError(404, "friend_group_not_found", "The requested resource was not found.");
}

function internalError(): HttpError {
  return new HttpError(500, "internal_error", "Something went wrong. Please try again.");
}

/**
 * Check whether two accounts currently form an active, consenting friendship
 * with no block. Future personal-agent features use this boundary to refuse
 * contact after consent withdrawal, removal, or a block (FEAT-002, FEAT-011).
 */
export async function areAccountsEligibleForAgentContact(
  db: FriendsDatabase,
  firstAccountId: string,
  secondAccountId: string,
): Promise<boolean> {
  if (firstAccountId === secondAccountId) {
    return false;
  }
  const [accountAId, accountBId] = canonicalPair(firstAccountId, secondAccountId);
  const [row] = await db
    .select()
    .from(friendships)
    .where(and(eq(friendships.accountAId, accountAId), eq(friendships.accountBId, accountBId)))
    .limit(1);
  return (
    row !== undefined &&
    row.status === "active" &&
    row.accountAConsentStatus === "consented" &&
    row.accountBConsentStatus === "consented" &&
    row.blockedByAccountId === null
  );
}

/**
 * Friendships, mutual consent, blocks, and friend groups (FEAT-002, FEAT-011,
 * C-019–C-024). Every operation is owner-scoped, state transitions are
 * serialized with row locks, and notifications are written inside the same
 * transaction as the domain change.
 */
export class FriendsService {
  private readonly db: FriendsDatabase;
  private readonly notificationService: NotificationService;
  private readonly analytics: AnalyticsDispatcher;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: FriendsServiceDependencies) {
    this.db = dependencies.db;
    this.notificationService = dependencies.notificationService;
    this.analytics = dependencies.analytics;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  private async finish<T>(
    outcome: TransactionOutcome<T>,
    context: FriendsRequestContext,
  ): Promise<T> {
    if (outcome.notification !== undefined) {
      await this.notificationService.dispatchNotificationPush(outcome.notification, {
        correlationId: context.correlationId,
      });
    }
    if (outcome.analytics !== undefined) {
      await emitFriendAnalyticsEvent(
        this.analytics,
        this.logger,
        {
          correlationId: context.correlationId,
          accountId: outcome.analytics.accountId,
          occurredAt: outcome.analytics.occurredAt,
          ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
          ...(context.platform === undefined ? {} : { platform: context.platform }),
          ...(context.locale === undefined ? {} : { locale: context.locale }),
        },
        outcome.analytics.eventName,
        { friendshipId: outcome.analytics.friendshipId },
      );
    }
    return outcome.result;
  }

  private async writeNotification(
    db: FriendsDatabase,
    input: RecordNotificationInput,
  ): Promise<NotificationView> {
    const written = await this.notificationService.writeNotification(input, { db });
    return written.notification;
  }

  /**
   * Ensure successive state transitions carry a strictly increasing
   * `updatedAt` even under a frozen or same-millisecond clock. Source-event
   * keys derived from `updatedAt` then stay distinct across re-invitations
   * and unblock/re-consent cycles while repeated resends keep deduping.
   */
  private nextUpdatedAt(previous: Date): Date {
    const now = this.clock();
    return now.getTime() > previous.getTime()
      ? now
      : new Date(previous.getTime() + 1);
  }

  private async summaryForAccount(
    db: FriendsDatabase,
    accountId: string,
  ): Promise<Pick<Account, "id" | "displayName">> {
    const [account] = await db
      .select({ id: accounts.id, displayName: accounts.displayName })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (account === undefined) {
      throw internalError();
    }
    return account;
  }

  /** C-019: owner-scoped list filtered by view. */
  async listFriendships(
    accountId: string,
    viewInput: unknown = "all",
  ): Promise<readonly FriendshipView[]> {
    const queryInput =
      typeof viewInput === "string" ? { view: viewInput } : viewInput;
    const parsed = parseInput(ListFriendshipsQuerySchema, queryInput);
    const view = parsed.view ?? "all";

    const rows = await this.db
      .select()
      .from(friendships)
      .where(or(eq(friendships.accountAId, accountId), eq(friendships.accountBId, accountId)))
      .orderBy(desc(friendships.updatedAt), desc(friendships.id));

    const filtered = rows.filter((row) => {
      const actingConsent = consentFor(row, accountId);
      const otherConsent = consentFor(row, otherAccountIdFor(row, accountId));
      switch (view) {
        case "received":
          return (
            row.status === "pending" &&
            actingConsent === "pending" &&
            otherConsent === "consented"
          );
        case "sent":
          return (
            row.status === "pending" &&
            actingConsent === "consented" &&
            otherConsent === "pending"
          );
        case "blocked":
          return row.status === "blocked" && row.blockedByAccountId === accountId;
        case "all":
          return true;
      }
    });

    if (filtered.length === 0) {
      return [];
    }

    const otherIds = [...new Set(filtered.map((row) => otherAccountIdFor(row, accountId)))];
    const accountRows = await this.db
      .select({ id: accounts.id, displayName: accounts.displayName })
      .from(accounts)
      .where(inArray(accounts.id, otherIds));
    const accountsById = new Map(accountRows.map((account) => [account.id, account]));

    return filtered.map((row) => {
      const other = accountsById.get(otherAccountIdFor(row, accountId));
      if (other === undefined) {
        throw internalError();
      }
      return projectFriendshipView(row, other, accountId);
    });
  }

  /**
   * C-019: invite by exact email or resend an existing pending invitation.
   * Resolves only a full email against an active account; no search or
   * enumeration exists. Invitation and Notification share one transaction.
   */
  async inviteFriend(
    accountId: string,
    input: InviteFriendRequest,
    context: FriendsRequestContext,
  ): Promise<InviteFriendResult> {
    const parsed = parseInput(InviteFriendRequestSchema, input);
    const normalizedEmail = parsed.email.toLowerCase();
    const [target] = await this.db
      .select()
      .from(accounts)
      .where(
        and(
          sql`lower(${accounts.email}) = ${normalizedEmail}`,
          eq(accounts.status, "active"),
        ),
      )
      .limit(1);
    if (target === undefined) {
      throw new HttpError(
        404,
        "invite_email_not_found",
        "No account uses that email address. Check the spelling and try again.",
      );
    }
    if (target.id === accountId) {
      throw new HttpError(
        422,
        "cannot_invite_self",
        "You cannot send a friend invitation to your own account.",
      );
    }

    const [accountAId, accountBId] = canonicalPair(accountId, target.id);
    const targetSummary: AccountSummaryView = {
      id: target.id,
      displayName: target.displayName,
    };
    const now = this.clock();

    const outcome = await this.db.transaction(
      async (tx): Promise<TransactionOutcome<InviteFriendResult>> => {
        const pairCondition = and(
          eq(friendships.accountAId, accountAId),
          eq(friendships.accountBId, accountBId),
        );

        const writeInvitationNotification = async (
          friendship: Friendship,
        ): Promise<NotificationView> =>
          this.writeNotification(tx, {
            accountId: target.id,
            sourceEventId: `friendship-invitation:${friendship.id}:${friendship.updatedAt.getTime()}`,
            kind: "friendInvitation",
            summary: "You received a friend invitation.",
            friendshipId: friendship.id,
          });

        const handleExisting = async (
          existing: Friendship,
        ): Promise<TransactionOutcome<InviteFriendResult>> => {
          if (existing.status === "pending") {
            const actorConsent = consentFor(existing, accountId);
            const recipientConsent = consentFor(existing, target.id);
            if (actorConsent === "consented" && recipientConsent === "pending") {
              const notification = await writeInvitationNotification(existing);
              return {
                result: {
                  view: projectFriendshipView(existing, targetSummary, accountId),
                  created: false,
                },
                notification,
              };
            }
            return {
              result: {
                view: projectFriendshipView(existing, targetSummary, accountId),
                created: false,
              },
            };
          }

          if (existing.status === "active" || existing.status === "blocked") {
            return {
              result: {
                view: projectFriendshipView(existing, targetSummary, accountId),
                created: false,
              },
            };
          }

          // A withdrawn or declined relationship can be re-invited under the
          // same canonical friendship record; both sides start over, with the
          // inviting owner consenting now and the invited owner left pending.
          const updatedAt = this.nextUpdatedAt(existing.updatedAt);
          const [reopened] = await tx
            .update(friendships)
            .set({
              accountAConsentStatus: accountId === accountAId ? "consented" : "pending",
              accountBConsentStatus: accountId === accountBId ? "consented" : "pending",
              blockedByAccountId: null,
              status: "pending",
              updatedAt,
            })
            .where(eq(friendships.id, existing.id))
            .returning();
          if (reopened === undefined) {
            throw internalError();
          }
          const notification = await writeInvitationNotification(reopened);
          return {
            result: {
              view: projectFriendshipView(reopened, targetSummary, accountId),
              created: false,
            },
            notification,
            analytics: {
              eventName: "friendship_invited",
              accountId,
              friendshipId: reopened.id,
              occurredAt: updatedAt,
            },
          };
        };

        const [existing] = await tx
          .select()
          .from(friendships)
          .where(pairCondition)
          .limit(1)
          .for("update");
        if (existing !== undefined) {
          return handleExisting(existing);
        }

        const [inserted] = await tx
          .insert(friendships)
          .values({
            id: randomUUID(),
            accountAId,
            accountBId,
            accountAConsentStatus: accountId === accountAId ? "consented" : "pending",
            accountBConsentStatus: accountId === accountBId ? "consented" : "pending",
            status: "pending",
            createdAt: now,
            updatedAt: now,
          })
          .onConflictDoNothing({ target: [friendships.accountAId, friendships.accountBId] })
          .returning();

        if (inserted === undefined) {
          const [raced] = await tx
            .select()
            .from(friendships)
            .where(pairCondition)
            .limit(1)
            .for("update");
          if (raced === undefined) {
            throw internalError();
          }
          return handleExisting(raced);
        }

        const notification = await writeInvitationNotification(inserted);
        return {
          result: {
            view: projectFriendshipView(inserted, targetSummary, accountId),
            created: true,
          },
          notification,
          analytics: {
            eventName: "friendship_invited",
            accountId,
            friendshipId: inserted.id,
            occurredAt: inserted.updatedAt,
          },
        };
      },
    );

    return this.finish(outcome, context);
  }

  /**
   * C-020: record only the acting owner's consent decision. Mutual consent
   * activates the friendship and emits EVT-003; a withdrawn or cancelled
   * invitation cannot be activated and must be re-invited.
   */
  async respondToFriendshipConsent(
    accountId: string,
    friendshipId: string,
    input: RespondToFriendshipConsentRequest,
    context: FriendsRequestContext,
  ): Promise<FriendshipView> {
    const parsed = parseInput(RespondToFriendshipConsentRequestSchema, input);

    const outcome = await this.db.transaction(
      async (tx): Promise<TransactionOutcome<FriendshipView>> => {
        const [row] = await tx
          .select()
          .from(friendships)
          .where(eq(friendships.id, friendshipId))
          .limit(1)
          .for("update");
        if (row === undefined || !isParticipant(row, accountId)) {
          throw notFoundFriendship();
        }

        const otherAccountId = otherAccountIdFor(row, accountId);
        const otherAccount = await this.summaryForAccount(tx, otherAccountId);
        const viewFor = (friendship: Friendship): FriendshipView =>
          projectFriendshipView(friendship, otherAccount, accountId);

        if (row.status === "blocked") {
          throw new HttpError(
            409,
            "friendship_blocked",
            "This friendship is blocked. Unblock it before changing consent.",
          );
        }

        const actorConsent = consentFor(row, accountId);
        const updatedAt = this.nextUpdatedAt(row.updatedAt);

        if (parsed.decision === "consent") {
          if (row.status === "withdrawn") {
            throw new HttpError(
              409,
              "friendship_withdrawn",
              "This invitation is no longer active. Send a new invitation to continue.",
            );
          }
          if (actorConsent === "consented") {
            return { result: viewFor(row) };
          }
          if (row.status !== "pending") {
            throw new HttpError(
              409,
              "invalid_friendship_state",
              "This friendship cannot record consent right now.",
            );
          }

          const otherConsent = consentFor(row, otherAccountId);
          const nextStatus = otherConsent === "consented" ? "active" : "pending";
          const [updated] = await tx
            .update(friendships)
            .set({
              accountAConsentStatus:
                row.accountAId === accountId ? "consented" : row.accountAConsentStatus,
              accountBConsentStatus:
                row.accountBId === accountId ? "consented" : row.accountBConsentStatus,
              status: nextStatus,
              updatedAt,
            })
            .where(eq(friendships.id, row.id))
            .returning();
          if (updated === undefined) {
            throw internalError();
          }

          const activated = nextStatus === "active";
          const notification = await this.writeNotification(tx, {
            accountId: otherAccountId,
            sourceEventId: `friendship-consent:${row.id}:${accountId}:consent:${updated.updatedAt.getTime()}`,
            kind: "friendInvitation",
            summary: activated
              ? "Your friend invitation was accepted. Personal agents can now coordinate."
              : "A friend consented to personal agent contact. Your consent is still needed.",
            friendshipId: row.id,
          });
          return {
            result: viewFor(updated),
            notification,
            ...(activated
              ? {
                  analytics: {
                    eventName: "friendship_activated" as const,
                    accountId,
                    friendshipId: row.id,
                    occurredAt: updatedAt,
                  },
                }
              : {}),
          };
        }

        if (parsed.decision === "decline") {
          if (row.status !== "pending" || actorConsent !== "pending") {
            throw new HttpError(
              409,
              "invalid_friendship_state",
              "Only a pending invitation received from another owner can be declined.",
            );
          }
          const [updated] = await tx
            .update(friendships)
            .set({
              accountAConsentStatus:
                row.accountAId === accountId ? "declined" : row.accountAConsentStatus,
              accountBConsentStatus:
                row.accountBId === accountId ? "declined" : row.accountBConsentStatus,
              status: "withdrawn",
              updatedAt,
            })
            .where(eq(friendships.id, row.id))
            .returning();
          if (updated === undefined) {
            throw internalError();
          }
          const notification = await this.writeNotification(tx, {
            accountId: otherAccountId,
            sourceEventId: `friendship-consent:${row.id}:${accountId}:decline:${updated.updatedAt.getTime()}`,
            kind: "friendInvitation",
            summary: "A friend invitation was declined.",
            friendshipId: row.id,
          });
          return { result: viewFor(updated), notification };
        }

        if (row.status !== "pending" && row.status !== "active") {
          throw new HttpError(
            409,
            "invalid_friendship_state",
            "This friendship cannot withdraw consent right now.",
          );
        }
        const [updated] = await tx
          .update(friendships)
          .set({
            accountAConsentStatus:
              row.accountAId === accountId ? "withdrawn" : row.accountAConsentStatus,
            accountBConsentStatus:
              row.accountBId === accountId ? "withdrawn" : row.accountBConsentStatus,
            status: "withdrawn",
            updatedAt,
          })
          .where(eq(friendships.id, row.id))
          .returning();
        if (updated === undefined) {
          throw internalError();
        }
        const notification = await this.writeNotification(tx, {
          accountId: otherAccountId,
          sourceEventId: `friendship-consent:${row.id}:${accountId}:withdraw:${updated.updatedAt.getTime()}`,
          kind: "safety",
          summary: "A friend connection or invitation was withdrawn. Personal agent contact is stopped.",
          friendshipId: row.id,
        });
        return { result: viewFor(updated), notification };
      },
    );

    return this.finish(outcome, context);
  }

  /**
   * C-021: cancel a pending invitation or remove an active friend by
   * withdrawing the acting owner's consent and setting status withdrawn.
   */
  async removeFriendship(
    accountId: string,
    friendshipId: string,
    context: FriendsRequestContext,
  ): Promise<FriendshipView> {
    const outcome = await this.db.transaction(
      async (tx): Promise<TransactionOutcome<FriendshipView>> => {
        const [row] = await tx
          .select()
          .from(friendships)
          .where(eq(friendships.id, friendshipId))
          .limit(1)
          .for("update");
        if (row === undefined || !isParticipant(row, accountId)) {
          throw notFoundFriendship();
        }
        // A block belongs to the owner who recorded it; the blocked owner
        // cannot clear it by withdrawing from the friendship.
        if (row.status === "blocked" && row.blockedByAccountId !== accountId) {
          throw notFoundFriendship();
        }

        const otherAccountId = otherAccountIdFor(row, accountId);
        const otherAccount = await this.summaryForAccount(tx, otherAccountId);
        const viewFor = (friendship: Friendship): FriendshipView =>
          projectFriendshipView(friendship, otherAccount, accountId);
        const actorConsent = consentFor(row, accountId);
        if (
          row.status === "withdrawn" &&
          actorConsent === "withdrawn" &&
          row.blockedByAccountId === null
        ) {
          return { result: viewFor(row) };
        }

        const previousStatus = row.status;
        const updatedAt = this.nextUpdatedAt(row.updatedAt);
        const [updated] = await tx
          .update(friendships)
          .set({
            accountAConsentStatus:
              row.accountAId === accountId ? "withdrawn" : row.accountAConsentStatus,
            accountBConsentStatus:
              row.accountBId === accountId ? "withdrawn" : row.accountBConsentStatus,
            blockedByAccountId: null,
            status: "withdrawn",
            updatedAt,
          })
          .where(eq(friendships.id, row.id))
          .returning();
        if (updated === undefined) {
          throw internalError();
        }

        if (previousStatus === "withdrawn") {
          return { result: viewFor(updated) };
        }

        const notificationRecipient =
          previousStatus === "blocked" ? accountId : otherAccountId;
        const notification = await this.writeNotification(tx, {
          accountId: notificationRecipient,
          sourceEventId: `friendship-withdrawn:${row.id}:${accountId}:${updated.updatedAt.getTime()}`,
          kind: previousStatus === "pending" ? "friendInvitation" : "safety",
          summary:
            previousStatus === "pending"
              ? "A friend invitation was withdrawn."
              : previousStatus === "blocked"
                ? "You removed a blocked friend connection."
                : "A friend connection ended. Personal agent contact is stopped.",
          friendshipId: row.id,
        });
        return { result: viewFor(updated), notification };
      },
    );
    return this.finish(outcome, context);
  }

  /** C-022: block personal agent contact immediately. */
  async blockFriendship(
    accountId: string,
    friendshipId: string,
    context: FriendsRequestContext,
  ): Promise<FriendshipView> {
    const outcome = await this.db.transaction(
      async (tx): Promise<TransactionOutcome<FriendshipView>> => {
        const [row] = await tx
          .select()
          .from(friendships)
          .where(eq(friendships.id, friendshipId))
          .limit(1)
          .for("update");
        if (row === undefined || !isParticipant(row, accountId)) {
          throw notFoundFriendship();
        }
        const otherAccount = await this.summaryForAccount(
          tx,
          otherAccountIdFor(row, accountId),
        );
        const viewFor = (friendship: Friendship): FriendshipView =>
          projectFriendshipView(friendship, otherAccount, accountId);

        if (row.status === "blocked") {
          return { result: viewFor(row) };
        }

        const updatedAt = this.nextUpdatedAt(row.updatedAt);
        const [updated] = await tx
          .update(friendships)
          .set({
            blockedByAccountId: accountId,
            status: "blocked",
            updatedAt,
          })
          .where(eq(friendships.id, row.id))
          .returning();
        if (updated === undefined) {
          throw internalError();
        }
        const notification = await this.writeNotification(tx, {
          accountId,
          sourceEventId: `friendship-block:${row.id}:${accountId}:${updated.updatedAt.getTime()}`,
          kind: "safety",
          summary: "You blocked this owner. Personal agent contact is stopped.",
          friendshipId: row.id,
        });
        return { result: viewFor(updated), notification };
      },
    );
    return this.finish(outcome, context);
  }

  /**
   * C-022: clear a block recorded by the acting owner and reset both consent
   * sides to pending so both owners must consent again (FEAT-002, FEAT-011).
   */
  async unblockFriendship(
    accountId: string,
    friendshipId: string,
    context: FriendsRequestContext,
  ): Promise<FriendshipView> {
    const outcome = await this.db.transaction(
      async (tx): Promise<TransactionOutcome<FriendshipView>> => {
        const [row] = await tx
          .select()
          .from(friendships)
          .where(eq(friendships.id, friendshipId))
          .limit(1)
          .for("update");
        if (row === undefined || !isParticipant(row, accountId)) {
          throw notFoundFriendship();
        }
        if (row.status !== "blocked") {
          throw new HttpError(409, "not_blocked", "This friendship is not currently blocked.");
        }
        if (row.blockedByAccountId !== accountId) {
          throw new HttpError(
            409,
            "unblock_not_allowed",
            "Only the owner who blocked this friendship can unblock it.",
          );
        }

        const otherAccount = await this.summaryForAccount(
          tx,
          otherAccountIdFor(row, accountId),
        );
        const updatedAt = this.nextUpdatedAt(row.updatedAt);
        const [updated] = await tx
          .update(friendships)
          .set({
            accountAConsentStatus: "pending",
            accountBConsentStatus: "pending",
            blockedByAccountId: null,
            status: "pending",
            updatedAt,
          })
          .where(eq(friendships.id, row.id))
          .returning();
        if (updated === undefined) {
          throw internalError();
        }
        const notification = await this.writeNotification(tx, {
          accountId,
          sourceEventId: `friendship-unblock:${row.id}:${accountId}:${updated.updatedAt.getTime()}`,
          kind: "safety",
          summary:
            "You unblocked this owner. Both owners must consent again before personal agents can contact each other.",
          friendshipId: row.id,
        });
        return {
          result: projectFriendshipView(updated, otherAccount, accountId),
          notification,
        };
      },
    );
    return this.finish(outcome, context);
  }

  /** C-023: list owner-scoped friend groups with their member accounts. */
  async listFriendGroups(accountId: string): Promise<readonly FriendGroupView[]> {
    const groups = await this.db
      .select()
      .from(friendGroups)
      .where(eq(friendGroups.ownerAccountId, accountId))
      .orderBy(asc(friendGroups.createdAt), asc(friendGroups.id));
    if (groups.length === 0) {
      return [];
    }

    const memberRows = await this.db
      .select({ membership: friendGroupMembers, account: accounts })
      .from(friendGroupMembers)
      .innerJoin(accounts, eq(accounts.id, friendGroupMembers.memberAccountId))
      .where(
        inArray(
          friendGroupMembers.friendGroupId,
          groups.map((group) => group.id),
        ),
      )
      .orderBy(asc(friendGroupMembers.createdAt), asc(friendGroupMembers.id));
    const membersByGroup = new Map<string, { membership: typeof friendGroupMembers.$inferSelect; account: Account }[]>();
    for (const row of memberRows) {
      const list = membersByGroup.get(row.membership.friendGroupId) ?? [];
      list.push(row);
      membersByGroup.set(row.membership.friendGroupId, list);
    }

    return groups.map((group) =>
      projectFriendGroupView(group, membersByGroup.get(group.id) ?? []),
    );
  }

  private async eligibleFriendAccountIds(
    db: FriendsDatabase,
    ownerAccountId: string,
  ): Promise<Set<string>> {
    const rows = await db
      .select()
      .from(friendships)
      .where(
        or(
          eq(friendships.accountAId, ownerAccountId),
          eq(friendships.accountBId, ownerAccountId),
        ),
      );
    const eligible = new Set<string>();
    for (const row of rows) {
      if (
        row.status === "active" &&
        row.accountAConsentStatus === "consented" &&
        row.accountBConsentStatus === "consented" &&
        row.blockedByAccountId === null
      ) {
        eligible.add(otherAccountIdFor(row, ownerAccountId));
      }
    }
    return eligible;
  }

  private async validateGroupMembers(
    db: FriendsDatabase,
    ownerAccountId: string,
    memberAccountIds: readonly string[],
  ): Promise<string[]> {
    const uniqueIds = [...new Set(memberAccountIds)];
    if (uniqueIds.length === 0) {
      return [];
    }
    const eligible = await this.eligibleFriendAccountIds(db, ownerAccountId);
    if (uniqueIds.some((memberAccountId) => !eligible.has(memberAccountId))) {
      throw new HttpError(
        422,
        "ineligible_friend_group_member",
        "Friend groups can include only friends who have mutually consented to personal agent contact.",
      );
    }
    return uniqueIds;
  }

  private async loadFriendGroupView(
    db: FriendsDatabase,
    group: FriendGroup,
  ): Promise<FriendGroupView> {
    const memberRows = await db
      .select({ membership: friendGroupMembers, account: accounts })
      .from(friendGroupMembers)
      .innerJoin(accounts, eq(accounts.id, friendGroupMembers.memberAccountId))
      .where(eq(friendGroupMembers.friendGroupId, group.id))
      .orderBy(asc(friendGroupMembers.createdAt), asc(friendGroupMembers.id));
    return projectFriendGroupView(group, memberRows);
  }

  /** C-023: create an owner friend group from consenting mutual friends. */
  async createFriendGroup(
    accountId: string,
    input: CreateFriendGroupRequest,
  ): Promise<FriendGroupView> {
    const parsed = parseInput(CreateFriendGroupRequestSchema, input);
    const now = this.clock();
    const view = await this.db.transaction(async (tx) => {
      const memberIds = await this.validateGroupMembers(
        tx,
        accountId,
        parsed.memberAccountIds,
      );
      const [group] = await tx
        .insert(friendGroups)
        .values({
          id: randomUUID(),
          ownerAccountId: accountId,
          name: parsed.name,
          createdAt: now,
          updatedAt: now,
        })
        .returning();
      if (group === undefined) {
        throw internalError();
      }
      if (memberIds.length > 0) {
        await tx.insert(friendGroupMembers).values(
          memberIds.map((memberAccountId) => ({
            id: randomUUID(),
            friendGroupId: group.id,
            memberAccountId,
            createdAt: now,
          })),
        );
      }
      return this.loadFriendGroupView(tx, group);
    });
    return view;
  }

  /** C-024: owner-scoped rename and/or replace members of a friend group. */
  async updateFriendGroup(
    accountId: string,
    friendGroupId: string,
    input: UpdateFriendGroupRequest,
  ): Promise<FriendGroupView> {
    const parsed = parseInput(UpdateFriendGroupRequestSchema, input);
    const view = await this.db.transaction(async (tx) => {
      const [group] = await tx
        .select()
        .from(friendGroups)
        .where(
          and(
            eq(friendGroups.id, friendGroupId),
            eq(friendGroups.ownerAccountId, accountId),
          ),
        )
        .limit(1)
        .for("update");
      if (group === undefined) {
        throw notFoundFriendGroup();
      }

      const memberIds =
        parsed.memberAccountIds === undefined
          ? undefined
          : await this.validateGroupMembers(tx, accountId, parsed.memberAccountIds);
      const updatedAt = this.nextUpdatedAt(group.updatedAt);

      const [updated] = await tx
        .update(friendGroups)
        .set({
          ...(parsed.name === undefined ? {} : { name: parsed.name }),
          updatedAt,
        })
        .where(eq(friendGroups.id, group.id))
        .returning();
      if (updated === undefined) {
        throw internalError();
      }

      if (memberIds !== undefined) {
        await tx
          .delete(friendGroupMembers)
          .where(eq(friendGroupMembers.friendGroupId, group.id));
        if (memberIds.length > 0) {
          await tx.insert(friendGroupMembers).values(
            memberIds.map((memberAccountId) => ({
              id: randomUUID(),
              friendGroupId: group.id,
              memberAccountId,
              createdAt: updatedAt,
            })),
          );
        }
      }

      return this.loadFriendGroupView(tx, updated);
    });
    return view;
  }

  /**
   * C-024: delete a friend group, its memberships, and every PolicyRule
   * scoped to it in one transaction. Returns the deleted scoped rules and
   * fallback semantics (next matching rule or deny) for callers/verification;
   * the HTTP contract's 204 response carries no body.
   */
  async deleteFriendGroup(
    accountId: string,
    friendGroupId: string,
  ): Promise<FriendGroupDeletionResult> {
    return this.db.transaction(async (tx) => {
      const [group] = await tx
        .select()
        .from(friendGroups)
        .where(
          and(
            eq(friendGroups.id, friendGroupId),
            eq(friendGroups.ownerAccountId, accountId),
          ),
        )
        .limit(1)
        .for("update");
      if (group === undefined) {
        throw notFoundFriendGroup();
      }

      const scopedRules = await tx
        .select({
          id: policyRules.id,
          actionCategory: policyRules.actionCategory,
          effect: policyRules.effect,
        })
        .from(policyRules)
        .where(eq(policyRules.scopeFriendGroupId, group.id))
        .orderBy(asc(policyRules.createdAt), asc(policyRules.id));

      if (scopedRules.length > 0) {
        await tx.delete(policyRules).where(eq(policyRules.scopeFriendGroupId, group.id));
      }
      const deletedMembers = await tx
        .delete(friendGroupMembers)
        .where(eq(friendGroupMembers.friendGroupId, group.id))
        .returning({ id: friendGroupMembers.id });
      const deletedGroup = await tx
        .delete(friendGroups)
        .where(eq(friendGroups.id, group.id))
        .returning({ id: friendGroups.id });
      if (deletedGroup.length === 0) {
        throw internalError();
      }

      return {
        friendGroupId: group.id,
        deletedMembershipCount: deletedMembers.length,
        deletedPolicyRules: scopedRules,
        fallbackSemantics: FRIEND_GROUP_DELETE_FALLBACK,
      };
    });
  }

  /** FEAT-002/FEAT-011 contact eligibility boundary. */
  async isAgentContactEligible(
    firstAccountId: string,
    secondAccountId: string,
  ): Promise<boolean> {
    return areAccountsEligibleForAgentContact(this.db, firstAccountId, secondAccountId);
  }
}

export function createFriendsService(
  dependencies: FriendsServiceDependencies,
): FriendsService {
  return new FriendsService(dependencies);
}

/** Singular alias matching the friends domain folder name. */
export const createFriendService = createFriendsService;
