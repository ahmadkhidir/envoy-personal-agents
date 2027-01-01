import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

import type { Client } from "pg";
import { afterEach, describe, expect, it } from "vitest";

import { loadConfig } from "../src/config/index.js";
import { createDatabase } from "../src/db/client.js";
import {
  loadLegalDocumentSeeds,
  seedLegalDocuments,
} from "../src/db/legal-seed.js";
import { runMigrations } from "../src/db/migrate.js";
import {
  createTemporaryDatabase,
  withDatabaseClient,
  type TemporaryDatabase,
} from "./database-helpers.js";
import { captureLogs, validEnvironment } from "./helpers.js";

const temporaryDatabases: TemporaryDatabase[] = [];

const expectedTables = [
  "account_sessions",
  "accounts",
  "action_log_entries",
  "approval_requests",
  "confirmed_memories",
  "connected_accounts",
  "connected_actions",
  "device_registrations",
  "friend_group_members",
  "friend_groups",
  "friend_threads",
  "friendships",
  "legal_acceptances",
  "legal_documents",
  "model_usage_records",
  "notifications",
  "owner_profiles",
  "owner_sessions",
  "payment_methods",
  "personal_agents",
  "policy_rules",
  "privacy_requests",
  "response_designs",
  "safety_reports",
  "session_messages",
  "thread_messages",
  "thread_participants",
] as const;

async function freshDatabase(): Promise<TemporaryDatabase> {
  const database = await createTemporaryDatabase();
  temporaryDatabases.push(database);
  return database;
}

function configFor(databaseUrl: string) {
  return loadConfig({ ...validEnvironment, DATABASE_URL: databaseUrl });
}

function secretValue(databaseUrl: string): string {
  return decodeURIComponent(new URL(databaseUrl).password);
}

async function insertAccount(
  client: Client,
  id: string,
  email: string,
  externalSubjectId = `subject-${id}`,
): Promise<void> {
  await client.query(
    `INSERT INTO accounts (id, external_subject_id, email, display_name, locale)
     VALUES ($1, $2, $3, $4, $5)`,
    [id, externalSubjectId, email, `Owner ${id}`, "en-US"],
  );
}

async function insertAgent(client: Client, id: string, accountId: string): Promise<void> {
  await client.query("INSERT INTO personal_agents (id, account_id) VALUES ($1, $2)", [
    id,
    accountId,
  ]);
}

async function expectSqlState(
  promise: Promise<unknown>,
  code: string,
): Promise<void> {
  await expect(promise).rejects.toMatchObject({ code });
}

afterEach(async () => {
  while (temporaryDatabases.length > 0) {
    await temporaryDatabases.pop()?.drop();
  }
});

