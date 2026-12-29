import { z } from "zod";

/** Privacy request types from docs/Envoy/schema.md PrivacyRequest (C-016). */
export const PrivacyRequestTypeSchema = z.enum(["access", "export", "correction", "erasure"]);

export type PrivacyRequestType = z.infer<typeof PrivacyRequestTypeSchema>;

/** POST /account/privacy-requests request body (C-016). */
export const CreatePrivacyRequestRequestSchema = z
  .object({
    requestType: PrivacyRequestTypeSchema,
  })
  .strict();

export type CreatePrivacyRequestRequest = z.infer<typeof CreatePrivacyRequestRequestSchema>;
