CREATE SCHEMA "private";
--> statement-breakpoint
CREATE TABLE "private"."audit_records" (
	"id" text PRIMARY KEY NOT NULL,
	"sequence" integer NOT NULL,
	"event_type" varchar(100) NOT NULL,
	"actor" text NOT NULL,
	"actor_kind" varchar(32) NOT NULL,
	"account_id" text NOT NULL,
	"privacy_request_id" text,
	"occurred_at" timestamp with time zone NOT NULL,
	"correlation_id" text,
	"previous_hash" varchar(64) NOT NULL,
	"hash" varchar(64) NOT NULL,
	CONSTRAINT "audit_records_sequence_positive" CHECK ("private"."audit_records"."sequence" > 0),
	CONSTRAINT "audit_records_actor_kind_valid" CHECK ("private"."audit_records"."actor_kind" IN ('owner', 'personalAgent', 'system', 'support')),
	CONSTRAINT "audit_records_previous_hash_format" CHECK ("private"."audit_records"."previous_hash" ~ '^[a-f0-9]{64}$'),
	CONSTRAINT "audit_records_hash_format" CHECK ("private"."audit_records"."hash" ~ '^[a-f0-9]{64}$')
);
--> statement-breakpoint
CREATE UNIQUE INDEX "audit_records_sequence_unique" ON "private"."audit_records" USING btree ("sequence");--> statement-breakpoint
CREATE INDEX "audit_records_account_id_idx" ON "private"."audit_records" USING btree ("account_id","occurred_at");