describe("Phase 1 schema migration and legal seed (schema.md, FEAT-012, NFR-039)", () => {
  it(
    "migrates all 27 entities and seeds the versioned legal documents from content files",
    async () => {
      const database = await freshDatabase();
      const config = configFor(database.url);
      const logs = captureLogs();

      const first = await runMigrations(config, { logger: logs.logger });
      expect(first.target.database).toBe(database.name);
      expect(first.migrations.map((migration) => migration.id)).toEqual([1, 2, 3, 4]);
      expect(first.legalDocuments).toHaveLength(3);

      const second = await runMigrations(config, { logger: logs.logger });
      expect(second.migrations).toEqual(first.migrations);
      expect(second.legalDocuments.map((document) => document.id)).toEqual(
        first.legalDocuments.map((document) => document.id),
      );

      const seeds = await loadLegalDocumentSeeds();
      const state = await withDatabaseClient(database.url, async (client) => {
        const tables = await client.query<{ tablename: string }>(
          `SELECT tablename FROM pg_tables
           WHERE schemaname = 'public' ORDER BY tablename`,
        );
        const applied = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM drizzle.__drizzle_migrations",
        );
        const documents = await client.query<{
          id: string;
          document_type: string;
          version: string;
          title: string;
          body_text: string;
          effective_at: Date;
        }>(
          `SELECT id, document_type, version, title, body_text, effective_at
           FROM legal_documents ORDER BY document_type`,
        );
        return {
          tables: tables.rows.map((row) => row.tablename),
          applied: Number(applied.rows[0]?.count ?? "0"),
          documents: documents.rows,
        };
      });

      expect(state.tables).toEqual(expectedTables);
      expect(state.applied).toBe(4);
      expect(state.documents).toHaveLength(3);

      for (const seed of seeds) {
        const stored = state.documents.find(
          (document) => document.document_type === seed.documentType,
        );
        expect(stored, seed.documentType).toBeDefined();
        expect(stored?.id).toBe(seed.id);
        expect(stored?.version).toBe(seed.version);
        expect(stored?.title).toBe(seed.title);
        expect(stored?.body_text).toBe(
          await readFile(
            fileURLToPath(new URL(`../drizzle/legal/${seed.sourceFile}`, import.meta.url)),
            "utf8",
          ),
        );
        expect(stored?.effective_at.toISOString()).toBe(seed.effectiveAt.toISOString());
      }

      const appliedLogs = logs.entries.filter(
        (entry) => entry["event"] === "db.migrations.applied",
      );
      expect(appliedLogs).toHaveLength(2);
      expect(appliedLogs[0]).toMatchObject({ applied: 4, legalDocuments: 3 });
      expect(logs.raw.join("")).not.toContain(secretValue(database.url));
    },
    30_000,
  );

  it(
    "enforces account, personal agent, friendship, group cascade, and idempotency constraints",
    async () => {
      const database = await freshDatabase();
      await runMigrations(configFor(database.url));

      await withDatabaseClient(database.url, async (client) => {
        await insertAccount(client, "a-account", "a@example.test");
        await insertAccount(client, "b-account", "b@example.test");
        await insertAccount(client, "c-account", "c@example.test");
        await insertAccount(client, "d-account", "d@example.test");

        await expectSqlState(
          insertAccount(client, "a-account-2", "a@example.test", "subject-a2"),
          "23505",
        );
        await expectSqlState(
          insertAccount(client, "a-account-3", "A@Example.test", "subject-a2"),
          "23505",
        );
        await expectSqlState(
          insertAccount(client, "a-account-4", "a2@example.test", "subject-a-account"),
          "23505",
        );

        await insertAgent(client, "agent-a", "a-account");
        await insertAgent(client, "agent-b", "b-account");
        await insertAgent(client, "agent-c", "c-account");
        await insertAgent(client, "agent-d", "d-account");
        await expectSqlState(insertAgent(client, "agent-a-2", "a-account"), "23505");

        await client.query(
          `INSERT INTO friendships (id, account_a_id, account_b_id)
           VALUES ('friend-ab', 'a-account', 'b-account')`,
        );
        await expectSqlState(
          client.query(
            `INSERT INTO friendships (id, account_a_id, account_b_id)
             VALUES ('friend-ab-duplicate', 'a-account', 'b-account')`,
          ),
          "23505",
        );
        await expectSqlState(
          client.query(
            `INSERT INTO friendships (id, account_a_id, account_b_id)
             VALUES ('friend-ba', 'b-account', 'a-account')`,
          ),
          "23514",
        );
        await expectSqlState(
          client.query(
            `INSERT INTO friendships (id, account_a_id, account_b_id)
             VALUES ('friend-aa', 'a-account', 'a-account')`,
          ),
          "23514",
        );

        await client.query(
          "INSERT INTO owner_profiles (id, account_id, availability_text, preferences_text, boundaries_text) VALUES ('profile-a', 'a-account', 'Weekdays', 'Concise', 'No purchases')",
        );
        await expectSqlState(
          client.query(
            "INSERT INTO owner_profiles (id, account_id, availability_text, preferences_text, boundaries_text) VALUES ('profile-a-2', 'a-account', 'Evenings', 'Detailed', 'None')",
          ),
          "23505",
        );

        await client.query(
          "INSERT INTO response_designs (id, account_id, personal_agent_id, instruction_text) VALUES ('design-a', 'a-account', 'agent-a', 'Warm and brief')",
        );
        await expectSqlState(
          client.query(
            "INSERT INTO response_designs (id, account_id, personal_agent_id, instruction_text) VALUES ('design-a-2', 'a-account', 'agent-a', 'Formal')",
          ),
          "23505",
        );

        await client.query(
          "INSERT INTO friend_groups (id, owner_account_id, name) VALUES ('group-a', 'a-account', 'Close friends')",
        );
        await client.query(
          "INSERT INTO friend_group_members (id, friend_group_id, member_account_id) VALUES ('member-b', 'group-a', 'b-account')",
        );
        await expectSqlState(
          client.query(
            "INSERT INTO friend_group_members (id, friend_group_id, member_account_id) VALUES ('member-b-2', 'group-a', 'b-account')",
          ),
          "23505",
        );
        await client.query(
          `INSERT INTO policy_rules
             (id, account_id, personal_agent_id, action_category, scope_type, scope_friend_group_id, effect)
           VALUES ('rule-group', 'a-account', 'agent-a', 'scheduling', 'friendGroup', 'group-a', 'approvalRequired')`,
        );
        await expectSqlState(
          client.query(
            `INSERT INTO policy_rules
               (id, account_id, personal_agent_id, action_category, scope_type, effect)
             VALUES ('rule-bad-scope', 'a-account', 'agent-a', 'messaging', 'friend', 'allow')`,
          ),
          "23514",
        );

        await client.query(
          "INSERT INTO friend_threads (id, purpose) VALUES ('thread-a', 'Find a dinner time')",
        );
        await client.query(
          `INSERT INTO thread_participants
             (id, friend_thread_id, account_id, personal_agent_id, joining_status, confirmed_at)
           VALUES ('participant-a', 'thread-a', 'a-account', 'agent-a', 'confirmed', now())`,
        );
        await expectSqlState(
          client.query(
            `INSERT INTO thread_participants
               (id, friend_thread_id, account_id, personal_agent_id)
             VALUES ('participant-a-2', 'thread-a', 'a-account', 'agent-b')`,
          ),
          "23505",
        );

        await client.query("DELETE FROM friend_groups WHERE id = 'group-a'");
        const remainingRules = await client.query<{ count: string }>(
          "SELECT count(*)::text AS count FROM policy_rules WHERE scope_friend_group_id = 'group-a'",
        );
        expect(remainingRules.rows[0]?.count).toBe("0");

        await client.query(
          `INSERT INTO connected_accounts
             (id, account_id, provider, provider_account_label, external_account_id, secret_reference, connected_at)
           VALUES ('connected-a', 'a-account', 'google', 'A Google', 'ext-a', 'secret/ref/a', now())`,
        );
        await client.query(
          `INSERT INTO connected_actions
             (id, connected_account_id, personal_agent_id, action_type, target_summary, idempotency_key, status)
           VALUES ('action-a', 'connected-a', 'agent-a', 'emailSend', 'Send note', 'idem-1', 'proposed')`,
        );
        await expectSqlState(
          client.query(
            `INSERT INTO connected_actions
               (id, connected_account_id, personal_agent_id, action_type, target_summary, idempotency_key, status)
             VALUES ('action-a-2', 'connected-a', 'agent-a', 'emailSend', 'Send note again', 'idem-1', 'proposed')`,
          ),
          "23505",
        );
      });
    },
    30_000,
  );

  it(
    "keeps authentication artifacts outside product entities and cascades owner-scoped relations",
    async () => {
      const database = await freshDatabase();
      await runMigrations(configFor(database.url));

      await withDatabaseClient(database.url, async (client) => {
        const nonSystemTables = await client.query<{ tablename: string }>(
          `SELECT tablename FROM pg_tables
           WHERE schemaname NOT IN ('pg_catalog', 'information_schema', 'drizzle', 'private')
           ORDER BY tablename`,
        );
        expect(nonSystemTables.rows.map((row) => row.tablename)).toEqual(expectedTables);

        const privateArtifactColumns = await client.query<{ column_name: string }>(
          `SELECT column_name FROM information_schema.columns
           WHERE table_schema = 'public'
             AND (column_name ILIKE '%mfa_challenge%'
               OR column_name ILIKE '%email_change_code%'
               OR column_name ILIKE '%session_token%'
               OR column_name ILIKE '%throttle%')`,
        );
        expect(privateArtifactColumns.rows).toEqual([]);

        await insertAccount(client, "owner-a", "owner-a@example.test");
        await insertAgent(client, "agent-owner", "owner-a");
        await client.query(
          `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title)
           VALUES ('session-a', 'owner-a', 'agent-owner', 'First session')`,
        );
        await client.query(
          `INSERT INTO session_messages (id, owner_session_id, sender_kind, sender_account_id, body)
           VALUES ('message-a', 'session-a', 'owner', 'owner-a', 'Hello')`,
        );
        await client.query(
          `INSERT INTO account_sessions (id, account_id, device_label, platform)
           VALUES ('device-session-a', 'owner-a', 'Test phone', 'ios')`,
        );
        await client.query(
          `INSERT INTO device_registrations (id, account_id, platform, push_token)
           VALUES ('device-a', 'owner-a', 'ios', 'synthetic-push-token')`,
        );
        await client.query(
          `INSERT INTO privacy_requests (id, account_id, request_type)
           VALUES ('privacy-a', 'owner-a', 'export')`,
        );
        await client.query(
          `INSERT INTO notifications (id, account_id, kind, summary)
           VALUES ('notification-a', 'owner-a', 'system', 'Welcome')`,
        );
        await client.query(
          `INSERT INTO safety_reports (id, reporter_account_id, description_text)
           VALUES ('report-a', 'owner-a', 'Synthetic report')`,
        );

        await expectSqlState(
          client.query(
            `INSERT INTO owner_sessions (id, account_id, personal_agent_id, title)
             VALUES ('session-missing', 'missing-account', 'agent-owner', 'Invalid')`,
          ),
          "23503",
        );

        await client.query("DELETE FROM accounts WHERE id = 'owner-a'");

        const remaining = await client.query<{ relations: string }>(
          `SELECT (
             (SELECT count(*) FROM owner_sessions WHERE account_id = 'owner-a') +
             (SELECT count(*) FROM session_messages WHERE sender_account_id = 'owner-a') +
             (SELECT count(*) FROM account_sessions WHERE account_id = 'owner-a') +
             (SELECT count(*) FROM device_registrations WHERE account_id = 'owner-a') +
             (SELECT count(*) FROM privacy_requests WHERE account_id = 'owner-a') +
             (SELECT count(*) FROM notifications WHERE account_id = 'owner-a') +
             (SELECT count(*) FROM safety_reports WHERE reporter_account_id = 'owner-a') +
             (SELECT count(*) FROM personal_agents WHERE account_id = 'owner-a')
           )::text AS relations`,
        );
        expect(remaining.rows[0]?.relations).toBe("0");
      });
    },
    30_000,
  );

  it(
    "re-seeding published legal documents is idempotent and leaves versions immutable",
    async () => {
      const database = await freshDatabase();
      await runMigrations(configFor(database.url));
      const config = configFor(database.url);
      const handle = createDatabase(config);

      try {
        const seeded = await seedLegalDocuments(handle.db);
        expect(seeded).toHaveLength(3);

        const state = await withDatabaseClient(database.url, async (client) => {
          const documents = await client.query<{
            id: string;
            body_text: string;
            count: string;
          }>(
            `SELECT id, body_text, count(*) OVER ()::text AS count
             FROM legal_documents ORDER BY id`,
          );
          return documents.rows;
        });

        expect(state).toHaveLength(3);
        expect(new Set(state.map((row) => row.id)).size).toBe(3);
        for (const row of state) {
          const seed = seeded.find((document) => document.id === row.id);
          expect(seed).toBeDefined();
          expect(row.body_text).toBe(seed?.bodyText);
        }
      } finally {
        await handle.close();
      }
    },
    30_000,
  );
});
