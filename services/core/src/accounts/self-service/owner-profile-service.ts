import { randomUUID } from "node:crypto";

import { eq } from "drizzle-orm";

import { ownerProfiles } from "../../db/schema.js";
import { HttpError } from "../../http/errors.js";
import type { UpdateOwnerProfileRequest } from "./contracts.js";
import { projectOwnerProfile, type OwnerProfileView } from "./projections.js";
import type { SelfServiceDatabase } from "./types.js";

export interface OwnerProfileServiceDependencies {
  readonly db: SelfServiceDatabase;
  readonly clock?: () => Date;
}

/**
 * Owner profile CRUD (C-018, FEAT-010, FEAT-014, NFR-041). Exactly one
 * OwnerProfile belongs to an owner; reading before saving yields an empty
 * profile whose fields mean the detail is not provided.
 */
export class OwnerProfileService {
  private readonly db: SelfServiceDatabase;
  private readonly clock: () => Date;

  constructor(dependencies: OwnerProfileServiceDependencies) {
    this.db = dependencies.db;
    this.clock = dependencies.clock ?? (() => new Date());
  }

  /** C-018 GET: return the single OwnerProfile, creating an empty one if absent. */
  async getOwnerProfile(accountId: string): Promise<OwnerProfileView> {
    const [existing] = await this.db
      .select()
      .from(ownerProfiles)
      .where(eq(ownerProfiles.accountId, accountId))
      .limit(1);
    if (existing !== undefined) {
      return projectOwnerProfile(existing);
    }

    const now = this.clock();
    const [inserted] = await this.db
      .insert(ownerProfiles)
      .values({
        id: randomUUID(),
        accountId,
        availabilityText: "",
        preferencesText: "",
        boundariesText: "",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoNothing({ target: ownerProfiles.accountId })
      .returning();
    if (inserted !== undefined) {
      return projectOwnerProfile(inserted);
    }

    const [raced] = await this.db
      .select()
      .from(ownerProfiles)
      .where(eq(ownerProfiles.accountId, accountId))
      .limit(1);
    if (raced === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return projectOwnerProfile(raced);
  }

  /** C-018 PUT: save availability, preferences, and boundaries (empty allowed). */
  async updateOwnerProfile(
    accountId: string,
    input: UpdateOwnerProfileRequest,
  ): Promise<OwnerProfileView> {
    const now = this.clock();
    const [row] = await this.db
      .insert(ownerProfiles)
      .values({
        id: randomUUID(),
        accountId,
        availabilityText: input.availabilityText,
        preferencesText: input.preferencesText,
        boundariesText: input.boundariesText,
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoUpdate({
        target: ownerProfiles.accountId,
        set: {
          availabilityText: input.availabilityText,
          preferencesText: input.preferencesText,
          boundariesText: input.boundariesText,
          updatedAt: now,
        },
      })
      .returning();
    if (row === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return projectOwnerProfile(row);
  }
}

export function createOwnerProfileService(
  dependencies: OwnerProfileServiceDependencies,
): OwnerProfileService {
  return new OwnerProfileService(dependencies);
}
