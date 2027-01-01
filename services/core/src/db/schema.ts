import { sql } from "drizzle-orm";
import {
  boolean,
  check,
  index,
  integer,
  jsonb,
  pgEnum,
  pgSchema,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  varchar,
  type AnyPgColumn,
} from "drizzle-orm/pg-core";

/**
 * Drizzle schema for the 27 product entities in docs/Envoy/schema.md.
 *
 * Private authentication artifacts (NFR-048: MFA challenges, email-change
 * codes, session token material, and failed-attempt throttles) deliberately
 * live outside these tables and outside the product export (FEAT-014).
 */

export const accountStatusEnum = pgEnum("account_status", [
  "active",
  "deactivated",
  "deleted",
]);
export const personalAgentStatusEnum = pgEnum("personal_agent_status", [
  "active",
  "paused",
  "suspended",
]);
export const consentStatusEnum = pgEnum("consent_status", [
  "pending",
  "consented",
  "declined",
  "withdrawn",
]);
export const friendshipStatusEnum = pgEnum("friendship_status", [
  "pending",
  "active",
  "blocked",
  "withdrawn",
]);
export const ownerSessionStatusEnum = pgEnum("owner_session_status", [
  "active",
  "closed",
  "deleted",
]);
export const messageSenderKindEnum = pgEnum("message_sender_kind", [
  "owner",
  "personalAgent",
]);
export const friendThreadStatusEnum = pgEnum("friend_thread_status", [
  "pending",
  "active",
  "closed",
]);
export const negotiationStatusEnum = pgEnum("negotiation_status", [
  "proposed",
  "confirmed",
  "needsApproval",
  "blocked",
]);
export const threadJoiningStatusEnum = pgEnum("thread_joining_status", [
  "invited",
  "confirmed",
  "declined",
  "left",
  "blocked",
]);
export const threadControlModeEnum = pgEnum("thread_control_mode", [
  "agentActive",
  "ownerTakeover",
]);
export const actionCategoryEnum = pgEnum("action_category", [
  "messaging",
  "scheduling",
  "dataSharing",
  "purchases",
]);
export const policyScopeTypeEnum = pgEnum("policy_scope_type", [
  "friend",
  "friendGroup",
  "allFriends",
]);
export const policyEffectEnum = pgEnum("policy_effect", [
  "allow",
  "deny",
  "approvalRequired",
]);
export const approvalActionTypeEnum = pgEnum("approval_action_type", [
  "email",
  "calendar",
  "purchase",
  "contract",
  "other",
]);
export const approvalReasonEnum = pgEnum("approval_reason", [
  "highRisk",
  "overSpendLimit",
  "contract",
]);
export const approvalStatusEnum = pgEnum("approval_status", [
  "pending",
  "approved",
  "denied",
]);
export const connectedAccountProviderEnum = pgEnum("connected_account_provider", [
  "google",
  "microsoft",
]);
export const connectedAccountStatusEnum = pgEnum("connected_account_status", [
  "connected",
  "revoked",
  "expired",
]);
export const connectedActionTypeEnum = pgEnum("connected_action_type", [
  "emailSend",
  "calendarCreate",
  "calendarUpdate",
  "purchase",
  "other",
]);
export const connectedActionStatusEnum = pgEnum("connected_action_status", [
  "proposed",
  "executed",
  "failed",
  "denied",
  "unknown",
]);
export const actionLogActorKindEnum = pgEnum("action_log_actor_kind", [
  "personalAgent",
  "owner",
  "system",
  "support",
]);
export const actionLogOutcomeEnum = pgEnum("action_log_outcome", [
  "completed",
  "denied",
  "failed",
  "approvalRequired",
  "undone",
  "undoUnavailable",
  "recorded",
]);
export const undoStatusEnum = pgEnum("undo_status", [
  "notApplicable",
  "available",
  "undone",
  "unavailable",
  "failed",
]);
export const confirmedMemoryStatusEnum = pgEnum("confirmed_memory_status", [
  "active",
  "deleted",
]);
export const safetyReportReasonEnum = pgEnum("safety_report_reason", [
  "impersonation",
  "unwantedContact",
  "harmfulContent",
  "spam",
  "other",
]);
export const safetyReportStatusEnum = pgEnum("safety_report_status", [
  "open",
  "actioned",
  "dismissed",
]);
export const legalDocumentTypeEnum = pgEnum("legal_document_type", [
  "terms",
  "privacy",
  "aiDisclosure",
]);
export const notificationKindEnum = pgEnum("notification_kind", [
  "friendInvitation",
  "joinRequest",
  "negotiationOutcome",
  "approvalRequest",
  "actionResult",
  "safety",
  "system",
]);
export const paymentProviderEnum = pgEnum("payment_provider", ["stripe"]);
export const paymentStatusEnum = pgEnum("payment_status", [
  "active",
  "expired",
  "revoked",
]);
export const privacyRequestTypeEnum = pgEnum("privacy_request_type", [
  "access",
  "export",
  "correction",
  "erasure",
]);
export const privacyRequestStatusEnum = pgEnum("privacy_request_status", [
  "open",
  "inProgress",
  "completed",
  "rejected",
]);
export const devicePlatformEnum = pgEnum("device_platform", ["ios", "android"]);
export const deviceStatusEnum = pgEnum("device_status", ["active", "revoked"]);
export const accountSessionStatusEnum = pgEnum("account_session_status", [
  "active",
  "revoked",
]);

const createdAt = () =>
  timestamp("created_at", { withTimezone: true, mode: "date" }).notNull().defaultNow();
const updatedAt = () =>
  timestamp("updated_at", { withTimezone: true, mode: "date" }).notNull().defaultNow();

