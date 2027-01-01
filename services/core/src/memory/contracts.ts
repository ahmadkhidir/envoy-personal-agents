import { z } from "zod";

/**
 * ConfirmedMemory status values from docs/Envoy/schema.md ConfirmedMemory and
 * C-043/C-044.
 */
export const ConfirmedMemoryStatusSchema = z.enum(["active", "deleted"]);

export type ConfirmedMemoryStatus = z.infer<typeof ConfirmedMemoryStatusSchema>;

/**
 * Stable ConfirmedMemory identifier. Used for C-044 path parameters; blank
 * identifiers are rejected at the boundary before any lookup.
 */
export const MemoryIdSchema = z.string().trim().min(1);

/** C-044 path parameters. */
export const MemoryParamsSchema = z
  .object({
    memoryId: MemoryIdSchema,
  })
  .strict();

export type MemoryParams = z.infer<typeof MemoryParamsSchema>;

const memoryLabelSchema = z
  .string()
  .trim()
  .min(1, "Enter a label for this memory.")
  .max(100, "Labels must be 100 characters or fewer.");

const memoryDetailTextSchema = z
  .string()
  .trim()
  .min(1, "Enter the detail to remember.")
  .max(5000, "Memory detail must be 5000 characters or fewer.");

/** GET /memories query string (C-043). Omit status to read active details. */
export const ListMemoriesQuerySchema = z
  .object({
    status: ConfirmedMemoryStatusSchema.optional(),
  })
  .strict();

export type ListMemoriesQuery = z.infer<typeof ListMemoriesQuerySchema>;

/**
 * POST /memories request body (C-043). Strict so a proposal identifier,
 * unconfirmed flag, or other transport-only field can never be persisted.
 */
export const CreateMemoryRequestSchema = z
  .object({
    label: memoryLabelSchema,
    detailText: memoryDetailTextSchema,
    sourceOwnerSessionId: z.string().trim().min(1).optional(),
  })
  .strict();

export type CreateMemoryRequest = z.infer<typeof CreateMemoryRequestSchema>;

/**
 * PATCH /memories/{memoryId} request body (C-044). At least one of label or
 * detailText is required; an empty or blank correction is refused before any
 * stored detail is touched.
 */
export const UpdateMemoryRequestSchema = z
  .object({
    label: memoryLabelSchema.optional(),
    detailText: memoryDetailTextSchema.optional(),
  })
  .strict()
  .refine(
    (value) => value.label !== undefined || value.detailText !== undefined,
    "Provide a label, detail text, or both.",
  );

export type UpdateMemoryRequest = z.infer<typeof UpdateMemoryRequestSchema>;
