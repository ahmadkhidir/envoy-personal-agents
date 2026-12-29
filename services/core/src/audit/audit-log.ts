import { createHash, randomUUID } from "node:crypto";

import type {
  AuditLogStore,
  AuditRecord,
  AuditRecordInput,
  AuditVerificationResult,
} from "./types.js";

/** Hash chaining starts from a fixed genesis value for the first record. */
export const GENESIS_AUDIT_HASH = "0".repeat(64);

type AuditRecordBody = Omit<AuditRecord, "hash">;

/**
 * Canonical SHA-256 digest for one audit record. Fields are serialized in a
 * fixed order with explicit nulls for absent optional values so the digest is
 * stable across processes and detects any field edit (NFR-019).
 */
export function computeAuditRecordHash(record: AuditRecordBody): string {
  const canonical = {
    id: record.id,
    sequence: record.sequence,
    eventType: record.eventType,
    actor: record.actor,
    actorKind: record.actorKind,
    accountId: record.accountId,
    privacyRequestId: record.privacyRequestId ?? null,
    timestamp: record.timestamp,
    correlationId: record.correlationId ?? null,
    previousHash: record.previousHash,
  };
  return createHash("sha256").update(JSON.stringify(canonical)).digest("hex");
}

/** Verify sequence continuity, previous-hash links, and every record digest. */
export function verifyAuditChain(
  records: readonly AuditRecord[],
): AuditVerificationResult {
  let expectedPreviousHash = GENESIS_AUDIT_HASH;
  for (let index = 0; index < records.length; index += 1) {
    const record = records[index];
    if (record === undefined) {
      return {
        valid: false,
        recordCount: records.length,
        brokenAtSequence: index + 1,
        reason: "sequence_gap",
      };
    }
    if (record.sequence !== index + 1) {
      return {
        valid: false,
        recordCount: records.length,
        brokenAtSequence: record.sequence,
        reason: "sequence_gap",
      };
    }
    if (record.previousHash !== expectedPreviousHash) {
      return {
        valid: false,
        recordCount: records.length,
        brokenAtSequence: record.sequence,
        reason: "previous_hash_mismatch",
      };
    }
    const { hash, ...body } = record;
    if (computeAuditRecordHash(body) !== hash) {
      return {
        valid: false,
        recordCount: records.length,
        brokenAtSequence: record.sequence,
        reason: "hash_mismatch",
      };
    }
    expectedPreviousHash = hash;
  }
  return { valid: true, recordCount: records.length };
}

/**
 * In-process private audit log storage (NFR-019).
 *
 * The interface is append-only: callers can only append, list copies, and
 * verify the chain. A durable private store can replace this implementation
 * without changing domain callers.
 */
export class InMemoryAuditLogStore implements AuditLogStore {
  protected readonly records: AuditRecord[] = [];

  async append(input: AuditRecordInput): Promise<AuditRecord> {
    const previous = this.records.at(-1);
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
    this.records.push(record);
    return record;
  }

  async list(
    filter: { readonly accountId?: string } = {},
  ): Promise<readonly AuditRecord[]> {
    return this.records
      .filter(
        (record) =>
          filter.accountId === undefined || record.accountId === filter.accountId,
      )
      .map((record) => ({ ...record }));
  }

  async verifyChain(): Promise<AuditVerificationResult> {
    return verifyAuditChain(this.records);
  }
}