/** Account — one owner account with one PersonalAgent (FEAT-001, FEAT-012). */
export const accounts = pgTable(
  "accounts",
  {
    id: text("id").primaryKey(),
    externalSubjectId: text("external_subject_id").notNull(),
    email: text("email").notNull(),
    pendingEmail: text("pending_email"),
    emailVerifiedAt: timestamp("email_verified_at", { withTimezone: true, mode: "date" }),
    ageConfirmedAt: timestamp("age_confirmed_at", { withTimezone: true, mode: "date" }),
    onboardingCompletedAt: timestamp("onboarding_completed_at", {
      withTimezone: true,
      mode: "date",
    }),
    mfaEnabled: boolean("mfa_enabled").notNull().default(false),
    credentialUpdatedAt: timestamp("credential_updated_at", {
      withTimezone: true,
      mode: "date",
    }),
    displayName: varchar("display_name", { length: 100 }).notNull(),
    status: accountStatusEnum("status").notNull().default("active"),
    locale: varchar("locale", { length: 20 }).notNull(),
    spendLimitMinor: integer("spend_limit_minor"),
    spendCurrency: varchar("spend_currency", { length: 3 }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("accounts_email_unique").on(table.email),
    uniqueIndex("accounts_email_lower_unique").on(sql`lower(${table.email})`),
    uniqueIndex("accounts_external_subject_id_unique").on(table.externalSubjectId),
    index("accounts_status_idx").on(table.status),
    check(
      "accounts_spend_limit_nonnegative",
      sql`${table.spendLimitMinor} IS NULL OR ${table.spendLimitMinor} >= 0`,
    ),
    check(
      "accounts_spend_currency_format",
      sql`${table.spendCurrency} IS NULL OR ${table.spendCurrency} ~ '^[A-Z]{3}$'`,
    ),
    check(
      "accounts_spend_currency_pairs_with_limit",
      sql`(${table.spendLimitMinor} IS NULL) = (${table.spendCurrency} IS NULL)`,
    ),
  ],
);

/** PersonalAgent — exactly one per Account (FEAT-001). */
export const personalAgents = pgTable(
  "personal_agents",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    status: personalAgentStatusEnum("status").notNull().default("active"),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("personal_agents_account_id_unique").on(table.accountId),
    index("personal_agents_status_idx").on(table.status),
  ],
);

