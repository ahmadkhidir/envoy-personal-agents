import { z } from "zod";

import { DeliveryValidationError } from "./errors.js";

/** Schema bounds follow DeviceRegistration.token (max 500) in docs/Envoy/schema.md. */
const pushTokenSchema = z
  .string()
  .trim()
  .min(1, "Push registration token is required.")
  .max(500, "Push registration token must be 500 characters or fewer.")
  .refine((value) => !/[\r\n\0]/.test(value), "Push registration token must not contain control characters.");

const pushTitleSchema = z
  .string()
  .trim()
  .min(1, "Notification title is required.")
  .max(200, "Notification title must be 200 characters or fewer.");

const pushBodySchema = z
  .string()
  .trim()
  .min(1, "Notification body is required.")
  .max(1_000, "Notification body must be 1,000 characters or fewer.");

const pushDataSchema = z
  .record(
    z
      .string()
      .min(1)
      .max(64)
      .regex(
        /^[A-Za-z0-9_.-]+$/,
        "Notification data keys must contain only letters, digits, dots, underscores, or hyphens.",
      ),
    z.string().max(1_024, "Notification data values must be 1,024 characters or fewer."),
  )
  .refine((value) => Object.keys(value).length <= 20, "Notification data must have 20 keys or fewer.");

const pushNotificationMessageSchema = z
  .object({
    token: pushTokenSchema,
    title: pushTitleSchema,
    body: pushBodySchema,
    data: pushDataSchema.optional(),
  })
  .strict();

export interface PushNotificationMessage {
  readonly token: string;
  readonly title: string;
  readonly body: string;
  readonly data?: Readonly<Record<string, string>>;
}

export interface PushTransportMessage {
  readonly token: string;
  readonly title: string;
  readonly body: string;
  readonly data?: Readonly<Record<string, string>>;
}

export interface PushTransportResult {
  readonly messageId?: string;
}

/** Provider transport boundary; notifications code only calls this. */
export interface PushTransport {
  send(message: PushTransportMessage): Promise<PushTransportResult>;
}

export interface PushDeliveryReceipt {
  readonly provider: string;
  readonly messageId?: string;
}

/**
 * Provider-neutral Push Notification Service boundary (FEAT-013, NFR-037).
 * The caller commits the in-app Notification before calling this adapter.
 */
export interface PushDelivery {
  send(message: PushNotificationMessage): Promise<PushDeliveryReceipt>;
}

export function validatePushNotificationMessage(input: unknown): PushNotificationMessage {
  const result = pushNotificationMessageSchema.safeParse(input);
  if (!result.success) {
    throw new DeliveryValidationError(
      result.error.issues.map((issue) => {
        const field = issue.path.join(".") || "message";
        return `${field}: ${issue.message}`;
      }),
    );
  }
  const parsed = result.data;
  return parsed.data === undefined
    ? Object.freeze({ token: parsed.token, title: parsed.title, body: parsed.body })
    : Object.freeze({
        token: parsed.token,
        title: parsed.title,
        body: parsed.body,
        data: Object.freeze({ ...parsed.data }),
      });
}

export function buildPushTransportMessage(
  message: PushNotificationMessage,
): PushTransportMessage {
  return message.data === undefined
    ? {
        token: message.token,
        title: message.title,
        body: message.body,
      }
    : {
        token: message.token,
        title: message.title,
        body: message.body,
        data: message.data,
      };
}
