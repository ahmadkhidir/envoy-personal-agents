import { randomUUID } from "node:crypto";

import { and, eq, gt, lte } from "drizzle-orm";

import { ownerSessions, proposalDrafts } from "../db/schema.js";
import type { ProposalDraftRow } from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import type {
  CreateProposalDraftInput,
  ProposalDraft,
  ProposalDraftKind,
  ProposalDraftStore,
  SessionsDatabase,
} from "./types.js";

/** NFR-046: unconfirmed proposal drafts expire 24 hours after creation. */
export const PROPOSAL_DRAFT_TTL_MS = 24 * 60 * 60 * 1000;

export interface PostgresProposalDraftStoreOptions {
  readonly clock?: () => Date;
}

function rowToDraft(row: ProposalDraftRow): ProposalDraft {
  return {
    proposalId: row.id,
    accountId: row.accountId,
    ownerSessionId: row.ownerSessionId,
    kind: row.kind as ProposalDraftKind,
    payload: row.payload,
    createdAt: row.createdAt,
    expiresAt: row.expiresAt,
  };
}

/**
 * Durable private proposal-draft storage backed by private.proposal_drafts
 * (FEAT-003, FEAT-004, NFR-046).
 *
 * Drafts live outside the 27 public product entities and the C-017 export.
 * They expire 24 hours after creation; `consume` and `cancel` delete the row
 * in one statement so a draft can be used at most once; `deleteForSession`
 * implements source-session close/delete cleanup; `pruneExpired` is the
 * worker cleanup entry point.
 */
export class PostgresProposalDraftStore implements ProposalDraftStore {
  private readonly clock: () => Date;

  constructor(
    private readonly db: SessionsDatabase,
    options: PostgresProposalDraftStoreOptions = {},
  ) {
    this.clock = options.clock ?? (() => new Date());
  }

  async create(input: CreateProposalDraftInput): Promise<ProposalDraft> {
    const createdAt = input.now ?? this.clock();
    const expiresAt = new Date(createdAt.getTime() + PROPOSAL_DRAFT_TTL_MS);

    const [session] = await this.db
      .select({ id: ownerSessions.id })
      .from(ownerSessions)
      .where(
        and(
          eq(ownerSessions.id, input.ownerSessionId),
          eq(ownerSessions.accountId, input.accountId),
        ),
      )
      .limit(1);
    if (session === undefined) {
      throw new HttpError(
        404,
        "owner_session_not_found",
        "The requested resource was not found.",
      );
    }

    const [row] = await this.db
      .insert(proposalDrafts)
      .values({
        id: randomUUID(),
        accountId: input.accountId,
        ownerSessionId: input.ownerSessionId,
        kind: input.kind,
        payload: { ...input.payload },
        createdAt,
        expiresAt,
      })
      .returning();
    if (row === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return rowToDraft(row);
  }

  async get(
    proposalId: string,
    accountId: string,
    now?: Date,
  ): Promise<ProposalDraft | null> {
    const current = now ?? this.clock();
    await this.db
      .delete(proposalDrafts)
      .where(
        and(
          eq(proposalDrafts.id, proposalId),
          eq(proposalDrafts.accountId, accountId),
          lte(proposalDrafts.expiresAt, current),
        ),
      );
    const [row] = await this.db
      .select()
      .from(proposalDrafts)
      .where(
        and(
          eq(proposalDrafts.id, proposalId),
          eq(proposalDrafts.accountId, accountId),
          gt(proposalDrafts.expiresAt, current),
        ),
      )
      .limit(1);
    return row === undefined ? null : rowToDraft(row);
  }

  async consume(
    proposalId: string,
    accountId: string,
    now?: Date,
  ): Promise<ProposalDraft | null> {
    const current = now ?? this.clock();
    const [row] = await this.db
      .delete(proposalDrafts)
      .where(
        and(
          eq(proposalDrafts.id, proposalId),
          eq(proposalDrafts.accountId, accountId),
        ),
      )
      .returning();
    if (row === undefined || row.expiresAt.getTime() <= current.getTime()) {
      return null;
    }
    return rowToDraft(row);
  }

  async cancel(proposalId: string, accountId: string, now?: Date): Promise<boolean> {
    const current = now ?? this.clock();
    const [row] = await this.db
      .delete(proposalDrafts)
      .where(
        and(
          eq(proposalDrafts.id, proposalId),
          eq(proposalDrafts.accountId, accountId),
        ),
      )
      .returning({ expiresAt: proposalDrafts.expiresAt });
    return row !== undefined && row.expiresAt.getTime() > current.getTime();
  }

  async deleteForSession(ownerSessionId: string): Promise<number> {
    const rows = await this.db
      .delete(proposalDrafts)
      .where(eq(proposalDrafts.ownerSessionId, ownerSessionId))
      .returning({ id: proposalDrafts.id });
    return rows.length;
  }

  async pruneExpired(now?: Date): Promise<number> {
    const current = now ?? this.clock();
    const rows = await this.db
      .delete(proposalDrafts)
      .where(lte(proposalDrafts.expiresAt, current))
      .returning({ id: proposalDrafts.id });
    return rows.length;
  }

  /** Alias used by the worker cleanup registration. */
  async prune(now?: Date): Promise<number> {
    return this.pruneExpired(now);
  }
}

export function createProposalDraftStore(
  db: SessionsDatabase,
  options: PostgresProposalDraftStoreOptions = {},
): PostgresProposalDraftStore {
  return new PostgresProposalDraftStore(db, options);
}