/** Friendship — mutual friendship with per-side consent (FEAT-002). */
export const friendships = pgTable(
  "friendships",
  {
    id: text("id").primaryKey(),
    accountAId: text("account_a_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    accountBId: text("account_b_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    accountAConsentStatus: consentStatusEnum("account_a_consent_status")
      .notNull()
      .default("pending"),
    accountBConsentStatus: consentStatusEnum("account_b_consent_status")
      .notNull()
      .default("pending"),
    blockedByAccountId: text("blocked_by_account_id").references(() => accounts.id, {
      onDelete: "set null",
    }),
    status: friendshipStatusEnum("status").notNull().default("pending"),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("friendships_canonical_pair_unique").on(table.accountAId, table.accountBId),
    index("friendships_account_b_idx").on(table.accountBId),
    index("friendships_status_idx").on(table.status),
    check(
      "friendships_distinct_accounts",
      sql`${table.accountAId} <> ${table.accountBId}`,
    ),
    check(
      "friendships_canonical_order",
      sql`${table.accountAId} < ${table.accountBId}`,
    ),
    check(
      "friendships_blocked_by_participant",
      sql`${table.blockedByAccountId} IS NULL OR ${table.blockedByAccountId} IN (${table.accountAId}, ${table.accountBId})`,
    ),
    check(
      "friendships_blocked_state_has_blocker",
      sql`(${table.status} = 'blocked') = (${table.blockedByAccountId} IS NOT NULL)`,
    ),
  ],
);

/** FriendGroup — owner-defined group used to scope PolicyRule records. */
export const friendGroups = pgTable(
  "friend_groups",
  {
    id: text("id").primaryKey(),
    ownerAccountId: text("owner_account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    name: varchar("name", { length: 50 }).notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("friend_groups_owner_account_id_idx").on(table.ownerAccountId),
  ],
);

/** FriendGroupMember — one account's membership in one FriendGroup. */
export const friendGroupMembers = pgTable(
  "friend_group_members",
  {
    id: text("id").primaryKey(),
    friendGroupId: text("friend_group_id")
      .notNull()
      .references(() => friendGroups.id, { onDelete: "cascade" }),
    memberAccountId: text("member_account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    createdAt: createdAt(),
  },
  (table) => [
    uniqueIndex("friend_group_members_group_member_unique").on(
      table.friendGroupId,
      table.memberAccountId,
    ),
    index("friend_group_members_member_account_id_idx").on(table.memberAccountId),
  ],
);

/** OwnerSession — fresh session between an owner and their PersonalAgent. */
export const ownerSessions = pgTable(
  "owner_sessions",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    title: varchar("title", { length: 100 }).notNull(),
    previewText: varchar("preview_text", { length: 200 }).notNull().default(""),
    status: ownerSessionStatusEnum("status").notNull().default("active"),
    deletedAt: timestamp("deleted_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("owner_sessions_account_id_idx").on(table.accountId),
    index("owner_sessions_personal_agent_id_idx").on(table.personalAgentId),
    index("owner_sessions_account_status_idx").on(table.accountId, table.status),
    check(
      "owner_sessions_deleted_at_matches_status",
      sql`(${table.status} = 'deleted') = (${table.deletedAt} IS NOT NULL)`,
    ),
  ],
);

/** SessionMessage — one message in one OwnerSession. */
export const sessionMessages = pgTable(
  "session_messages",
  {
    id: text("id").primaryKey(),
    ownerSessionId: text("owner_session_id")
      .notNull()
      .references(() => ownerSessions.id, { onDelete: "cascade" }),
    senderKind: messageSenderKindEnum("sender_kind").notNull(),
    senderAccountId: text("sender_account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    senderPersonalAgentId: text("sender_personal_agent_id").references(
      () => personalAgents.id,
      { onDelete: "set null" },
    ),
    body: varchar("body", { length: 10000 }).notNull(),
    createdAt: createdAt(),
  },
  (table) => [
    index("session_messages_owner_session_id_idx").on(table.ownerSessionId, table.createdAt),
    index("session_messages_sender_account_id_idx").on(table.senderAccountId),
    index("session_messages_sender_personal_agent_id_idx").on(table.senderPersonalAgentId),
    check(
      "session_messages_sender_agent_matches_kind",
      sql`(${table.senderKind} = 'personalAgent') = (${table.senderPersonalAgentId} IS NOT NULL)`,
    ),
  ],
);

/** FriendThread — purpose-bound conversation shared by personal agents. */
export const friendThreads = pgTable(
  "friend_threads",
  {
    id: text("id").primaryKey(),
    purpose: varchar("purpose", { length: 500 }).notNull(),
    status: friendThreadStatusEnum("status").notNull().default("pending"),
    negotiationStatus: negotiationStatusEnum("negotiation_status")
      .notNull()
      .default("proposed"),
    closedAt: timestamp("closed_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("friend_threads_status_idx").on(table.status),
    check(
      "friend_threads_closed_at_matches_status",
      sql`(${table.status} = 'closed') = (${table.closedAt} IS NOT NULL)`,
    ),
  ],
);

/** ThreadParticipant — one personal agent's membership in a FriendThread. */
export const threadParticipants = pgTable(
  "thread_participants",
  {
    id: text("id").primaryKey(),
    friendThreadId: text("friend_thread_id")
      .notNull()
      .references(() => friendThreads.id, { onDelete: "cascade" }),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    joiningStatus: threadJoiningStatusEnum("joining_status")
      .notNull()
      .default("invited"),
    controlMode: threadControlModeEnum("control_mode").notNull().default("agentActive"),
    confirmedAt: timestamp("confirmed_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("thread_participants_thread_account_unique").on(
      table.friendThreadId,
      table.accountId,
    ),
    uniqueIndex("thread_participants_thread_agent_unique").on(
      table.friendThreadId,
      table.personalAgentId,
    ),
    index("thread_participants_account_id_idx").on(table.accountId),
    index("thread_participants_personal_agent_id_idx").on(table.personalAgentId),
    check(
      "thread_participants_confirmed_at_matches_status",
      sql`(${table.joiningStatus} IN ('invited', 'declined') AND ${table.confirmedAt} IS NULL) OR (${table.joiningStatus} IN ('confirmed', 'left') AND ${table.confirmedAt} IS NOT NULL) OR (${table.joiningStatus} = 'blocked')`,
    ),
  ],
);

/** ThreadMessage — one message in a FriendThread. */
export const threadMessages = pgTable(
  "thread_messages",
  {
    id: text("id").primaryKey(),
    friendThreadId: text("friend_thread_id")
      .notNull()
      .references(() => friendThreads.id, { onDelete: "cascade" }),
    senderKind: messageSenderKindEnum("sender_kind").notNull(),
    senderAccountId: text("sender_account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    senderPersonalAgentId: text("sender_personal_agent_id").references(
      () => personalAgents.id,
      { onDelete: "set null" },
    ),
    body: varchar("body", { length: 10000 }).notNull(),
    createdAt: createdAt(),
  },
  (table) => [
    index("thread_messages_friend_thread_id_idx").on(table.friendThreadId, table.createdAt),
    index("thread_messages_sender_account_id_idx").on(table.senderAccountId),
    index("thread_messages_sender_personal_agent_id_idx").on(table.senderPersonalAgentId),
    check(
      "thread_messages_sender_agent_matches_kind",
      sql`(${table.senderKind} = 'personalAgent') = (${table.senderPersonalAgentId} IS NOT NULL)`,
    ),
  ],
);

/** PolicyRule — owner permission rule; group-scoped rules cascade with group. */
export const policyRules = pgTable(
  "policy_rules",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    actionCategory: actionCategoryEnum("action_category").notNull(),
    scopeType: policyScopeTypeEnum("scope_type").notNull(),
    scopeAccountId: text("scope_account_id").references(() => accounts.id, {
      onDelete: "cascade",
    }),
    scopeFriendGroupId: text("scope_friend_group_id").references(() => friendGroups.id, {
      onDelete: "cascade",
    }),
    effect: policyEffectEnum("effect").notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("policy_rules_account_id_idx").on(table.accountId),
    index("policy_rules_personal_agent_id_idx").on(table.personalAgentId),
    index("policy_rules_scope_account_id_idx").on(table.scopeAccountId),
    index("policy_rules_scope_friend_group_id_idx").on(table.scopeFriendGroupId),
    index("policy_rules_owner_category_idx").on(
      table.accountId,
      table.personalAgentId,
      table.actionCategory,
    ),
    check(
      "policy_rules_scope_shape",
      sql`(${table.scopeType} = 'friend' AND ${table.scopeAccountId} IS NOT NULL AND ${table.scopeFriendGroupId} IS NULL) OR (${table.scopeType} = 'friendGroup' AND ${table.scopeFriendGroupId} IS NOT NULL AND ${table.scopeAccountId} IS NULL) OR (${table.scopeType} = 'allFriends' AND ${table.scopeAccountId} IS NULL AND ${table.scopeFriendGroupId} IS NULL)`,
    ),
  ],
);

/** ResponseDesign — exactly one response design per PersonalAgent. */
export const responseDesigns = pgTable(
  "response_designs",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    instructionText: varchar("instruction_text", { length: 2000 }).notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("response_designs_personal_agent_id_unique").on(table.personalAgentId),
    uniqueIndex("response_designs_account_id_unique").on(table.accountId),
  ],
);

/** ApprovalRequest — one exact gated action and its owner decision. */
export const approvalRequests = pgTable(
  "approval_requests",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    ownerSessionId: text("owner_session_id").references(() => ownerSessions.id, {
      onDelete: "set null",
    }),
    friendThreadId: text("friend_thread_id").references(() => friendThreads.id, {
      onDelete: "set null",
    }),
    actionCategory: actionCategoryEnum("action_category").notNull(),
    actionType: approvalActionTypeEnum("action_type").notNull(),
    actionSummary: varchar("action_summary", { length: 1000 }).notNull(),
    counterpartyLabel: varchar("counterparty_label", { length: 200 }).notNull(),
    amountMinor: integer("amount_minor"),
    amountCurrency: varchar("amount_currency", { length: 3 }),
    approvalReason: approvalReasonEnum("approval_reason"),
    status: approvalStatusEnum("status").notNull().default("pending"),
    decidedAt: timestamp("decided_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
  },
  (table) => [
    index("approval_requests_account_id_idx").on(table.accountId, table.status),
    index("approval_requests_personal_agent_id_idx").on(table.personalAgentId),
    index("approval_requests_owner_session_id_idx").on(table.ownerSessionId),
    index("approval_requests_friend_thread_id_idx").on(table.friendThreadId),
    check(
      "approval_requests_amount_nonnegative",
      sql`${table.amountMinor} IS NULL OR ${table.amountMinor} >= 0`,
    ),
    check(
      "approval_requests_amount_currency_pair",
      sql`(${table.amountMinor} IS NULL) = (${table.amountCurrency} IS NULL)`,
    ),
    check(
      "approval_requests_amount_currency_format",
      sql`${table.amountCurrency} IS NULL OR ${table.amountCurrency} ~ '^[A-Z]{3}$'`,
    ),
    check(
      "approval_requests_decided_at_matches_status",
      sql`(${table.status} = 'pending') = (${table.decidedAt} IS NULL)`,
    ),
  ],
);

/** ConnectedAccount — owner-authorized email or calendar connection. */
export const connectedAccounts = pgTable(
  "connected_accounts",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    provider: connectedAccountProviderEnum("provider").notNull(),
    providerAccountLabel: varchar("provider_account_label", { length: 200 }).notNull(),
    externalAccountId: text("external_account_id").notNull(),
    secretReference: text("secret_reference").notNull(),
    status: connectedAccountStatusEnum("status").notNull().default("connected"),
    connectedAt: timestamp("connected_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    revokedAt: timestamp("revoked_at", { withTimezone: true, mode: "date" }),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("connected_accounts_account_id_idx").on(table.accountId),
    index("connected_accounts_status_idx").on(table.status),
    check(
      "connected_accounts_revoked_at_matches_status",
      sql`(${table.status} = 'connected' AND ${table.revokedAt} IS NULL) OR (${table.status} IN ('revoked', 'expired') AND ${table.revokedAt} IS NOT NULL)`,
    ),
  ],
);

/** ConnectedAction — attempted or completed external action / purchase. */
export const connectedActions = pgTable(
  "connected_actions",
  {
    id: text("id").primaryKey(),
    connectedAccountId: text("connected_account_id")
      .notNull()
      .references(() => connectedAccounts.id, { onDelete: "cascade" }),
    approvalRequestId: text("approval_request_id").references(() => approvalRequests.id, {
      onDelete: "set null",
    }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    actionType: connectedActionTypeEnum("action_type").notNull(),
    targetSummary: varchar("target_summary", { length: 1000 }).notNull(),
    amountMinor: integer("amount_minor"),
    amountCurrency: varchar("amount_currency", { length: 3 }),
    idempotencyKey: varchar("idempotency_key", { length: 128 }).notNull(),
    status: connectedActionStatusEnum("status").notNull().default("proposed"),
    resultSummary: varchar("result_summary", { length: 2000 }),
    createdAt: createdAt(),
    completedAt: timestamp("completed_at", { withTimezone: true, mode: "date" }),
  },
  (table) => [
    uniqueIndex("connected_actions_idempotency_key_unique").on(table.idempotencyKey),
    index("connected_actions_connected_account_id_idx").on(table.connectedAccountId),
    index("connected_actions_approval_request_id_idx").on(table.approvalRequestId),
    index("connected_actions_personal_agent_id_idx").on(table.personalAgentId),
    index("connected_actions_status_idx").on(table.status),
    check(
      "connected_actions_amount_nonnegative",
      sql`${table.amountMinor} IS NULL OR ${table.amountMinor} >= 0`,
    ),
    check(
      "connected_actions_purchase_amount_pair",
      sql`(${table.actionType} = 'purchase' AND ${table.amountMinor} IS NOT NULL AND ${table.amountCurrency} IS NOT NULL) OR (${table.actionType} <> 'purchase' AND ${table.amountMinor} IS NULL AND ${table.amountCurrency} IS NULL)`,
    ),
    check(
      "connected_actions_amount_currency_format",
      sql`${table.amountCurrency} IS NULL OR ${table.amountCurrency} ~ '^[A-Z]{3}$'`,
    ),
    check(
      "connected_actions_completed_at_state",
      sql`(${table.status} IN ('executed', 'failed', 'denied') AND ${table.completedAt} IS NOT NULL) OR (${table.status} IN ('proposed', 'unknown'))`,
    ),
  ],
);

/** ActionLogEntry — append-only owner-visible action record (snapshots survive deletes). */
export const actionLogEntries = pgTable(
  "action_log_entries",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id").references(() => personalAgents.id, {
      onDelete: "set null",
    }),
    actorKind: actionLogActorKindEnum("actor_kind").notNull(),
    ownerSessionId: text("owner_session_id").references(() => ownerSessions.id, {
      onDelete: "set null",
    }),
    friendThreadId: text("friend_thread_id").references(() => friendThreads.id, {
      onDelete: "set null",
    }),
    approvalRequestId: text("approval_request_id").references(() => approvalRequests.id, {
      onDelete: "set null",
    }),
    connectedActionId: text("connected_action_id").references(() => connectedActions.id, {
      onDelete: "set null",
    }),
    summary: varchar("summary", { length: 2000 }).notNull(),
    outcome: actionLogOutcomeEnum("outcome").notNull(),
    undoStatus: undoStatusEnum("undo_status").notNull(),
    relatedEntryId: text("related_entry_id").references((): AnyPgColumn => actionLogEntries.id, {
      onDelete: "set null",
    }),
    createdAt: createdAt(),
  },
  (table) => [
    index("action_log_entries_account_id_idx").on(table.accountId, table.createdAt),
    index("action_log_entries_personal_agent_id_idx").on(table.personalAgentId),
    index("action_log_entries_owner_session_id_idx").on(table.ownerSessionId),
    index("action_log_entries_friend_thread_id_idx").on(table.friendThreadId),
    index("action_log_entries_approval_request_id_idx").on(table.approvalRequestId),
    index("action_log_entries_connected_action_id_idx").on(table.connectedActionId),
    index("action_log_entries_related_entry_id_idx").on(table.relatedEntryId),
    check(
      "action_log_entries_not_self_related",
      sql`${table.relatedEntryId} IS NULL OR ${table.relatedEntryId} <> ${table.id}`,
    ),
  ],
);

