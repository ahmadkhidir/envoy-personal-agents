import { describe, expect, it } from "vitest";

import {
  GENESIS_AUDIT_HASH,
  InMemoryAuditLogStore,
  type AuditRecord,
} from "../../src/audit/index.js";

class TamperableAuditStore extends InMemoryAuditLogStore {
  replaceRecord(sequence: number, replacement: Partial<AuditRecord>): void {
    const index = sequence - 1;
    const current = this.records[index];
    if (current === undefined) {
      throw new Error(`Missing audit record ${sequence}`);
    }
    this.records[index] = { ...current, ...replacement };
  }

  removeRecord(sequence: number): void {
    this.records.splice(sequence - 1, 1);
  }
}

describe("append-only hash-chained private audit storage (NFR-019)", () => {
  it("appends immutable records with a verifiable SHA-256 hash chain", async () => {
    const store = new InMemoryAuditLogStore();
    const firstTimestamp = new Date("2026-12-29T12:00:00.000Z");
    const secondTimestamp = new Date("2026-12-29T12:05:00.000Z");

    const first = await store.append({
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-request-1",
      timestamp: firstTimestamp,
      correlationId: "corr-audit-1",
    });
    const second = await store.append({
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-request-2",
      timestamp: secondTimestamp,
      correlationId: "corr-audit-2",
    });

    expect(first).toMatchObject({
      sequence: 1,
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-request-1",
      timestamp: firstTimestamp.toISOString(),
      previousHash: GENESIS_AUDIT_HASH,
    });
    expect(first.hash).toMatch(/^[a-f0-9]{64}$/);
    expect(second).toMatchObject({
      sequence: 2,
      previousHash: first.hash,
      timestamp: secondTimestamp.toISOString(),
    });
    expect(second.hash).not.toBe(first.hash);
    expect(Object.isFrozen(first)).toBe(true);

    expect(await store.list()).toEqual([first, second]);
    expect(await store.list({ accountId: "account-a" })).toHaveLength(2);
    expect(await store.list({ accountId: "account-b" })).toEqual([]);
    expect(await store.verifyChain()).toEqual({ valid: true, recordCount: 2 });
  });

  it("detects content tampering, broken links, and removed records", async () => {
    const contentTampered = new TamperableAuditStore();
    for (const privacyRequestId of ["privacy-1", "privacy-2"]) {
      await contentTampered.append({
        eventType: "privacy_export_download",
        actor: "account-a",
        actorKind: "owner",
        accountId: "account-a",
        privacyRequestId,
        timestamp: new Date("2026-12-29T12:00:00.000Z"),
      });
    }
    contentTampered.replaceRecord(1, { privacyRequestId: "privacy-tampered" });
    expect(await contentTampered.verifyChain()).toEqual({
      valid: false,
      recordCount: 2,
      brokenAtSequence: 1,
      reason: "hash_mismatch",
    });

    const linkBroken = new TamperableAuditStore();
    await linkBroken.append({
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-1",
      timestamp: new Date("2026-12-29T12:00:00.000Z"),
    });
    await linkBroken.append({
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-2",
      timestamp: new Date("2026-12-29T12:01:00.000Z"),
    });
    linkBroken.replaceRecord(2, { previousHash: GENESIS_AUDIT_HASH });
    expect(await linkBroken.verifyChain()).toMatchObject({
      valid: false,
      brokenAtSequence: 2,
      reason: "previous_hash_mismatch",
    });

    const recordRemoved = new TamperableAuditStore();
    for (const privacyRequestId of ["privacy-1", "privacy-2"]) {
      await recordRemoved.append({
        eventType: "privacy_export_download",
        actor: "account-a",
        actorKind: "owner",
        accountId: "account-a",
        privacyRequestId,
        timestamp: new Date("2026-12-29T12:00:00.000Z"),
      });
    }
    recordRemoved.removeRecord(1);
    expect(await recordRemoved.verifyChain()).toMatchObject({
      valid: false,
      brokenAtSequence: 2,
      reason: "sequence_gap",
    });
  });
});
