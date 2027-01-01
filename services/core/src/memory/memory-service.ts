import { randomUUID } from "node:crypto";

import { and, desc, eq } from "drizzle-orm";
import type { ZodType } from "zod";

import {
  confirmedMemories,
  ownerSessions,
  personalAgents,
} from "../db/schema.js";
import { HttpError } from "../http/errors.js";
import {
  ConfirmedMemoryStatusSchema,
  CreateMemoryRequestSchema,
  MemoryIdSchema,
  UpdateMemoryRequestSchema,
  type ConfirmedMemoryStatus,
  type CreateMemoryRequest,
  type UpdateMemoryRequest,
} from "./contracts.js";
import { projectConfirmedMemory, type ConfirmedMemoryView } from "./projections.js";
import type { MemoryDatabase } from "./types.js";

export interface MemoryServiceDependencies {
  readonly db: MemoryDatabase;
  readonly clock?: () => Date;
}

function parseInput<T>(schema: ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return result.data;
}

function memoryNotFound(): HttpError {
  return new HttpError(404, "memory_not_found", "The requested resource was not found.");
}

function memoryNotActive(): HttpError {
  return new HttpError(
    409,
    "memory_not_active",
    "This remembered detail was deleted and can no longer be corrected.",
  );
}

function internalError(): HttpError {
  return new HttpError(500, "internal_error", "Something went wrong. Please try again.");
}

/**
 * Owner memory controls domain service (FEAT-010, schema.md ConfirmedMemory,
 * C-043, C-044).
 *
 * Every read and write is scoped to the authenticated owner's accountId.
 * Only confirmed records exist here: creation always sets status active and
 * confirmedAt, and retrieval for later sessions reads active details only.
 */
export class MemoryService {
  private readonly db: MemoryDatabase;
  private readonly clock: () => Date;

  constructor(dependencies: MemoryServiceDependencies) {
    this.db = dependencies.db;
    this.clock = dependencies.clock ?? (() => new Date());
  }

  /**
   * C-043 GET: list owner ConfirmedMemory records, defaulting to active
   * details. Deleted details are visible only through the status filter.
   */
  async listMemories(
    accountId: string,
    status: ConfirmedMemoryStatus = "active",
  ): Promise<ConfirmedMemoryView[]> {
    const parsedStatus = parseInput(ConfirmedMemoryStatusSchema, status);
    const rows = await this.db
      .select()
      .from(confirmedMemories)
      .where(
        and(
          eq(confirmedMemories.accountId, accountId),
          eq(confirmedMemories.status, parsedStatus),
        ),
      )
      .orderBy(desc(confirmedMemories.confirmedAt), desc(confirmedMemories.id));
    return rows.map(projectConfirmedMemory);
  }

  /**
   * Active details only, for later session retrieval and context assembly
   * (NFR-032). Deleted records never cross this boundary.
   */
  async listActiveMemories(accountId: string): Promise<ConfirmedMemoryView[]> {
    return this.listMemories(accountId, "active");
  }

  /**
   * C-043 POST: persist an owner-confirmed detail. Empty label or text is
   * refused, sourceOwnerSessionId must belong to the acting owner, and the
   * record is saved active with confirmedAt set.
   */
  async createMemory(
    accountId: string,
    input: CreateMemoryRequest,
  ): Promise<ConfirmedMemoryView> {
    const parsed = parseInput(CreateMemoryRequestSchema, input);

    if (parsed.sourceOwnerSessionId !== undefined) {
      const [sourceSession] = await this.db
        .select({ id: ownerSessions.id })
        .from(ownerSessions)
        .where(
          and(
            eq(ownerSessions.id, parsed.sourceOwnerSessionId),
            eq(ownerSessions.accountId, accountId),
          ),
        )
        .limit(1);
      if (sourceSession === undefined) {
        throw new HttpError(400, "invalid_request", "Check the request details and try again.");
      }
    }

    const [agent] = await this.db
      .select({ id: personalAgents.id })
      .from(personalAgents)
      .where(eq(personalAgents.accountId, accountId))
      .limit(1);
    if (agent === undefined) {
      throw new HttpError(
        409,
        "personal_agent_unavailable",
        "Set up your personal agent before saving memory.",
      );
    }

    const now = this.clock();
    const [row] = await this.db
      .insert(confirmedMemories)
      .values({
        id: randomUUID(),
        accountId,
        personalAgentId: agent.id,
        ...(parsed.sourceOwnerSessionId === undefined
          ? {}
          : { sourceOwnerSessionId: parsed.sourceOwnerSessionId }),
        label: parsed.label,
        detailText: parsed.detailText,
        status: "active",
        confirmedAt: now,
        deletedAt: null,
        updatedAt: now,
      })
      .returning();
    if (row === undefined) {
      throw internalError();
    }
    return projectConfirmedMemory(row);
  }