/** ConfirmedMemory — owner-confirmed detail carried across sessions. */
export const confirmedMemories = pgTable(
  "confirmed_memories",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    personalAgentId: text("personal_agent_id")
      .notNull()
      .references(() => personalAgents.id, { onDelete: "cascade" }),
    sourceOwnerSessionId: text("source_owner_session_id").references(
      () => ownerSessions.id,
      { onDelete: "set null" },
    ),
    label: varchar("label", { length: 100 }).notNull(),
    detailText: varchar("detail_text", { length: 5000 }).notNull(),
    status: confirmedMemoryStatusEnum("status").notNull().default("active"),
    confirmedAt: timestamp("confirmed_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    deletedAt: timestamp("deleted_at", { withTimezone: true, mode: "date" }),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("confirmed_memories_account_id_idx").on(table.accountId, table.status),
    index("confirmed_memories_personal_agent_id_idx").on(table.personalAgentId),
    index("confirmed_memories_source_owner_session_id_idx").on(table.sourceOwnerSessionId),
    check(
      "confirmed_memories_deleted_at_matches_status",
      sql`(${table.status} = 'deleted') = (${table.deletedAt} IS NOT NULL)`,
    ),
  ],
);

/** SafetyReport — owner report of a message, thread, agent, or account (FEAT-011). */
export const safetyReports = pgTable(
  "safety_reports",
  {
    id: text("id").primaryKey(),
    reporterAccountId: text("reporter_account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    reportedAccountId: text("reported_account_id").references(() => accounts.id, {
      onDelete: "set null",
    }),
    reportedFriendshipId: text("reported_friendship_id").references(() => friendships.id, {
      onDelete: "set null",
    }),
    reportedPersonalAgentId: text("reported_personal_agent_id").references(
      () => personalAgents.id,
      { onDelete: "set null" },
    ),
    reportedFriendThreadId: text("reported_friend_thread_id").references(
      () => friendThreads.id,
      { onDelete: "set null" },
    ),
    reportedThreadMessageId: text("reported_thread_message_id").references(
      () => threadMessages.id,
      { onDelete: "set null" },
    ),
    reportedActionLogEntryId: text("reported_action_log_entry_id").references(
      () => actionLogEntries.id,
      { onDelete: "set null" },
    ),
    reasonCode: safetyReportReasonEnum("reason_code").notNull().default("other"),
    descriptionText: varchar("description_text", { length: 2000 }),
    status: safetyReportStatusEnum("status").notNull().default("open"),
    createdAt: createdAt(),
    closedAt: timestamp("closed_at", { withTimezone: true, mode: "date" }),
  },
  (table) => [
    index("safety_reports_reporter_account_id_idx").on(table.reporterAccountId),
    index("safety_reports_reported_account_id_idx").on(table.reportedAccountId),
    index("safety_reports_reported_friendship_id_idx").on(table.reportedFriendshipId),
    index("safety_reports_reported_personal_agent_id_idx").on(table.reportedPersonalAgentId),
    index("safety_reports_reported_friend_thread_id_idx").on(table.reportedFriendThreadId),
    index("safety_reports_reported_thread_message_id_idx").on(table.reportedThreadMessageId),
    index("safety_reports_reported_action_log_entry_id_idx").on(
      table.reportedActionLogEntryId,
    ),
    index("safety_reports_status_idx").on(table.status),
    check(
      "safety_reports_closed_at_matches_status",
      sql`(${table.status} = 'open' AND ${table.closedAt} IS NULL) OR (${table.status} IN ('actioned', 'dismissed') AND ${table.closedAt} IS NOT NULL)`,
    ),
  ],
);

