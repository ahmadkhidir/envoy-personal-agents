import { z } from "zod";

/** Account email format from docs/Envoy/schema.md Account.email (C-013). */
const emailSchema = z
  .string()
  .trim()
  .min(1, "Enter an email address.")
  .max(320, "Email address is too long.")
  .regex(/^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/, "Enter a valid email address.");

/**
 * PATCH /account request body (C-011). Shape validation only; empty strings
 * and paired spend-limit semantics are checked by the domain service so they
 * map to the contract's 422 response.
 */
export const UpdateAccountRequestSchema = z
  .object({
    displayName: z.string().max(100, "Display name must be 100 characters or fewer.").optional(),
    locale: z.string().max(20, "Locale must be 20 characters or fewer.").optional(),
    mfaEnabled: z.boolean().optional(),
    newCredential: z
      .string()
      .max(4096, "Credential must be 4096 characters or fewer.")
      .optional(),
    spendLimitMinor: z
      .union([
        z.number().int().min(0, "Spend limit must be zero or more."),
        z.null(),
      ])
      .optional(),
    spendCurrency: z
      .union([z.string().regex(/^[A-Z]{3}$/, "Currency must be a three-letter uppercase code."), z.null()])
      .optional(),
  })
  .strict()
  .refine((value) => Object.keys(value).length > 0, {
    message: "At least one account setting is required.",
  });

export type UpdateAccountRequest = z.infer<typeof UpdateAccountRequestSchema>;

/** POST /account/email-change request body (C-013). */
export const StartEmailChangeRequestSchema = z
  .object({
    email: emailSchema,
  })
  .strict();

export type StartEmailChangeRequest = z.infer<typeof StartEmailChangeRequestSchema>;

/** PUT /account/email-change request body (C-013). */
export const VerifyEmailChangeRequestSchema = z
  .object({
    verificationCode: z
      .string()
      .trim()
      .min(1, "Enter the verification code.")
      .max(64, "Verification code is too long."),
  })
  .strict();

export type VerifyEmailChangeRequest = z.infer<typeof VerifyEmailChangeRequestSchema>;

/** GET /account/sessions query string (C-014). */
export const ListAccountSessionsQuerySchema = z
  .object({
    status: z.enum(["active", "revoked"]).optional(),
  })
  .strict();

export type ListAccountSessionsQuery = z.infer<typeof ListAccountSessionsQuerySchema>;

/** PUT /account/profile request body (C-018). Empty strings mean not provided. */
export const UpdateOwnerProfileRequestSchema = z
  .object({
    availabilityText: z
      .string()
      .max(2000, "Availability must be 2000 characters or fewer."),
    preferencesText: z
      .string()
      .max(2000, "Preferences must be 2000 characters or fewer."),
    boundariesText: z
      .string()
      .max(2000, "Boundaries must be 2000 characters or fewer."),
  })
  .strict();

export type UpdateOwnerProfileRequest = z.infer<typeof UpdateOwnerProfileRequestSchema>;
