import { z } from "zod";

/** Notification kinds from docs/Envoy/schema.md Notification and C-050/C-051. */
export const NotificationKindSchema = z.enum([
  "friendInvitation",
  "joinRequest",
  "negotiationOutcome",
  "approvalRequest",
  "actionResult",
  "safety",
  "system",
]);

export type NotificationKind = z.infer<typeof NotificationKindSchema>;

/** Device platforms from docs/Envoy/schema.md DeviceRegistration and C-052. */
export const DevicePlatformSchema = z.enum(["ios", "android"]);

export type DevicePlatform = z.infer<typeof DevicePlatformSchema>;

/** GET /notifications query string (C-050). The service applies the limit default. */
export const ListNotificationsQuerySchema = z
  .object({
    filter: z.enum(["all", "unread"]).optional(),
    cursor: z.string().min(1).optional(),
    limit: z
      .string()
      .regex(/^[1-9][0-9]*$/, "Limit must be a positive whole number.")
      .transform((value) => Number(value))
      .pipe(z.number().int().min(1).max(Number.MAX_SAFE_INTEGER - 1))
      .optional(),
  })
  .strict();

export type ListNotificationsQuery = z.infer<typeof ListNotificationsQuerySchema>;

/**
 * POST /devices request body (C-052). `pushToken` bounds follow
 * docs/Envoy/schema.md DeviceRegistration.pushToken (maxLength 500).
 */
export const RegisterDeviceRequestSchema = z
  .object({
    platform: DevicePlatformSchema,
    pushToken: z
      .string()
      .trim()
      .min(1, "Push registration token is required.")
      .max(500, "Push registration token must be 500 characters or fewer.")
      .refine(
        (value) => !/[\r\n\0]/.test(value),
        "Push registration token must not contain control characters.",
      ),
  })
  .strict();

export type RegisterDeviceRequest = z.infer<typeof RegisterDeviceRequestSchema>;

const notificationReferenceSchema = z.string().trim().min(1);

/**
 * Trigger input for an in-app Notification (FEAT-013, NFR-037).
 *
 * `sourceEventId` is the stable idempotency key for the triggering event and
 * is hashed into the Notification id rather than persisted or returned.
 * Unknown fields are rejected so source message bodies, email addresses, and
 * other payload data cannot enter the Notification record.
 */
export const RecordNotificationInputSchema = z
  .object({
    accountId: notificationReferenceSchema,
    sourceEventId: notificationReferenceSchema.max(512),
    kind: NotificationKindSchema,
    summary: z.string().trim().min(1).max(500),
    actingPersonalAgentId: notificationReferenceSchema.optional(),
    friendshipId: notificationReferenceSchema.optional(),
    friendThreadId: notificationReferenceSchema.optional(),
    approvalRequestId: notificationReferenceSchema.optional(),
    connectedActionId: notificationReferenceSchema.optional(),
    safetyReportId: notificationReferenceSchema.optional(),
  })
  .strict();

export type RecordNotificationInput = z.infer<typeof RecordNotificationInputSchema>;