/** ModelUsageRecord — measured model step cost and tokens (NFR-020–NFR-022). */
export const modelUsageRecords = pgTable(
  "model_usage_records",
  {
    id: text("id").primaryKey(),
    featureId: varchar("feature_id", { length: 8 }).notNull(),
    accountId: text("account_id").references(() => accounts.id, { onDelete: "set null" }),
    personalAgentId: text("personal_agent_id").references(() => personalAgents.id, {
      onDelete: "set null",
    }),
    ownerSessionId: text("owner_session_id").references(() => ownerSessions.id, {
      onDelete: "set null",
    }),
    friendThreadId: text("friend_thread_id").references(() => friendThreads.id, {
      onDelete: "set null",
    }),
    provider: varchar("provider", { length: 100 }).notNull(),
    modelVersion: varchar("model_version", { length: 100 }).notNull(),
    inputTokens: integer("input_tokens").notNull(),
    outputTokens: integer("output_tokens").notNull(),
    costMinor: integer("cost_minor").notNull(),
    costCurrency: varchar("cost_currency", { length: 3 }).notNull(),
    createdAt: createdAt(),
  },
  (table) => [
    index("model_usage_records_account_id_idx").on(table.accountId),
    index("model_usage_records_personal_agent_id_idx").on(table.personalAgentId),
    index("model_usage_records_owner_session_id_idx").on(table.ownerSessionId),
    index("model_usage_records_friend_thread_id_idx").on(table.friendThreadId),
    index("model_usage_records_feature_id_idx").on(table.featureId, table.createdAt),
    check(
      "model_usage_records_feature_id_format",
      sql`${table.featureId} ~ '^FEAT-[0-9]{3}$'`,
    ),
    check(
      "model_usage_records_tokens_nonnegative",
      sql`${table.inputTokens} >= 0 AND ${table.outputTokens} >= 0`,
    ),
    check(
      "model_usage_records_cost_nonnegative",
      sql`${table.costMinor} >= 0`,
    ),
    check(
      "model_usage_records_cost_currency_format",
      sql`${table.costCurrency} ~ '^[A-Z]{3}$'`,
    ),
  ],
);

