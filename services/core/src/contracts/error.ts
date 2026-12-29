import { z } from "zod";

/**
 * Transport-only error envelope from the frozen HTTP contract
 * (`.contracts/api/openapi.yaml` components.schemas.Error, used by C-055).
 */
export const ErrorResponseSchema = z
  .object({
    code: z.string(),
    message: z.string(),
    retryAfterSeconds: z.number().int().min(0).optional(),
    correlationId: z.string().optional(),
  })
  .strict();

export type ErrorResponse = z.infer<typeof ErrorResponseSchema>;
