import { z } from "zod";

/** Required transport header on every Mobile App request. */
export const CORRELATION_ID_HEADER = "X-Correlation-Id";

/**
 * Transport-only correlation id from the frozen HTTP contract
 * (`.contracts/api/paths/C-055-health.yaml`).
 */
export const CorrelationIdSchema = z
  .string()
  .min(1, "Must be between 1 and 128 characters.")
  .max(128, "Must be between 1 and 128 characters.")
  .refine((value) => value.trim().length > 0, "Must not be blank.");

/** Health state used by synthetic mobile-client checks under NFR-008. */
export const HealthStatusSchema = z.enum(["ok", "degraded"]);

/**
 * Response body for `GET /healthz` and the contract `/health` path
 * (`.contracts/api/paths/C-055-health.yaml`, C-055).
 */
export const HealthResponseSchema = z
  .object({
    status: HealthStatusSchema,
  })
  .strict();

export type HealthStatus = z.infer<typeof HealthStatusSchema>;
export type HealthResponse = z.infer<typeof HealthResponseSchema>;