/** LegalAcceptance — one owner acceptance of a published legal version. */
export const legalAcceptances = pgTable(
  "legal_acceptances",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    documentType: legalDocumentTypeEnum("document_type").notNull(),
    documentVersion: varchar("document_version", { length: 50 }).notNull(),
    acceptedAt: timestamp("accepted_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    createdAt: createdAt(),
  },
  (table) => [
    uniqueIndex("legal_acceptances_account_document_version_unique").on(
      table.accountId,
      table.documentType,
      table.documentVersion,
    ),
    index("legal_acceptances_account_id_idx").on(table.accountId),
  ],
);

/** Notification — owner-visible in-app notification (FEAT-013). */
export const notifications = pgTable(
  "notifications",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    kind: notificationKindEnum("kind").notNull(),
    summary: varchar("summary", { length: 500 }).notNull(),
    actingPersonalAgentId: text("acting_personal_agent_id").references(
      () => personalAgents.id,
      { onDelete: "set null" },
    ),
    friendshipId: text("friendship_id").references(() => friendships.id, {
      onDelete: "set null",
    }),
    friendThreadId: text("friend_thread_id").references(() => friendThreads.id, {
      onDelete: "set null",
    }),
    approvalRequestId: text("approval_request_id").references(() => approvalRequests.id, {
      onDelete: "set null",
    }),
    connectedActionId: text("connected_action_id").references(() => connectedActions.id, {
      onDelete: "set null",
    }),
    safetyReportId: text("safety_report_id").references(() => safetyReports.id, {
      onDelete: "set null",
    }),
    readAt: timestamp("read_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
  },
  (table) => [
    index("notifications_account_created_idx").on(table.accountId, table.createdAt),
    index("notifications_account_read_idx").on(table.accountId, table.readAt),
    index("notifications_acting_personal_agent_id_idx").on(table.actingPersonalAgentId),
    index("notifications_friendship_id_idx").on(table.friendshipId),
    index("notifications_friend_thread_id_idx").on(table.friendThreadId),
    index("notifications_approval_request_id_idx").on(table.approvalRequestId),
    index("notifications_connected_action_id_idx").on(table.connectedActionId),
    index("notifications_safety_report_id_idx").on(table.safetyReportId),
  ],
);

/** OwnerProfile — exactly one profile per owner (FEAT-001, FEAT-010). */
export const ownerProfiles = pgTable(
  "owner_profiles",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    availabilityText: varchar("availability_text", { length: 2000 }).notNull(),
    preferencesText: varchar("preferences_text", { length: 2000 }).notNull(),
    boundariesText: varchar("boundaries_text", { length: 2000 }).notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [uniqueIndex("owner_profiles_account_id_unique").on(table.accountId)],
);

/** PaymentMethod — provider-hosted method reference, never card data (NFR-038). */
export const paymentMethods = pgTable(
  "payment_methods",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    provider: paymentProviderEnum("provider").notNull(),
    providerReference: text("provider_reference").notNull(),
    label: varchar("label", { length: 100 }).notNull(),
    brand: varchar("brand", { length: 30 }).notNull(),
    last4: varchar("last4", { length: 4 }).notNull(),
    isDefault: boolean("is_default").notNull().default(false),
    status: paymentStatusEnum("status").notNull().default("active"),
    connectedAt: timestamp("connected_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    revokedAt: timestamp("revoked_at", { withTimezone: true, mode: "date" }),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("payment_methods_account_id_idx").on(table.accountId),
    index("payment_methods_status_idx").on(table.status),
    check("payment_methods_last4_format", sql`${table.last4} ~ '^[0-9]{4}$'`),
    check(
      "payment_methods_revoked_at_matches_status",
      sql`(${table.status} = 'revoked' AND ${table.revokedAt} IS NOT NULL) OR (${table.status} IN ('active', 'expired') AND ${table.revokedAt} IS NULL)`,
    ),
  ],
);

