CREATE TYPE "public"."account_session_status" AS ENUM('active', 'revoked');--> statement-breakpoint
CREATE TYPE "public"."account_status" AS ENUM('active', 'deactivated', 'deleted');--> statement-breakpoint
CREATE TYPE "public"."action_category" AS ENUM('messaging', 'scheduling', 'dataSharing', 'purchases');--> statement-breakpoint
CREATE TYPE "public"."action_log_actor_kind" AS ENUM('personalAgent', 'owner', 'system', 'support');--> statement-breakpoint
CREATE TYPE "public"."action_log_outcome" AS ENUM('completed', 'denied', 'failed', 'approvalRequired', 'undone', 'undoUnavailable', 'recorded');--> statement-breakpoint
CREATE TYPE "public"."approval_action_type" AS ENUM('email', 'calendar', 'purchase', 'contract', 'other');--> statement-breakpoint
CREATE TYPE "public"."approval_reason" AS ENUM('highRisk', 'overSpendLimit', 'contract');--> statement-breakpoint
CREATE TYPE "public"."approval_status" AS ENUM('pending', 'approved', 'denied');--> statement-breakpoint
CREATE TYPE "public"."confirmed_memory_status" AS ENUM('active', 'deleted');--> statement-breakpoint
CREATE TYPE "public"."connected_account_provider" AS ENUM('google', 'microsoft');--> statement-breakpoint
CREATE TYPE "public"."connected_account_status" AS ENUM('connected', 'revoked', 'expired');--> statement-breakpoint
CREATE TYPE "public"."connected_action_status" AS ENUM('proposed', 'executed', 'failed', 'denied', 'unknown');--> statement-breakpoint
CREATE TYPE "public"."connected_action_type" AS ENUM('emailSend', 'calendarCreate', 'calendarUpdate', 'purchase', 'other');--> statement-breakpoint
CREATE TYPE "public"."consent_status" AS ENUM('pending', 'consented', 'declined', 'withdrawn');--> statement-breakpoint
CREATE TYPE "public"."device_platform" AS ENUM('ios', 'android');--> statement-breakpoint
CREATE TYPE "public"."device_status" AS ENUM('active', 'revoked');--> statement-breakpoint
CREATE TYPE "public"."friend_thread_status" AS ENUM('pending', 'active', 'closed');--> statement-breakpoint
CREATE TYPE "public"."friendship_status" AS ENUM('pending', 'active', 'blocked', 'withdrawn');--> statement-breakpoint
CREATE TYPE "public"."legal_document_type" AS ENUM('terms', 'privacy', 'aiDisclosure');--> statement-breakpoint
CREATE TYPE "public"."message_sender_kind" AS ENUM('owner', 'personalAgent');--> statement-breakpoint
CREATE TYPE "public"."negotiation_status" AS ENUM('proposed', 'confirmed', 'needsApproval', 'blocked');--> statement-breakpoint
CREATE TYPE "public"."notification_kind" AS ENUM('friendInvitation', 'joinRequest', 'negotiationOutcome', 'approvalRequest', 'actionResult', 'safety', 'system');--> statement-breakpoint
CREATE TYPE "public"."owner_session_status" AS ENUM('active', 'closed', 'deleted');--> statement-breakpoint
CREATE TYPE "public"."payment_provider" AS ENUM('stripe');--> statement-breakpoint
CREATE TYPE "public"."payment_status" AS ENUM('active', 'expired', 'revoked');--> statement-breakpoint
CREATE TYPE "public"."personal_agent_status" AS ENUM('active', 'paused', 'suspended');--> statement-breakpoint
CREATE TYPE "public"."policy_effect" AS ENUM('allow', 'deny', 'approvalRequired');--> statement-breakpoint
CREATE TYPE "public"."policy_scope_type" AS ENUM('friend', 'friendGroup', 'allFriends');--> statement-breakpoint
CREATE TYPE "public"."privacy_request_status" AS ENUM('open', 'inProgress', 'completed', 'rejected');--> statement-breakpoint
CREATE TYPE "public"."privacy_request_type" AS ENUM('access', 'export', 'correction', 'erasure');--> statement-breakpoint
CREATE TYPE "public"."safety_report_reason" AS ENUM('impersonation', 'unwantedContact', 'harmfulContent', 'spam', 'other');--> statement-breakpoint
CREATE TYPE "public"."safety_report_status" AS ENUM('open', 'actioned', 'dismissed');--> statement-breakpoint
CREATE TYPE "public"."thread_control_mode" AS ENUM('agentActive', 'ownerTakeover');--> statement-breakpoint
CREATE TYPE "public"."thread_joining_status" AS ENUM('invited', 'confirmed', 'declined', 'left', 'blocked');--> statement-breakpoint
CREATE TYPE "public"."undo_status" AS ENUM('notApplicable', 'available', 'undone', 'unavailable', 'failed');--> statement-breakpoint
CREATE TABLE "account_sessions" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"device_label" varchar(100) NOT NULL,
	"platform" "device_platform" NOT NULL,
	"last_active_at" timestamp with time zone DEFAULT now() NOT NULL,
	"status" "account_session_status" DEFAULT 'active' NOT NULL,
	"revoked_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "account_sessions_revoked_at_matches_status" CHECK (("account_sessions"."status" = 'revoked') = ("account_sessions"."revoked_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "accounts" (
	"id" text PRIMARY KEY NOT NULL,
	"external_subject_id" text NOT NULL,
	"email" text NOT NULL,
	"pending_email" text,
	"email_verified_at" timestamp with time zone,
	"age_confirmed_at" timestamp with time zone,
	"onboarding_completed_at" timestamp with time zone,
	"mfa_enabled" boolean DEFAULT false NOT NULL,
	"credential_updated_at" timestamp with time zone,
	"display_name" varchar(100) NOT NULL,
	"status" "account_status" DEFAULT 'active' NOT NULL,
	"locale" varchar(20) NOT NULL,
	"spend_limit_minor" integer,
	"spend_currency" varchar(3),
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "accounts_spend_limit_nonnegative" CHECK ("accounts"."spend_limit_minor" IS NULL OR "accounts"."spend_limit_minor" >= 0),
	CONSTRAINT "accounts_spend_currency_format" CHECK ("accounts"."spend_currency" IS NULL OR "accounts"."spend_currency" ~ '^[A-Z]{3}$'),
	CONSTRAINT "accounts_spend_currency_pairs_with_limit" CHECK (("accounts"."spend_limit_minor" IS NULL) = ("accounts"."spend_currency" IS NULL))
);
--> statement-breakpoint
CREATE TABLE "action_log_entries" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text,
	"actor_kind" "action_log_actor_kind" NOT NULL,
	"owner_session_id" text,
	"friend_thread_id" text,
	"approval_request_id" text,
	"connected_action_id" text,
	"summary" varchar(2000) NOT NULL,
	"outcome" "action_log_outcome" NOT NULL,
	"undo_status" "undo_status" NOT NULL,
	"related_entry_id" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "action_log_entries_not_self_related" CHECK ("action_log_entries"."related_entry_id" IS NULL OR "action_log_entries"."related_entry_id" <> "action_log_entries"."id")
);
--> statement-breakpoint
CREATE TABLE "approval_requests" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"owner_session_id" text,
	"friend_thread_id" text,
	"action_category" "action_category" NOT NULL,
	"action_type" "approval_action_type" NOT NULL,
	"action_summary" varchar(1000) NOT NULL,
	"counterparty_label" varchar(200) NOT NULL,
	"amount_minor" integer,
	"amount_currency" varchar(3),
	"approval_reason" "approval_reason",
	"status" "approval_status" DEFAULT 'pending' NOT NULL,
	"decided_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "approval_requests_amount_nonnegative" CHECK ("approval_requests"."amount_minor" IS NULL OR "approval_requests"."amount_minor" >= 0),
	CONSTRAINT "approval_requests_amount_currency_pair" CHECK (("approval_requests"."amount_minor" IS NULL) = ("approval_requests"."amount_currency" IS NULL)),
	CONSTRAINT "approval_requests_amount_currency_format" CHECK ("approval_requests"."amount_currency" IS NULL OR "approval_requests"."amount_currency" ~ '^[A-Z]{3}$'),
	CONSTRAINT "approval_requests_decided_at_matches_status" CHECK (("approval_requests"."status" = 'pending') = ("approval_requests"."decided_at" IS NULL))
);
--> statement-breakpoint
CREATE TABLE "confirmed_memories" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"source_owner_session_id" text,
	"label" varchar(100) NOT NULL,
	"detail_text" varchar(5000) NOT NULL,
	"status" "confirmed_memory_status" DEFAULT 'active' NOT NULL,
	"confirmed_at" timestamp with time zone DEFAULT now() NOT NULL,
	"deleted_at" timestamp with time zone,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "confirmed_memories_deleted_at_matches_status" CHECK (("confirmed_memories"."status" = 'deleted') = ("confirmed_memories"."deleted_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "connected_accounts" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"provider" "connected_account_provider" NOT NULL,
	"provider_account_label" varchar(200) NOT NULL,
	"external_account_id" text NOT NULL,
	"secret_reference" text NOT NULL,
	"status" "connected_account_status" DEFAULT 'connected' NOT NULL,
	"connected_at" timestamp with time zone DEFAULT now() NOT NULL,
	"revoked_at" timestamp with time zone,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "connected_accounts_revoked_at_matches_status" CHECK (("connected_accounts"."status" = 'connected' AND "connected_accounts"."revoked_at" IS NULL) OR ("connected_accounts"."status" IN ('revoked', 'expired') AND "connected_accounts"."revoked_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "connected_actions" (
	"id" text PRIMARY KEY NOT NULL,
	"connected_account_id" text NOT NULL,
	"approval_request_id" text,
	"personal_agent_id" text NOT NULL,
	"action_type" "connected_action_type" NOT NULL,
	"target_summary" varchar(1000) NOT NULL,
	"amount_minor" integer,
	"amount_currency" varchar(3),
	"idempotency_key" varchar(128) NOT NULL,
	"status" "connected_action_status" DEFAULT 'proposed' NOT NULL,
	"result_summary" varchar(2000),
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"completed_at" timestamp with time zone,
	CONSTRAINT "connected_actions_amount_nonnegative" CHECK ("connected_actions"."amount_minor" IS NULL OR "connected_actions"."amount_minor" >= 0),
	CONSTRAINT "connected_actions_purchase_amount_pair" CHECK (("connected_actions"."action_type" = 'purchase' AND "connected_actions"."amount_minor" IS NOT NULL AND "connected_actions"."amount_currency" IS NOT NULL) OR ("connected_actions"."action_type" <> 'purchase' AND "connected_actions"."amount_minor" IS NULL AND "connected_actions"."amount_currency" IS NULL)),
	CONSTRAINT "connected_actions_amount_currency_format" CHECK ("connected_actions"."amount_currency" IS NULL OR "connected_actions"."amount_currency" ~ '^[A-Z]{3}$'),
	CONSTRAINT "connected_actions_completed_at_state" CHECK (("connected_actions"."status" IN ('executed', 'failed', 'denied') AND "connected_actions"."completed_at" IS NOT NULL) OR ("connected_actions"."status" IN ('proposed', 'unknown')))
);
--> statement-breakpoint
CREATE TABLE "device_registrations" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"platform" "device_platform" NOT NULL,
	"push_token" varchar(500) NOT NULL,
	"status" "device_status" DEFAULT 'active' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "friend_group_members" (
	"id" text PRIMARY KEY NOT NULL,
	"friend_group_id" text NOT NULL,
	"member_account_id" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "friend_groups" (
	"id" text PRIMARY KEY NOT NULL,
	"owner_account_id" text NOT NULL,
	"name" varchar(50) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "friend_threads" (
	"id" text PRIMARY KEY NOT NULL,
	"purpose" varchar(500) NOT NULL,
	"status" "friend_thread_status" DEFAULT 'pending' NOT NULL,
	"negotiation_status" "negotiation_status" DEFAULT 'proposed' NOT NULL,
	"closed_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "friend_threads_closed_at_matches_status" CHECK (("friend_threads"."status" = 'closed') = ("friend_threads"."closed_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "friendships" (
	"id" text PRIMARY KEY NOT NULL,
	"account_a_id" text NOT NULL,
	"account_b_id" text NOT NULL,
	"account_a_consent_status" "consent_status" DEFAULT 'pending' NOT NULL,
	"account_b_consent_status" "consent_status" DEFAULT 'pending' NOT NULL,
	"blocked_by_account_id" text,
	"status" "friendship_status" DEFAULT 'pending' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "friendships_distinct_accounts" CHECK ("friendships"."account_a_id" <> "friendships"."account_b_id"),
	CONSTRAINT "friendships_canonical_order" CHECK ("friendships"."account_a_id" < "friendships"."account_b_id"),
	CONSTRAINT "friendships_blocked_by_participant" CHECK ("friendships"."blocked_by_account_id" IS NULL OR "friendships"."blocked_by_account_id" IN ("friendships"."account_a_id", "friendships"."account_b_id")),
	CONSTRAINT "friendships_blocked_state_has_blocker" CHECK (("friendships"."status" = 'blocked') = ("friendships"."blocked_by_account_id" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "legal_acceptances" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"document_type" "legal_document_type" NOT NULL,
	"document_version" varchar(50) NOT NULL,
	"accepted_at" timestamp with time zone DEFAULT now() NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "legal_documents" (
	"id" text PRIMARY KEY NOT NULL,
	"document_type" "legal_document_type" NOT NULL,
	"version" varchar(50) NOT NULL,
	"title" varchar(200) NOT NULL,
	"body_text" varchar(100000) NOT NULL,
	"effective_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "model_usage_records" (
	"id" text PRIMARY KEY NOT NULL,
	"feature_id" varchar(8) NOT NULL,
	"account_id" text,
	"personal_agent_id" text,
	"owner_session_id" text,
	"friend_thread_id" text,
	"provider" varchar(100) NOT NULL,
	"model_version" varchar(100) NOT NULL,
	"input_tokens" integer NOT NULL,
	"output_tokens" integer NOT NULL,
	"cost_minor" integer NOT NULL,
	"cost_currency" varchar(3) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "model_usage_records_feature_id_format" CHECK ("model_usage_records"."feature_id" ~ '^FEAT-[0-9]{3}$'),
	CONSTRAINT "model_usage_records_tokens_nonnegative" CHECK ("model_usage_records"."input_tokens" >= 0 AND "model_usage_records"."output_tokens" >= 0),
	CONSTRAINT "model_usage_records_cost_nonnegative" CHECK ("model_usage_records"."cost_minor" >= 0),
	CONSTRAINT "model_usage_records_cost_currency_format" CHECK ("model_usage_records"."cost_currency" ~ '^[A-Z]{3}$')
);
--> statement-breakpoint
CREATE TABLE "notifications" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"kind" "notification_kind" NOT NULL,
	"summary" varchar(500) NOT NULL,
	"acting_personal_agent_id" text,
	"friendship_id" text,
	"friend_thread_id" text,
	"approval_request_id" text,
	"connected_action_id" text,
	"safety_report_id" text,
	"read_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "owner_profiles" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"availability_text" varchar(2000) NOT NULL,
	"preferences_text" varchar(2000) NOT NULL,
	"boundaries_text" varchar(2000) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "owner_sessions" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"title" varchar(100) NOT NULL,
	"preview_text" varchar(200) DEFAULT '' NOT NULL,
	"status" "owner_session_status" DEFAULT 'active' NOT NULL,
	"deleted_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "owner_sessions_deleted_at_matches_status" CHECK (("owner_sessions"."status" = 'deleted') = ("owner_sessions"."deleted_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "payment_methods" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"provider" "payment_provider" NOT NULL,
	"provider_reference" text NOT NULL,
	"label" varchar(100) NOT NULL,
	"brand" varchar(30) NOT NULL,
	"last4" varchar(4) NOT NULL,
	"is_default" boolean DEFAULT false NOT NULL,
	"status" "payment_status" DEFAULT 'active' NOT NULL,
	"connected_at" timestamp with time zone DEFAULT now() NOT NULL,
	"revoked_at" timestamp with time zone,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "payment_methods_last4_format" CHECK ("payment_methods"."last4" ~ '^[0-9]{4}$'),
	CONSTRAINT "payment_methods_revoked_at_matches_status" CHECK (("payment_methods"."status" = 'revoked' AND "payment_methods"."revoked_at" IS NOT NULL) OR ("payment_methods"."status" IN ('active', 'expired') AND "payment_methods"."revoked_at" IS NULL))
);
--> statement-breakpoint
CREATE TABLE "personal_agents" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"status" "personal_agent_status" DEFAULT 'active' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "policy_rules" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"action_category" "action_category" NOT NULL,
	"scope_type" "policy_scope_type" NOT NULL,
	"scope_account_id" text,
	"scope_friend_group_id" text,
	"effect" "policy_effect" NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "policy_rules_scope_shape" CHECK (("policy_rules"."scope_type" = 'friend' AND "policy_rules"."scope_account_id" IS NOT NULL AND "policy_rules"."scope_friend_group_id" IS NULL) OR ("policy_rules"."scope_type" = 'friendGroup' AND "policy_rules"."scope_friend_group_id" IS NOT NULL AND "policy_rules"."scope_account_id" IS NULL) OR ("policy_rules"."scope_type" = 'allFriends' AND "policy_rules"."scope_account_id" IS NULL AND "policy_rules"."scope_friend_group_id" IS NULL))
);
--> statement-breakpoint
CREATE TABLE "privacy_requests" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"request_type" "privacy_request_type" NOT NULL,
	"status" "privacy_request_status" DEFAULT 'open' NOT NULL,
	"requested_at" timestamp with time zone DEFAULT now() NOT NULL,
	"completed_at" timestamp with time zone,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "privacy_requests_completed_at_matches_status" CHECK (("privacy_requests"."status" IN ('open', 'inProgress') AND "privacy_requests"."completed_at" IS NULL) OR ("privacy_requests"."status" IN ('completed', 'rejected') AND "privacy_requests"."completed_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "response_designs" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"instruction_text" varchar(2000) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "safety_reports" (
	"id" text PRIMARY KEY NOT NULL,
	"reporter_account_id" text NOT NULL,
	"reported_account_id" text,
	"reported_friendship_id" text,
	"reported_personal_agent_id" text,
	"reported_friend_thread_id" text,
	"reported_thread_message_id" text,
	"reported_action_log_entry_id" text,
	"reason_code" "safety_report_reason" DEFAULT 'other' NOT NULL,
	"description_text" varchar(2000),
	"status" "safety_report_status" DEFAULT 'open' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"closed_at" timestamp with time zone,
	CONSTRAINT "safety_reports_closed_at_matches_status" CHECK (("safety_reports"."status" = 'open' AND "safety_reports"."closed_at" IS NULL) OR ("safety_reports"."status" IN ('actioned', 'dismissed') AND "safety_reports"."closed_at" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "session_messages" (
	"id" text PRIMARY KEY NOT NULL,
	"owner_session_id" text NOT NULL,
	"sender_kind" "message_sender_kind" NOT NULL,
	"sender_account_id" text NOT NULL,
	"sender_personal_agent_id" text,
	"body" varchar(10000) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "session_messages_sender_agent_matches_kind" CHECK (("session_messages"."sender_kind" = 'personalAgent') = ("session_messages"."sender_personal_agent_id" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "thread_messages" (
	"id" text PRIMARY KEY NOT NULL,
	"friend_thread_id" text NOT NULL,
	"sender_kind" "message_sender_kind" NOT NULL,
	"sender_account_id" text NOT NULL,
	"sender_personal_agent_id" text,
	"body" varchar(10000) NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "thread_messages_sender_agent_matches_kind" CHECK (("thread_messages"."sender_kind" = 'personalAgent') = ("thread_messages"."sender_personal_agent_id" IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE "thread_participants" (
	"id" text PRIMARY KEY NOT NULL,
	"friend_thread_id" text NOT NULL,
	"account_id" text NOT NULL,
	"personal_agent_id" text NOT NULL,
	"joining_status" "thread_joining_status" DEFAULT 'invited' NOT NULL,
	"control_mode" "thread_control_mode" DEFAULT 'agentActive' NOT NULL,
	"confirmed_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "thread_participants_confirmed_at_matches_status" CHECK (("thread_participants"."joining_status" IN ('invited', 'declined') AND "thread_participants"."confirmed_at" IS NULL) OR ("thread_participants"."joining_status" IN ('confirmed', 'left') AND "thread_participants"."confirmed_at" IS NOT NULL) OR ("thread_participants"."joining_status" = 'blocked'))
);
--> statement-breakpoint
ALTER TABLE "account_sessions" ADD CONSTRAINT "account_sessions_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_approval_request_id_approval_requests_id_fk" FOREIGN KEY ("approval_request_id") REFERENCES "public"."approval_requests"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_connected_action_id_connected_actions_id_fk" FOREIGN KEY ("connected_action_id") REFERENCES "public"."connected_actions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "action_log_entries" ADD CONSTRAINT "action_log_entries_related_entry_id_action_log_entries_id_fk" FOREIGN KEY ("related_entry_id") REFERENCES "public"."action_log_entries"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "approval_requests" ADD CONSTRAINT "approval_requests_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "approval_requests" ADD CONSTRAINT "approval_requests_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "approval_requests" ADD CONSTRAINT "approval_requests_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "approval_requests" ADD CONSTRAINT "approval_requests_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "confirmed_memories" ADD CONSTRAINT "confirmed_memories_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "confirmed_memories" ADD CONSTRAINT "confirmed_memories_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "confirmed_memories" ADD CONSTRAINT "confirmed_memories_source_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("source_owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "connected_accounts" ADD CONSTRAINT "connected_accounts_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "connected_actions" ADD CONSTRAINT "connected_actions_connected_account_id_connected_accounts_id_fk" FOREIGN KEY ("connected_account_id") REFERENCES "public"."connected_accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "connected_actions" ADD CONSTRAINT "connected_actions_approval_request_id_approval_requests_id_fk" FOREIGN KEY ("approval_request_id") REFERENCES "public"."approval_requests"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "connected_actions" ADD CONSTRAINT "connected_actions_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "device_registrations" ADD CONSTRAINT "device_registrations_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friend_group_members" ADD CONSTRAINT "friend_group_members_friend_group_id_friend_groups_id_fk" FOREIGN KEY ("friend_group_id") REFERENCES "public"."friend_groups"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friend_group_members" ADD CONSTRAINT "friend_group_members_member_account_id_accounts_id_fk" FOREIGN KEY ("member_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friend_groups" ADD CONSTRAINT "friend_groups_owner_account_id_accounts_id_fk" FOREIGN KEY ("owner_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friendships" ADD CONSTRAINT "friendships_account_a_id_accounts_id_fk" FOREIGN KEY ("account_a_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friendships" ADD CONSTRAINT "friendships_account_b_id_accounts_id_fk" FOREIGN KEY ("account_b_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "friendships" ADD CONSTRAINT "friendships_blocked_by_account_id_accounts_id_fk" FOREIGN KEY ("blocked_by_account_id") REFERENCES "public"."accounts"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "legal_acceptances" ADD CONSTRAINT "legal_acceptances_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "model_usage_records" ADD CONSTRAINT "model_usage_records_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "model_usage_records" ADD CONSTRAINT "model_usage_records_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "model_usage_records" ADD CONSTRAINT "model_usage_records_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "model_usage_records" ADD CONSTRAINT "model_usage_records_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_acting_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("acting_personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_friendship_id_friendships_id_fk" FOREIGN KEY ("friendship_id") REFERENCES "public"."friendships"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_approval_request_id_approval_requests_id_fk" FOREIGN KEY ("approval_request_id") REFERENCES "public"."approval_requests"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_connected_action_id_connected_actions_id_fk" FOREIGN KEY ("connected_action_id") REFERENCES "public"."connected_actions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_safety_report_id_safety_reports_id_fk" FOREIGN KEY ("safety_report_id") REFERENCES "public"."safety_reports"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "owner_profiles" ADD CONSTRAINT "owner_profiles_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "owner_sessions" ADD CONSTRAINT "owner_sessions_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "owner_sessions" ADD CONSTRAINT "owner_sessions_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "payment_methods" ADD CONSTRAINT "payment_methods_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "personal_agents" ADD CONSTRAINT "personal_agents_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "policy_rules" ADD CONSTRAINT "policy_rules_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "policy_rules" ADD CONSTRAINT "policy_rules_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "policy_rules" ADD CONSTRAINT "policy_rules_scope_account_id_accounts_id_fk" FOREIGN KEY ("scope_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "policy_rules" ADD CONSTRAINT "policy_rules_scope_friend_group_id_friend_groups_id_fk" FOREIGN KEY ("scope_friend_group_id") REFERENCES "public"."friend_groups"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "privacy_requests" ADD CONSTRAINT "privacy_requests_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "response_designs" ADD CONSTRAINT "response_designs_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "response_designs" ADD CONSTRAINT "response_designs_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reporter_account_id_accounts_id_fk" FOREIGN KEY ("reporter_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_account_id_accounts_id_fk" FOREIGN KEY ("reported_account_id") REFERENCES "public"."accounts"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_friendship_id_friendships_id_fk" FOREIGN KEY ("reported_friendship_id") REFERENCES "public"."friendships"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("reported_personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("reported_friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_thread_message_id_thread_messages_id_fk" FOREIGN KEY ("reported_thread_message_id") REFERENCES "public"."thread_messages"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "safety_reports" ADD CONSTRAINT "safety_reports_reported_action_log_entry_id_action_log_entries_id_fk" FOREIGN KEY ("reported_action_log_entry_id") REFERENCES "public"."action_log_entries"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "session_messages" ADD CONSTRAINT "session_messages_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "session_messages" ADD CONSTRAINT "session_messages_sender_account_id_accounts_id_fk" FOREIGN KEY ("sender_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "session_messages" ADD CONSTRAINT "session_messages_sender_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("sender_personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_messages" ADD CONSTRAINT "thread_messages_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_messages" ADD CONSTRAINT "thread_messages_sender_account_id_accounts_id_fk" FOREIGN KEY ("sender_account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_messages" ADD CONSTRAINT "thread_messages_sender_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("sender_personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_participants" ADD CONSTRAINT "thread_participants_friend_thread_id_friend_threads_id_fk" FOREIGN KEY ("friend_thread_id") REFERENCES "public"."friend_threads"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_participants" ADD CONSTRAINT "thread_participants_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "thread_participants" ADD CONSTRAINT "thread_participants_personal_agent_id_personal_agents_id_fk" FOREIGN KEY ("personal_agent_id") REFERENCES "public"."personal_agents"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "account_sessions_account_id_idx" ON "account_sessions" USING btree ("account_id","status");--> statement-breakpoint
CREATE UNIQUE INDEX "accounts_email_unique" ON "accounts" USING btree ("email");--> statement-breakpoint
CREATE UNIQUE INDEX "accounts_email_lower_unique" ON "accounts" USING btree (lower("email"));--> statement-breakpoint
CREATE UNIQUE INDEX "accounts_external_subject_id_unique" ON "accounts" USING btree ("external_subject_id");--> statement-breakpoint
CREATE INDEX "accounts_status_idx" ON "accounts" USING btree ("status");--> statement-breakpoint
CREATE INDEX "action_log_entries_account_id_idx" ON "action_log_entries" USING btree ("account_id","created_at");--> statement-breakpoint
CREATE INDEX "action_log_entries_personal_agent_id_idx" ON "action_log_entries" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "action_log_entries_owner_session_id_idx" ON "action_log_entries" USING btree ("owner_session_id");--> statement-breakpoint
CREATE INDEX "action_log_entries_friend_thread_id_idx" ON "action_log_entries" USING btree ("friend_thread_id");--> statement-breakpoint
CREATE INDEX "action_log_entries_approval_request_id_idx" ON "action_log_entries" USING btree ("approval_request_id");--> statement-breakpoint
CREATE INDEX "action_log_entries_connected_action_id_idx" ON "action_log_entries" USING btree ("connected_action_id");--> statement-breakpoint
CREATE INDEX "action_log_entries_related_entry_id_idx" ON "action_log_entries" USING btree ("related_entry_id");--> statement-breakpoint
CREATE INDEX "approval_requests_account_id_idx" ON "approval_requests" USING btree ("account_id","status");--> statement-breakpoint
CREATE INDEX "approval_requests_personal_agent_id_idx" ON "approval_requests" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "approval_requests_owner_session_id_idx" ON "approval_requests" USING btree ("owner_session_id");--> statement-breakpoint
CREATE INDEX "approval_requests_friend_thread_id_idx" ON "approval_requests" USING btree ("friend_thread_id");--> statement-breakpoint
CREATE INDEX "confirmed_memories_account_id_idx" ON "confirmed_memories" USING btree ("account_id","status");--> statement-breakpoint
CREATE INDEX "confirmed_memories_personal_agent_id_idx" ON "confirmed_memories" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "confirmed_memories_source_owner_session_id_idx" ON "confirmed_memories" USING btree ("source_owner_session_id");--> statement-breakpoint
CREATE INDEX "connected_accounts_account_id_idx" ON "connected_accounts" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "connected_accounts_status_idx" ON "connected_accounts" USING btree ("status");--> statement-breakpoint
CREATE UNIQUE INDEX "connected_actions_idempotency_key_unique" ON "connected_actions" USING btree ("idempotency_key");--> statement-breakpoint
CREATE INDEX "connected_actions_connected_account_id_idx" ON "connected_actions" USING btree ("connected_account_id");--> statement-breakpoint
CREATE INDEX "connected_actions_approval_request_id_idx" ON "connected_actions" USING btree ("approval_request_id");--> statement-breakpoint
CREATE INDEX "connected_actions_personal_agent_id_idx" ON "connected_actions" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "connected_actions_status_idx" ON "connected_actions" USING btree ("status");--> statement-breakpoint
CREATE INDEX "device_registrations_account_id_idx" ON "device_registrations" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "device_registrations_account_status_idx" ON "device_registrations" USING btree ("account_id","status");--> statement-breakpoint
CREATE UNIQUE INDEX "device_registrations_push_token_unique" ON "device_registrations" USING btree ("push_token");--> statement-breakpoint
CREATE UNIQUE INDEX "friend_group_members_group_member_unique" ON "friend_group_members" USING btree ("friend_group_id","member_account_id");--> statement-breakpoint
CREATE INDEX "friend_group_members_member_account_id_idx" ON "friend_group_members" USING btree ("member_account_id");--> statement-breakpoint
CREATE INDEX "friend_groups_owner_account_id_idx" ON "friend_groups" USING btree ("owner_account_id");--> statement-breakpoint
CREATE INDEX "friend_threads_status_idx" ON "friend_threads" USING btree ("status");--> statement-breakpoint
CREATE UNIQUE INDEX "friendships_canonical_pair_unique" ON "friendships" USING btree ("account_a_id","account_b_id");--> statement-breakpoint
CREATE INDEX "friendships_account_b_idx" ON "friendships" USING btree ("account_b_id");--> statement-breakpoint
CREATE INDEX "friendships_status_idx" ON "friendships" USING btree ("status");--> statement-breakpoint
CREATE UNIQUE INDEX "legal_acceptances_account_document_version_unique" ON "legal_acceptances" USING btree ("account_id","document_type","document_version");--> statement-breakpoint
CREATE INDEX "legal_acceptances_account_id_idx" ON "legal_acceptances" USING btree ("account_id");--> statement-breakpoint
CREATE UNIQUE INDEX "legal_documents_type_version_unique" ON "legal_documents" USING btree ("document_type","version");--> statement-breakpoint
CREATE INDEX "legal_documents_type_effective_at_idx" ON "legal_documents" USING btree ("document_type","effective_at");--> statement-breakpoint
CREATE INDEX "model_usage_records_account_id_idx" ON "model_usage_records" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "model_usage_records_personal_agent_id_idx" ON "model_usage_records" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "model_usage_records_owner_session_id_idx" ON "model_usage_records" USING btree ("owner_session_id");--> statement-breakpoint
CREATE INDEX "model_usage_records_friend_thread_id_idx" ON "model_usage_records" USING btree ("friend_thread_id");--> statement-breakpoint
CREATE INDEX "model_usage_records_feature_id_idx" ON "model_usage_records" USING btree ("feature_id","created_at");--> statement-breakpoint
CREATE INDEX "notifications_account_created_idx" ON "notifications" USING btree ("account_id","created_at");--> statement-breakpoint
CREATE INDEX "notifications_account_read_idx" ON "notifications" USING btree ("account_id","read_at");--> statement-breakpoint
CREATE INDEX "notifications_acting_personal_agent_id_idx" ON "notifications" USING btree ("acting_personal_agent_id");--> statement-breakpoint
CREATE INDEX "notifications_friendship_id_idx" ON "notifications" USING btree ("friendship_id");--> statement-breakpoint
CREATE INDEX "notifications_friend_thread_id_idx" ON "notifications" USING btree ("friend_thread_id");--> statement-breakpoint
CREATE INDEX "notifications_approval_request_id_idx" ON "notifications" USING btree ("approval_request_id");--> statement-breakpoint
CREATE INDEX "notifications_connected_action_id_idx" ON "notifications" USING btree ("connected_action_id");--> statement-breakpoint
CREATE INDEX "notifications_safety_report_id_idx" ON "notifications" USING btree ("safety_report_id");--> statement-breakpoint
CREATE UNIQUE INDEX "owner_profiles_account_id_unique" ON "owner_profiles" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "owner_sessions_account_id_idx" ON "owner_sessions" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "owner_sessions_personal_agent_id_idx" ON "owner_sessions" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "owner_sessions_account_status_idx" ON "owner_sessions" USING btree ("account_id","status");--> statement-breakpoint
CREATE INDEX "payment_methods_account_id_idx" ON "payment_methods" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "payment_methods_status_idx" ON "payment_methods" USING btree ("status");--> statement-breakpoint
CREATE UNIQUE INDEX "personal_agents_account_id_unique" ON "personal_agents" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "personal_agents_status_idx" ON "personal_agents" USING btree ("status");--> statement-breakpoint
CREATE INDEX "policy_rules_account_id_idx" ON "policy_rules" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "policy_rules_personal_agent_id_idx" ON "policy_rules" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE INDEX "policy_rules_scope_account_id_idx" ON "policy_rules" USING btree ("scope_account_id");--> statement-breakpoint
CREATE INDEX "policy_rules_scope_friend_group_id_idx" ON "policy_rules" USING btree ("scope_friend_group_id");--> statement-breakpoint
CREATE INDEX "policy_rules_owner_category_idx" ON "policy_rules" USING btree ("account_id","personal_agent_id","action_category");--> statement-breakpoint
CREATE INDEX "privacy_requests_account_id_idx" ON "privacy_requests" USING btree ("account_id","requested_at");--> statement-breakpoint
CREATE INDEX "privacy_requests_status_idx" ON "privacy_requests" USING btree ("status");--> statement-breakpoint
CREATE UNIQUE INDEX "response_designs_personal_agent_id_unique" ON "response_designs" USING btree ("personal_agent_id");--> statement-breakpoint
CREATE UNIQUE INDEX "response_designs_account_id_unique" ON "response_designs" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reporter_account_id_idx" ON "safety_reports" USING btree ("reporter_account_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_account_id_idx" ON "safety_reports" USING btree ("reported_account_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_friendship_id_idx" ON "safety_reports" USING btree ("reported_friendship_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_personal_agent_id_idx" ON "safety_reports" USING btree ("reported_personal_agent_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_friend_thread_id_idx" ON "safety_reports" USING btree ("reported_friend_thread_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_thread_message_id_idx" ON "safety_reports" USING btree ("reported_thread_message_id");--> statement-breakpoint
CREATE INDEX "safety_reports_reported_action_log_entry_id_idx" ON "safety_reports" USING btree ("reported_action_log_entry_id");--> statement-breakpoint
CREATE INDEX "safety_reports_status_idx" ON "safety_reports" USING btree ("status");--> statement-breakpoint
CREATE INDEX "session_messages_owner_session_id_idx" ON "session_messages" USING btree ("owner_session_id","created_at");--> statement-breakpoint
CREATE INDEX "session_messages_sender_account_id_idx" ON "session_messages" USING btree ("sender_account_id");--> statement-breakpoint
CREATE INDEX "session_messages_sender_personal_agent_id_idx" ON "session_messages" USING btree ("sender_personal_agent_id");--> statement-breakpoint
CREATE INDEX "thread_messages_friend_thread_id_idx" ON "thread_messages" USING btree ("friend_thread_id","created_at");--> statement-breakpoint
CREATE INDEX "thread_messages_sender_account_id_idx" ON "thread_messages" USING btree ("sender_account_id");--> statement-breakpoint
CREATE INDEX "thread_messages_sender_personal_agent_id_idx" ON "thread_messages" USING btree ("sender_personal_agent_id");--> statement-breakpoint
CREATE UNIQUE INDEX "thread_participants_thread_account_unique" ON "thread_participants" USING btree ("friend_thread_id","account_id");--> statement-breakpoint
CREATE UNIQUE INDEX "thread_participants_thread_agent_unique" ON "thread_participants" USING btree ("friend_thread_id","personal_agent_id");--> statement-breakpoint
CREATE INDEX "thread_participants_account_id_idx" ON "thread_participants" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "thread_participants_personal_agent_id_idx" ON "thread_participants" USING btree ("personal_agent_id");