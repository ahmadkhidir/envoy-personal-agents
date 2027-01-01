import type { ConfirmedMemory } from "../db/schema.js";

/**
 * Transport projection of ConfirmedMemory (docs/Envoy/schema.md
 * ConfirmedMemory, C-043, C-044). Absent optional fields are omitted rather
 * than serialized as null.
 */
export interface ConfirmedMemoryView {
  readonly id: string;
  readonly accountId: string;
  readonly personalAgentId: string;
  readonly sourceOwnerSessionId?: string;
  readonly label: string;
  readonly detailText: string;
  readonly status: ConfirmedMemory["status"];
  readonly confirmedAt: string;
  readonly deletedAt?: string;
  readonly updatedAt: string;
}

export function projectConfirmedMemory(row: ConfirmedMemory): ConfirmedMemoryView {
  const view: {
    id: string;
    accountId: string;
    personalAgentId: string;
    sourceOwnerSessionId?: string;
    label: string;
    detailText: string;
    status: ConfirmedMemory["status"];
    confirmedAt: string;
    deletedAt?: string;
    updatedAt: string;
  } = {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    label: row.label,
    detailText: row.detailText,
    status: row.status,
    confirmedAt: row.confirmedAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };

  if (row.sourceOwnerSessionId !== null) {
    view.sourceOwnerSessionId = row.sourceOwnerSessionId;
  }
  if (row.deletedAt !== null) {
    view.deletedAt = row.deletedAt.toISOString();
  }
  return view;
}

/** Envelope for GET /memories (C-043). */
export interface ConfirmedMemoryListResponse {
  readonly items: readonly ConfirmedMemoryView[];
}
