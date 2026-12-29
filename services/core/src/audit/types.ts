/** Actor class recorded on a private audit record (schema.md ActionLogEntry actors). */
export type AuditActorKind = "owner" | "personalAgent" | "system" | "support";

/** Security-relevant events emitted into the private audit log (NFR-019). */
export type AuditEventType = "privacy_export_download";

/** Input needed to append one immutable audit record. */
export interface AuditRecordInput {
  readonly eventType: AuditEventType;
  /** Stable identifier of the actor that performed the action. */
  readonly actor: string;
  readonly actorKind: AuditActorKind;
  /** Owner account the action affected. */
  readonly accountId: string;
  /** Related PrivacyRequest id when the action is a privacy export download. */
  readonly privacyRequestId?: string;
  readonly timestamp: Date;
  readonly correlationId?: string;
}

/**
 * Append-only, hash-chained private audit record (NFR-019, NFR-033).
 *
 * Audit records are not product entities and are never included in an owner's
 * C-017 export. Each record commits to the previous record's hash so edits,
 * removals, or reordering break `verifyAuditChain`.
 */
export interface AuditRecord {
  readonly id: string;
  readonly sequence: number;
  readonly eventType: AuditEventType;
  readonly actor: string;
  readonly actorKind: AuditActorKind;
  readonly accountId: string;
  readonly privacyRequestId?: string;
  readonly timestamp: string;
  readonly correlationId?: string;
  readonly previousHash: string;
  readonly hash: string;
}

/** Private audit storage boundary; a durable store can replace the in-process default. */
export interface AuditLogStore {
  append(input: AuditRecordInput): Promise<AuditRecord>;
  list(filter?: { readonly accountId?: string }): Promise<readonly AuditRecord[]>;
  verifyChain(): Promise<AuditVerificationResult>;
}

export type AuditChainFailureReason =
  | "sequence_gap"
  | "previous_hash_mismatch"
  | "hash_mismatch";

export interface AuditVerificationResult {
  readonly valid: boolean;
  readonly recordCount: number;
  readonly brokenAtSequence?: number;
  readonly reason?: AuditChainFailureReason;
}
