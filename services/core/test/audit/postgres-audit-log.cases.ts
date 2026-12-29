import { eq } from "drizzle-orm";
import { describe, expect, it } from "vitest";

import {
  AUDIT_RETENTION_MONTHS,
  GENESIS_AUDIT_HASH,
  PostgresAuditLogStore,
} from "../../src/audit/index.js";
import { auditRecords } from "../../src/db/schema.js";
import type { SelfServiceTestContext } from "../accounts/self-service/helpers.js";

export function registerPostgresAuditLogTests(context: SelfServiceTestContext): void {
const testDatabase = { get db() { return context.db.db; } };

describe("durable hash-chained private audit storage (NFR-019, NFR-033)", () => {
  it("persists records across store instances, keeps every field, and verifies the chain", async () => {
    const firstStore = new PostgresAuditLogStore(testDatabase.db);
    const firstTimestamp = new Date("2026-12-29T12:00:00.000Z");
    const secondTimestamp = new Date("2026-12-29T12:05:00.000Z");

    const first = await firstStore.append({
      eventType: "privacy_export_download",
      actor: "account-a",
      actorKind: "owner",
      accountId: "account-a",
      privacyRequestId: "privacy-request-1",
      timestamp: firstTimestamp,
      correlationId: "corr-audit-1",
    });
    const second = await firstStore.append({
      eventType: "privacy_export_download",
      actor: "account-b",
      actorKind: "owner",
      accountId: "account-b",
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
      correlationId: "corr-audit-1",
      previousHash: GENESIS_AUDIT_HASH,
    });
    expect(first.hash).toMatch(/^[a-f0-9]{64}$/);
    expect(second).toMatchObject({
      sequence: 2,
      accountId: "account-b",
      privacyRequestId: "privacy-request-2",
      timestamp: secondTimestamp.toISOString(),
      correlationId: "corr-audit-2",
      previousHash: first.hash,
    });

    // A fresh store instance simulates a Core Service restart against the
    // same relational store; the chain and records must survive.
    const restartedStore = new PostgresAuditLogStore(testDatabase.db);
    expect(await restartedStore.list()).toEqual([first, second]);
    expect(await restartedStore.list({ accountId: "account-a" })).toEqual([first]);
    expect(await restartedStore.verifyChain()).toEqual({ valid: true, recordCount: 2 });
    expect(AUDIT_RETENTION_MONTHS).toBe(12);
  });

  it("detects content tampering and removed rows in the Postgres chain", async () => {
    const store = new PostgresAuditLogStore(testDatabase.db);
    for (const privacyRequestId of ["privacy-1", "privacy-2"]) {
      await store.append({
        eventType: "privacy_export_download",
        actor: "account-a",
        actorKind: "owner",
        accountId: "account-a",
        privacyRequestId,
        timestamp: new Date("2026-12-29T12:00:00.000Z"),
      });
    }

    await testDatabase.db
      .update(auditRecords)
      .set({ privacyRequestId: "privacy-tampered" })
      .where(eq(auditRecords.sequence, 1));
    expect(await new PostgresAuditLogStore(testDatabase.db).verifyChain()).toEqual({
      valid: false,
      recordCount: 2,
      brokenAtSequence: 1,
      reason: "hash_mismatch",
    });

    await testDatabase.db.delete(auditRecords).where(eq(auditRecords.sequence, 1));
    expect(await new PostgresAuditLogStore(testDatabase.db).verifyChain()).toEqual({
      valid: false,
      recordCount: 1,
      brokenAtSequence: 2,
      reason: "sequence_gap",
    });
  });
});
}
