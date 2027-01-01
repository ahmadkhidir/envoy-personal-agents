import type { Client } from "pg";
import { afterEach, describe, expect, it } from "vitest";

import { runMigrations } from "../../src/db/migrate.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "../database-helpers.js";

const temporaryDatabases: TemporaryDatabase[] = [];

afterEach(async () => {
  while (temporaryDatabases.length > 0) {
    await temporaryDatabases.pop()?.drop();
  }
});

async function freshDatabase(): Promise<TemporaryDatabase> {
  const database = await createTemporaryDatabase();
  temporaryDatabases.push(database);
  return database;
}

async function expectPgError(
  client: Client,
  sqlText: string,
  values: unknown[],
  code: string,
): Promise<void> {
  let caught: unknown;
  try {
    await client.query(sqlText, values);
  } catch (error) {
    caught = error;
  }
  expect(caught, `expected PostgreSQL error ${code}`).toBeDefined();
  expect((caught as { code?: string }).code).toBe(code);
}

describe("Phase 2 gate: fresh migrations, private schema, and Phase 2 entity constraints (schema.md, NFR-046)", () => {
  it(
    "applies all four migrations on a fresh PostgreSQL 16 database, creates private proposal-draft storage outside public tables, and enforces every Phase 2 schema constraint",
    async () => {
      const database = await freshDatabase();
      const first = await runMigrations({ databaseUrl: database.url });
      expect(first.migrations.map((migration) => migration.id)).toEqual([
        1, 2, 3, 4,
      ]);
      const second = await runMigrations({ databaseUrl: database.url });
      expect(second.migrations).toEqual(first.migrations);

      await withDatabaseClient(database.url, async (client) => {
        const publicTables = await client.query<{ tablename: string }>(
          "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename",
        );
        expect(publicTables.rows.map((row) => row.tablename)).toHaveLength(27);
        expect(publicTables.rows.map((row) => row.tablename)).not.toContain(
          "proposal_drafts",
        );
        expect(publicTables.rows.map((row) => row.tablename)).not.toContain(
          "audit_records",
        );

        const privateTables = await client.query<{
          table_schema: string;
          table_name: string;
        }>(
          `SELECT table_schema, table_name
             FROM information_schema.tables
            WHERE table_schema = 'private'
            ORDER BY table_name`,
        );
        expect(privateTables.rows).toEqual([
          { table_schema: "private", table_name: "audit_records" },
          { table_schema: "private", table_name: "proposal_drafts" },
        ]);

        const draftColumns = await client.query<{ column_name: string }>(
          `SELECT column_name
             FROM information_schema.columns
            WHERE table_schema = 'private' AND table_name = 'proposal_drafts'
            ORDER BY ordinal_position`,
        );
        expect(draftColumns.rows.map((row) => row.column_name)).toEqual([
          "id",
          "account_id",
          "owner_session_id",
          "kind",
          "payload",
          "created_at",
          "expires_at",
        ]);
        const draftIndexes = await client.query<{ indexname: string }>(
          `SELECT indexname
             FROM pg_indexes
            WHERE schemaname = 'private' AND tablename = 'proposal_drafts'
            ORDER BY indexname`,
        );
        expect(draftIndexes.rows.map((row) => row.indexname)).toEqual([
          "proposal_drafts_account_id_idx",
          "proposal_drafts_expires_at_idx",
          "proposal_drafts_owner_session_id_idx",
          "proposal_drafts_pkey",
        ]);

        const checkConstraints = await client.query<{
          table_name: string;
          constraint_name: string;
        }>(
          `SELECT table_name, constraint_name
             FROM information_schema.table_constraints
            WHERE constraint_type = 'CHECK'
              AND (
                (table_schema = 'public' AND table_name IN (
                  'owner_sessions', 'session_messages', 'policy_rules',
                  'confirmed_memories', 'approval_requests'
                ))
                OR (table_schema = 'private' AND table_name = 'proposal_drafts')
              )
            ORDER BY table_name, constraint_name`,
        );
        expect(
          checkConstraints.rows.map(
            (row) => `${row.table_name}:${row.constraint_name}`,
          ),
        ).toEqual(
          expect.arrayContaining([
            "owner_sessions:owner_sessions_deleted_at_matches_status",
            "session_messages:session_messages_sender_agent_matches_kind",
            "policy_rules:policy_rules_scope_shape",
            "confirmed_memories:confirmed_memories_deleted_at_matches_status",
            "approval_requests:approval_requests_amount_nonnegative",
            "approval_requests:approval_requests_amount_currency_pair",
            "approval_requests:approval_requests_amount_currency_format",
            "approval_requests:approval_requests_decided_at_matches_status",
            "proposal_drafts:proposal_drafts_kind_valid",
            "proposal_drafts:proposal_drafts_expires_after_creation",
          ]),
        );

        const uniqueIndexes = await client.query<{ indexname: string }>(
          `SELECT indexname
             FROM pg_indexes
            WHERE schemaname = 'public' AND tablename = 'response_designs'
            ORDER BY indexname`,
        );
        expect(uniqueIndexes.rows.map((row) => row.indexname)).toEqual(
          expect.arrayContaining([
            "response_designs_account_id_unique",
            "response_designs_personal_agent_id_unique",
          ]),
        );

        await client.query(
          `INSERT INTO accounts (id, external_subject_id, email, display_name, locale, status)
           VALUES
             ('acc_schema_1', 'subject_schema_1', 'schema1@example.test', 'Schema One', 'en-US', 'active'),
             ('acc_schema_2', 'subject_schema_2', 'schema2@example.test', 'Schema Two', 'en-US', 'active')`,
        );
        await client.query(
          `INSERT INTO personal_agents (id, account_id, status)
           VALUES ('pa_schema_1', 'acc_schema_1', 'active'),
                  ('pa_schema_2', 'acc_schema_2', 'active')`,
        );
        await client.query(
          `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title, status)
           VALUES ('os_schema_1', 'acc_schema_1', 'pa_schema_1', '', 'active')`,
        );
        await client.query(
          `INSERT INTO friend_groups (id, owner_account_id, name)
           VALUES ('fg_schema_1', 'acc_schema_1', 'Schema group')`,
        );

        // OwnerSession: deletedAt present exactly when status is deleted.
        await expectPgError(
          client,
          `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title, status)
           VALUES ('os_bad_deleted', 'acc_schema_1', 'pa_schema_1', '', 'deleted')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title, status, deleted_at)
           VALUES ('os_bad_active', 'acc_schema_1', 'pa_schema_1', '', 'active', now())`,
          [],
          "23514",
        );

        // SessionMessage: senderPersonalAgentId present exactly for personalAgent.
        await expectPgError(
          client,
          `INSERT INTO session_messages
             (id, owner_session_id, sender_kind, sender_account_id, sender_personal_agent_id, body)
           VALUES ('sm_bad_agent', 'os_schema_1', 'personalAgent', 'acc_schema_1', NULL, 'body')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO session_messages
             (id, owner_session_id, sender_kind, sender_account_id, sender_personal_agent_id, body)
           VALUES ('sm_bad_owner', 'os_schema_1', 'owner', 'acc_schema_1', 'pa_schema_1', 'body')`,
          [],
          "23514",
        );

        // PolicyRule: scope fields match scopeType.
        await expectPgError(
          client,
          `INSERT INTO policy_rules
             (id, account_id, personal_agent_id, action_category, scope_type, effect)
           VALUES ('pr_bad_friend', 'acc_schema_1', 'pa_schema_1', 'messaging', 'friend', 'allow')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO policy_rules
             (id, account_id, personal_agent_id, action_category, scope_type,
              scope_account_id, scope_friend_group_id, effect)
           VALUES ('pr_bad_group', 'acc_schema_1', 'pa_schema_1', 'messaging', 'friendGroup',
                   'acc_schema_2', 'fg_schema_1', 'allow')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO policy_rules
             (id, account_id, personal_agent_id, action_category, scope_type,
              scope_account_id, effect)
           VALUES ('pr_bad_all', 'acc_schema_1', 'pa_schema_1', 'messaging', 'allFriends',
                   'acc_schema_2', 'allow')`,
          [],
          "23514",
        );

        // ConfirmedMemory: deletedAt present exactly when status is deleted.
        await expectPgError(
          client,
          `INSERT INTO confirmed_memories
             (id, account_id, personal_agent_id, label, detail_text, status)
           VALUES ('cm_bad_deleted', 'acc_schema_1', 'pa_schema_1', 'Label', 'Text', 'deleted')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO confirmed_memories
             (id, account_id, personal_agent_id, label, detail_text, status, deleted_at)
           VALUES ('cm_bad_active', 'acc_schema_1', 'pa_schema_1', 'Label', 'Text', 'active', now())`,
          [],
          "23514",
        );

        // ApprovalRequest: amount/currency pairing, currency format, nonnegative,
        // and decidedAt present exactly for approved/denied.
        const approvalInsert = `INSERT INTO approval_requests
          (id, account_id, personal_agent_id, action_category, action_type,
           action_summary, counterparty_label, amount_minor, amount_currency,
           status, decided_at)
          VALUES ($1, 'acc_schema_1', 'pa_schema_1', 'purchases', 'purchase',
                  'Summary', 'Counterparty', $2, $3, $4, $5)`;
        await expectPgError(
          client,
          approvalInsert,
          ["ar_bad_pair", 100, null, "pending", null],
          "23514",
        );
        await expectPgError(
          client,
          approvalInsert,
          ["ar_bad_negative", -1, "USD", "pending", null],
          "23514",
        );
        await expectPgError(
          client,
          approvalInsert,
          ["ar_bad_currency", 100, "usd", "pending", null],
          "23514",
        );
        await expectPgError(
          client,
          approvalInsert,
          ["ar_bad_pending", 100, "USD", "pending", new Date()],
          "23514",
        );
        await expectPgError(
          client,
          approvalInsert,
          ["ar_bad_decided", 100, "USD", "approved", null],
          "23514",
        );

        // ResponseDesign: one per Account and one per PersonalAgent.
        await client.query(
          `INSERT INTO response_designs
             (id, account_id, personal_agent_id, instruction_text)
           VALUES ('rd_schema_1', 'acc_schema_1', 'pa_schema_1', 'ok')`,
        );
        await expectPgError(
          client,
          `INSERT INTO response_designs
             (id, account_id, personal_agent_id, instruction_text)
           VALUES ('rd_bad_account', 'acc_schema_1', 'pa_schema_2', 'dup account')`,
          [],
          "23505",
        );
        await expectPgError(
          client,
          `INSERT INTO response_designs
             (id, account_id, personal_agent_id, instruction_text)
           VALUES ('rd_bad_agent', 'acc_schema_2', 'pa_schema_1', 'dup agent')`,
          [],
          "23505",
        );

        // Private proposal drafts: kind and expiry constraints, plus cascade
        // deletion when the source OwnerSession is removed.
        await expectPgError(
          client,
          `INSERT INTO private.proposal_drafts
             (id, account_id, owner_session_id, kind, payload, created_at, expires_at)
           VALUES ('pd_bad_kind', 'acc_schema_1', 'os_schema_1', 'other', '{}'::jsonb,
                   now(), now() + interval '24 hours')`,
          [],
          "23514",
        );
        await expectPgError(
          client,
          `INSERT INTO private.proposal_drafts
             (id, account_id, owner_session_id, kind, payload, created_at, expires_at)
           VALUES ('pd_bad_expiry', 'acc_schema_1', 'os_schema_1', 'friendThread', '{}'::jsonb,
                   now(), now() - interval '1 second')`,
          [],
          "23514",
        );
        await client.query(
          `INSERT INTO private.proposal_drafts
             (id, account_id, owner_session_id, kind, payload, created_at, expires_at)
           VALUES ('pd_schema_1', 'acc_schema_1', 'os_schema_1', 'friendThread', '{}'::jsonb,
                   now(), now() + interval '24 hours')`,
        );
        await client.query("DELETE FROM owner_sessions WHERE id = 'os_schema_1'");
        const draftsLeft = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM private.proposal_drafts WHERE id = 'pd_schema_1'",
        );
        expect(draftsLeft.rows[0]?.count).toBe("0");
      });
    },
    60_000,
  );
});
