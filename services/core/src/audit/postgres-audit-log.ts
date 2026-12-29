import { randomUUID } from "node:crypto";

import { asc, desc, eq, sql } from "drizzle-orm";
import type { ExtractTablesWithRelations } from "drizzle-orm";
import type { NodePgQueryResultHKT } from "drizzle-orm/node-postgres";
import type { PgDatabase } from "drizzle-orm/pg-core";

import { auditRecords, type AuditRecordRow, type schema } from "../db/schema.js";
import {
  computeAuditRecordHash,
  GENESIS_AUDIT_HASH,
  verifyAuditChain,
} from "./audit-log.js";
import type {
  AuditActorKind,
  AuditEventType,
  AuditLogStore,
  AuditRecord,
  AuditRecordInput,
  AuditVerificationResult,
} from "./types.js";

/** Query executor for the private audit store; a Drizzle transaction also fits. */
export type AuditDatabase = PgDatabase<
  NodePgQueryResultHKT,
  typeof schema,
  ExtractTablesWithRelations<typeof schema>
>;

/** NFR-033: private audit records are retained for 12 months. */
export const AUDIT_RETENTION_MONTHS = 12;

// Serializes sequence/hash-chain appends across Core Service instances.
const AUDIT_APPEND_LOCK_KEY = 0x41554449;

type AuditRecordBody = Omit<AuditRecord, "hash">;

function rowToAuditRecord(row: AuditRecordRow): AuditRecord {
  return Object.freeze({
    id: row.id,
    sequence: row.sequence,
    eventType: row.eventType as AuditEventType,
    actor: row.actor,
    actorKind: row.actorKind as AuditActorKind,
    accountId: row.accountId,
    ...(row.privacyRequestId === null ? {} : { privacyRequestId: row.privacyRequestId }),
    timestamp: row.occurredAt.toISOString(),
    ...(row.correlationId === null ? {} : { correlationId: row.correlationId }),
    previousHash: row.previousHash,
    hash: row.hash,
  });
}

/**
 * Durable Postgres-backed private audit storage (NFR-019, NFR-033).
 *
 * Records live in the private.audit_records table so the 27 public product
 * entities and the C-017 export envelope are unchanged. Each append takes a
 * transaction-scoped advisory lock, links to the previous record's hash, and
 * inserts a new row; records are never updated or deleted by this API.
 */
export class PostgresAuditLogStore implements AuditLogStore {
  constructor(private readonly db: AuditDatabase) {}

  async append(input: AuditRecordInput): Promise<AuditRecord> {
    return this.db.transaction(async (tx) => {
      await tx.execute(sql`SELECT pg_advisory_xact_lock(${AUDIT_APPEND_LOCK_KEY})`);

      const [previous] = await tx
        .select({ sequence: auditRecords.sequence, hash: auditRecords.hash })
        .from(auditRecords)
        .orderBy(desc(auditRecords.sequence))
        .limit(1);

      const sequence = (previous?.sequence ?? 0) + 1;
      const base: AuditRecordBody = {
        id: `aud_${randomUUID()}`,
        sequence,
        eventType: input.eventType,
        actor: input.actor,
        actorKind: input.actorKind,
        accountId: input.accountId,
        ...(input.privacyRequestId === undefined
          ? {}
          : { privacyRequestId: input.privacyRequestId }),
        timestamp: input.timestamp.toISOString(),
        ...(input.correlationId === undefined
          ? {}
          : { correlationId: input.correlationId }),
        previousHash: previous?.hash ?? GENESIS_AUDIT_HASH,
      };
      const record: AuditRecord = Object.freeze({
        ...base,
        hash: computeAuditRecordHash(base),
      });

      await tx.insert(auditRecords).values({
        id: record.id,
        sequence: record.sequence,
        eventType: record.eventType,
        actor: record.actor,
        actorKind: record.actorKind,
        accountId: record.accountId,
        privacyRequestId: record.privacyRequestId ?? null,
        occurredAt: input.timestamp,
        correlationId: record.correlationId ?? null,
        previousHash: record.previousHash,
        hash: record.hash,
      });

      return record;
    });
  }

  async list(
    filter: { readonly accountId?: string } = {},
  ): Promise<readonly AuditRecord[]> {
    const rows = await this.db
      .select()
      .from(auditRecords)
      .where(
        filter.accountId === undefined
          ? undefined
          : eq(auditRecords.accountId, filter.accountId),
      )
      .orderBy(asc(auditRecords.sequence));
    return rows.map(rowToAuditRecord);
  }

  async verifyChain(): Promise<AuditVerificationResult> {
    const rows = await this.db
      .select()
      .from(auditRecords)
      .orderBy(asc(auditRecords.sequence));
    return verifyAuditChain(rows.map(rowToAuditRecord));
  }
}
