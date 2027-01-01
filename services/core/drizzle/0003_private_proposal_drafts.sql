CREATE TABLE "private"."proposal_drafts" (
	"id" text PRIMARY KEY NOT NULL,
	"account_id" text NOT NULL,
	"owner_session_id" text NOT NULL,
	"kind" varchar(32) NOT NULL,
	"payload" jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	CONSTRAINT "proposal_drafts_kind_valid" CHECK ("private"."proposal_drafts"."kind" IN ('friendThread', 'addParticipant')),
	CONSTRAINT "proposal_drafts_expires_after_creation" CHECK ("private"."proposal_drafts"."expires_at" > "private"."proposal_drafts"."created_at")
);
--> statement-breakpoint
ALTER TABLE "private"."proposal_drafts" ADD CONSTRAINT "proposal_drafts_owner_session_id_owner_sessions_id_fk" FOREIGN KEY ("owner_session_id") REFERENCES "public"."owner_sessions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "proposal_drafts_owner_session_id_idx" ON "private"."proposal_drafts" USING btree ("owner_session_id");--> statement-breakpoint
CREATE INDEX "proposal_drafts_account_id_idx" ON "private"."proposal_drafts" USING btree ("account_id");--> statement-breakpoint
CREATE INDEX "proposal_drafts_expires_at_idx" ON "private"."proposal_drafts" USING btree ("expires_at");