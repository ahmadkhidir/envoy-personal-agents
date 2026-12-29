import { z } from "zod";

import { LegalDocumentTypeSchema } from "../legal/contracts.js";

const platformSchema = z.enum(["ios", "android"]);
const deviceLabelSchema = z.string().trim().min(1).max(100);

const signUpLegalAcceptanceSchema = z
  .object({
    documentType: LegalDocumentTypeSchema,
    documentVersion: z.string().min(1).max(50),
  })
  .strict();

/** POST /auth/sign-up request body (C-002). */
export const SignUpRequestSchema = z
  .object({
    identityAssertion: z.string(),
    displayName: z.string().trim().min(1).max(100),
    locale: z.string().trim().min(1).max(20),
    ageConfirmed: z.boolean(),
    legalAcceptances: z.array(signUpLegalAcceptanceSchema).min(3),
    deviceLabel: deviceLabelSchema,
    platform: platformSchema,
  })
  .strict();

export type SignUpRequest = z.infer<typeof SignUpRequestSchema>;

/** POST /auth/sign-in request body (C-003). */
export const SignInRequestSchema = z
  .object({
    identityAssertion: z.string(),
    deviceLabel: deviceLabelSchema,
    platform: platformSchema,
  })
  .strict();

export type SignInRequest = z.infer<typeof SignInRequestSchema>;

/** POST /auth/sign-in/continuation request bodies (C-004). */
export const SignInContinuationRequestSchema = z.discriminatedUnion("step", [
  z
    .object({
      step: z.literal("mfa"),
      mfaChallengeId: z.string(),
      code: z.string(),
    })
    .strict(),
  z
    .object({
      step: z.literal("legalReacceptance"),
      reacceptanceToken: z.string(),
      documentType: LegalDocumentTypeSchema,
      documentVersion: z.string().max(50),
    })
    .strict(),
  z
    .object({
      step: z.literal("reactivation"),
      reactivationToken: z.string(),
    })
    .strict(),
]);

export type SignInContinuationRequest = z.infer<typeof SignInContinuationRequestSchema>;

/** POST /auth/recovery/complete request body (C-005). */
export const RecoveryCompleteRequestSchema = z
  .object({
    identityAssertion: z.string(),
  })
  .strict();

export type RecoveryCompleteRequest = z.infer<typeof RecoveryCompleteRequestSchema>;

/** POST /auth/session request body (C-006). */
export const RotateSessionRequestSchema = z
  .object({
    refreshToken: z.string(),
  })
  .strict();

export type RotateSessionRequest = z.infer<typeof RotateSessionRequestSchema>;

/** DELETE /auth/session optional request body (C-006). */
export const SignOutRequestSchema = z
  .object({
    deviceRegistrationId: z.string().min(1).optional(),
  })
  .strict();

export type SignOutRequest = z.infer<typeof SignOutRequestSchema>;
