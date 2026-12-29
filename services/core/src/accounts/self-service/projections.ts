import type { OwnerProfile } from "../../db/schema.js";

/** Transport projection of OwnerProfile (C-018, schema.md OwnerProfile). */
export interface OwnerProfileView {
  readonly id: string;
  readonly accountId: string;
  readonly availabilityText: string;
  readonly preferencesText: string;
  readonly boundariesText: string;
  readonly createdAt: string;
  readonly updatedAt: string;
}

export function projectOwnerProfile(profile: OwnerProfile): OwnerProfileView {
  return {
    id: profile.id,
    accountId: profile.accountId,
    availabilityText: profile.availabilityText,
    preferencesText: profile.preferencesText,
    boundariesText: profile.boundariesText,
    createdAt: profile.createdAt.toISOString(),
    updatedAt: profile.updatedAt.toISOString(),
  };
}