  /**
   * C-044 PATCH: correct label and/or detailText on an active owner record.
   * Missing or another owner's memoryId is not found; a deleted record is a
   * 409 state conflict. Validation runs before any stored value is changed.
   */
  async updateMemory(
    accountId: string,
    memoryId: string,
    input: UpdateMemoryRequest,
  ): Promise<ConfirmedMemoryView> {
    const parsedId = parseInput(MemoryIdSchema, memoryId);
    const parsed = parseInput(UpdateMemoryRequestSchema, input);

    const [existing] = await this.db
      .select()
      .from(confirmedMemories)
      .where(
        and(
          eq(confirmedMemories.id, parsedId),
          eq(confirmedMemories.accountId, accountId),
        ),
      )
      .limit(1);
    if (existing === undefined) {
      throw memoryNotFound();
    }
    if (existing.status !== "active") {
      throw memoryNotActive();
    }

    const [updated] = await this.db
      .update(confirmedMemories)
      .set({
        ...(parsed.label === undefined ? {} : { label: parsed.label }),
        ...(parsed.detailText === undefined
          ? {}
          : { detailText: parsed.detailText }),
        updatedAt: this.clock(),
      })
      .where(
        and(
          eq(confirmedMemories.id, parsedId),
          eq(confirmedMemories.accountId, accountId),
          eq(confirmedMemories.status, "active"),
        ),
      )
      .returning();
    if (updated !== undefined) {
      return projectConfirmedMemory(updated);
    }

    // A concurrent delete won the state transition after the read.
    const [current] = await this.db
      .select()
      .from(confirmedMemories)
      .where(
        and(
          eq(confirmedMemories.id, parsedId),
          eq(confirmedMemories.accountId, accountId),
        ),
      )
      .limit(1);
    if (current === undefined) {
      throw memoryNotFound();
    }
    throw memoryNotActive();
  }

  /**
   * C-044 DELETE: mark an owner record deleted with deletedAt set so later
   * sessions exclude it immediately. Repeating the delete is idempotent and
   * returns the already-deleted record without changing deletedAt.
   */
  async deleteMemory(accountId: string, memoryId: string): Promise<ConfirmedMemoryView> {
    const parsedId = parseInput(MemoryIdSchema, memoryId);
    const now = this.clock();

    const [deleted] = await this.db
      .update(confirmedMemories)
      .set({ status: "deleted", deletedAt: now, updatedAt: now })
      .where(
        and(
          eq(confirmedMemories.id, parsedId),
          eq(confirmedMemories.accountId, accountId),
          eq(confirmedMemories.status, "active"),
        ),
      )
      .returning();
    if (deleted !== undefined) {
      return projectConfirmedMemory(deleted);
    }

    const [existing] = await this.db
      .select()
      .from(confirmedMemories)
      .where(
        and(
          eq(confirmedMemories.id, parsedId),
          eq(confirmedMemories.accountId, accountId),
        ),
      )
      .limit(1);
    if (existing === undefined) {
      throw memoryNotFound();
    }
    return projectConfirmedMemory(existing);
  }
}

export function createMemoryService(
  dependencies: MemoryServiceDependencies,
): MemoryService {
  return new MemoryService(dependencies);
}