/** PrivacyRequest — access, export, correction, or erasure request. */
export const privacyRequests = pgTable(
  "privacy_requests",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    requestType: privacyRequestTypeEnum("request_type").notNull(),
    status: privacyRequestStatusEnum("status").notNull().default("open"),
    requestedAt: timestamp("requested_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    completedAt: timestamp("completed_at", { withTimezone: true, mode: "date" }),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("privacy_requests_account_id_idx").on(table.accountId, table.requestedAt),
    index("privacy_requests_status_idx").on(table.status),
    check(
      "privacy_requests_completed_at_matches_status",
      sql`(${table.status} IN ('open', 'inProgress') AND ${table.completedAt} IS NULL) OR (${table.status} IN ('completed', 'rejected') AND ${table.completedAt} IS NOT NULL)`,
    ),
  ],
);

/** DeviceRegistration — push registration token for one owner device (C-052). */
export const deviceRegistrations = pgTable(
  "device_registrations",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    platform: devicePlatformEnum("platform").notNull(),
    pushToken: varchar("push_token", { length: 500 }).notNull(),
    status: deviceStatusEnum("status").notNull().default("active"),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("device_registrations_account_id_idx").on(table.accountId),
    index("device_registrations_account_status_idx").on(table.accountId, table.status),
    uniqueIndex("device_registrations_push_token_unique").on(table.pushToken),
  ],
);

/** AccountSession — revocable signed-in session (NFR-017). */
export const accountSessions = pgTable(
  "account_sessions",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id")
      .notNull()
      .references(() => accounts.id, { onDelete: "cascade" }),
    deviceLabel: varchar("device_label", { length: 100 }).notNull(),
    platform: devicePlatformEnum("platform").notNull(),
    lastActiveAt: timestamp("last_active_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    status: accountSessionStatusEnum("status").notNull().default("active"),
    revokedAt: timestamp("revoked_at", { withTimezone: true, mode: "date" }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    index("account_sessions_account_id_idx").on(table.accountId, table.status),
    check(
      "account_sessions_revoked_at_matches_status",
      sql`(${table.status} = 'revoked') = (${table.revokedAt} IS NOT NULL)`,
    ),
  ],
);

/** LegalDocument — published Terms, Privacy, or AI disclosure version. */
export const legalDocuments = pgTable(
  "legal_documents",
  {
    id: text("id").primaryKey(),
    documentType: legalDocumentTypeEnum("document_type").notNull(),
    version: varchar("version", { length: 50 }).notNull(),
    title: varchar("title", { length: 200 }).notNull(),
    bodyText: varchar("body_text", { length: 100000 }).notNull(),
    effectiveAt: timestamp("effective_at", { withTimezone: true, mode: "date" }).notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (table) => [
    uniqueIndex("legal_documents_type_version_unique").on(
      table.documentType,
      table.version,
    ),
    index("legal_documents_type_effective_at_idx").on(
      table.documentType,
      table.effectiveAt,
    ),
  ],
);

/**
 * Private tables that are intentionally outside the 27 public product
 * entities and outside the owner export (NFR-019, FEAT-014).
 */
export const privateSchema = pgSchema("private");

/**
 * Private append-only, hash-chained audit record (NFR-019, NFR-033).
 *
 * Audit records are not product entities, have no foreign-key cascade to
 * owner data, and are retained independently of account deletion for the
 * NFR-033 12-month window.
 */
export const auditRecords = privateSchema.table(
  "audit_records",
  {
    id: text("id").primaryKey(),
    sequence: integer("sequence").notNull(),
    eventType: varchar("event_type", { length: 100 }).notNull(),
    actor: text("actor").notNull(),
    actorKind: varchar("actor_kind", { length: 32 }).notNull(),
    accountId: text("account_id").notNull(),
    privacyRequestId: text("privacy_request_id"),
    occurredAt: timestamp("occurred_at", { withTimezone: true, mode: "date" }).notNull(),
    correlationId: text("correlation_id"),
    previousHash: varchar("previous_hash", { length: 64 }).notNull(),
    hash: varchar("hash", { length: 64 }).notNull(),
  },
  (table) => [
    uniqueIndex("audit_records_sequence_unique").on(table.sequence),
    index("audit_records_account_id_idx").on(table.accountId, table.occurredAt),
    check("audit_records_sequence_positive", sql`${table.sequence} > 0`),
    check(
      "audit_records_actor_kind_valid",
      sql`${table.actorKind} IN ('owner', 'personalAgent', 'system', 'support')`,
    ),
    check(
      "audit_records_previous_hash_format",
      sql`${table.previousHash} ~ '^[a-f0-9]{64}$'`,
    ),
    check("audit_records_hash_format", sql`${table.hash} ~ '^[a-f0-9]{64}$'`),
  ],
);

/**
 * Private ephemeral proposal draft (FEAT-003, FEAT-004, NFR-046).
 *
 * Drafts are transport-only and never a persisted product entity or part of
 * the C-017 owner export. A draft expires 24 hours after creation, is deleted
 * immediately on confirmation, cancellation, or source session close/delete,
 * and is pruned by the worker. `payload` carries the structured proposal shown
 * by C-027 until the owner acts on it.
 */
export const proposalDrafts = privateSchema.table(
  "proposal_drafts",
  {
    id: text("id").primaryKey(),
    accountId: text("account_id").notNull(),
    ownerSessionId: text("owner_session_id")
      .notNull()
      .references(() => ownerSessions.id, { onDelete: "cascade" }),
    kind: varchar("kind", { length: 32 }).notNull(),
    payload: jsonb("payload").$type<Record<string, unknown>>().notNull(),
    createdAt: timestamp("created_at", { withTimezone: true, mode: "date" })
      .notNull()
      .defaultNow(),
    expiresAt: timestamp("expires_at", { withTimezone: true, mode: "date" }).notNull(),
  },
  (table) => [
    index("proposal_drafts_owner_session_id_idx").on(table.ownerSessionId),
    index("proposal_drafts_account_id_idx").on(table.accountId),
    index("proposal_drafts_expires_at_idx").on(table.expiresAt),
    check(
      "proposal_drafts_kind_valid",
      sql`${table.kind} IN ('friendThread', 'addParticipant')`,
    ),
    check(
      "proposal_drafts_expires_after_creation",
      sql`${table.expiresAt} > ${table.createdAt}`,
    ),
  ],
);

export const schema = {
  accounts,
  personalAgents,
  friendships,
  friendGroups,
  friendGroupMembers,
  ownerSessions,
  sessionMessages,
  friendThreads,
  threadParticipants,
  threadMessages,
  policyRules,
  responseDesigns,
  approvalRequests,
  connectedAccounts,
  connectedActions,
  actionLogEntries,
  confirmedMemories,
  safetyReports,
  modelUsageRecords,
  legalAcceptances,
  notifications,
  ownerProfiles,
  paymentMethods,
  privacyRequests,
  deviceRegistrations,
  accountSessions,
  legalDocuments,
  auditRecords,
  proposalDrafts,
};

export type Account = typeof accounts.$inferSelect;
export type NewAccount = typeof accounts.$inferInsert;
export type PersonalAgent = typeof personalAgents.$inferSelect;
export type NewPersonalAgent = typeof personalAgents.$inferInsert;
export type Friendship = typeof friendships.$inferSelect;
export type NewFriendship = typeof friendships.$inferInsert;
export type FriendGroup = typeof friendGroups.$inferSelect;
export type NewFriendGroup = typeof friendGroups.$inferInsert;
export type FriendGroupMember = typeof friendGroupMembers.$inferSelect;
export type NewFriendGroupMember = typeof friendGroupMembers.$inferInsert;
export type OwnerSession = typeof ownerSessions.$inferSelect;
export type NewOwnerSession = typeof ownerSessions.$inferInsert;
export type SessionMessage = typeof sessionMessages.$inferSelect;
export type NewSessionMessage = typeof sessionMessages.$inferInsert;
export type FriendThread = typeof friendThreads.$inferSelect;
export type NewFriendThread = typeof friendThreads.$inferInsert;
export type ThreadParticipant = typeof threadParticipants.$inferSelect;
export type NewThreadParticipant = typeof threadParticipants.$inferInsert;
export type ThreadMessage = typeof threadMessages.$inferSelect;
export type NewThreadMessage = typeof threadMessages.$inferInsert;
export type PolicyRule = typeof policyRules.$inferSelect;
export type NewPolicyRule = typeof policyRules.$inferInsert;
export type ResponseDesign = typeof responseDesigns.$inferSelect;
export type NewResponseDesign = typeof responseDesigns.$inferInsert;
export type ApprovalRequest = typeof approvalRequests.$inferSelect;
export type NewApprovalRequest = typeof approvalRequests.$inferInsert;
export type ConnectedAccount = typeof connectedAccounts.$inferSelect;
export type NewConnectedAccount = typeof connectedAccounts.$inferInsert;
export type ConnectedAction = typeof connectedActions.$inferSelect;
export type NewConnectedAction = typeof connectedActions.$inferInsert;
export type ActionLogEntry = typeof actionLogEntries.$inferSelect;
export type NewActionLogEntry = typeof actionLogEntries.$inferInsert;
export type ConfirmedMemory = typeof confirmedMemories.$inferSelect;
export type NewConfirmedMemory = typeof confirmedMemories.$inferInsert;
export type SafetyReport = typeof safetyReports.$inferSelect;
export type NewSafetyReport = typeof safetyReports.$inferInsert;
export type ModelUsageRecord = typeof modelUsageRecords.$inferSelect;
export type NewModelUsageRecord = typeof modelUsageRecords.$inferInsert;
export type LegalAcceptance = typeof legalAcceptances.$inferSelect;
export type NewLegalAcceptance = typeof legalAcceptances.$inferInsert;
export type Notification = typeof notifications.$inferSelect;
export type NewNotification = typeof notifications.$inferInsert;
export type OwnerProfile = typeof ownerProfiles.$inferSelect;
export type NewOwnerProfile = typeof ownerProfiles.$inferInsert;
export type PaymentMethod = typeof paymentMethods.$inferSelect;
export type NewPaymentMethod = typeof paymentMethods.$inferInsert;
export type PrivacyRequest = typeof privacyRequests.$inferSelect;
export type NewPrivacyRequest = typeof privacyRequests.$inferInsert;
export type DeviceRegistration = typeof deviceRegistrations.$inferSelect;
export type NewDeviceRegistration = typeof deviceRegistrations.$inferInsert;
export type AccountSession = typeof accountSessions.$inferSelect;
export type NewAccountSession = typeof accountSessions.$inferInsert;
export type LegalDocument = typeof legalDocuments.$inferSelect;
export type NewLegalDocument = typeof legalDocuments.$inferInsert;
export type AuditRecordRow = typeof auditRecords.$inferSelect;
export type NewAuditRecordRow = typeof auditRecords.$inferInsert;
export type ProposalDraftRow = typeof proposalDrafts.$inferSelect;
export type NewProposalDraftRow = typeof proposalDrafts.$inferInsert;
