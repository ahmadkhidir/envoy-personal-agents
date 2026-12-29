import { createHash, randomUUID } from "node:crypto";

import {
  and,
  asc,
  count,
  desc,
  eq,
  isNull,
  lt,
  or,
  sql,
} from "drizzle-orm";
import type { ZodType } from "zod";

import type { AnalyticsDispatcher } from "../analytics/index.js";
import { deviceRegistrations, notifications } from "../db/schema.js";
import type { DeviceRegistration } from "../db/schema.js";
import { DeliveryError, type PushDelivery } from "../delivery/index.js";
import { HttpError } from "../http/errors.js";
import { createLogger, type Logger } from "../http/logger.js";
import {
  emitNotificationAnalyticsEvent,
  type NotificationAnalyticsContext,
} from "./analytics.js";
import {
  RecordNotificationInputSchema,
  RegisterDeviceRequestSchema,
  type RecordNotificationInput,
  type RegisterDeviceRequest,
} from "./contracts.js";
import {
  projectDeviceRegistration,
  projectNotification,
  type DeviceRegistrationView,
  type NotificationPageView,
  type NotificationView,
} from "./projections.js";
import { buildNotificationPushMessage } from "./push.js";
import type {
  NotificationReadContext,
  NotificationsDatabase,
  NotificationTriggerContext,
} from "./types.js";

/** Default C-050 page size when the request omits `limit`. */
export const DEFAULT_NOTIFICATION_PAGE_SIZE = 20;

const MAX_CURSOR_LIMIT = Number.MAX_SAFE_INTEGER - 1;
const REVOKED_TOKEN_PREFIX = "revoked:";

export interface NotificationServiceDependencies {
  readonly db: NotificationsDatabase;
  readonly analytics: AnalyticsDispatcher;
  readonly pushDelivery?: PushDelivery;
  readonly logger?: Logger;
  readonly clock?: () => Date;
}

export interface WriteNotificationOptions {
  /**
   * Optional transaction executor. Supply the caller's transaction to write
   * an invitation and its Notification atomically; dispatch push only after
   * that transaction commits.
   */
  readonly db?: NotificationsDatabase;
}

export interface DeviceRevocationOptions {
  /** Optional caller transaction so session and device revocation stay atomic. */
  readonly db?: NotificationsDatabase;
}

export interface WrittenNotification {
  readonly notification: NotificationView;
  /** False when the source event was already recorded (FEAT-013 dedupe). */
  readonly created: boolean;
}

function parseInput<T>(schema: ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new HttpError(400, "invalid_request", "Check the request details and try again.");
  }
  return result.data;
}

/**
 * Stable Notification id derived from the owner and source event. Hashing the
 * event key keeps source identifiers and any caller data out of the record
 * while making duplicate triggers converge on one Notification (FEAT-013).
 */
function notificationIdFor(accountId: string, sourceEventId: string): string {
  const digest = createHash("sha256")
    .update(accountId)
    .update("\0")
    .update(sourceEventId)
    .digest("hex");
  return `ntf_${digest.slice(0, 32)}`;
}

/**
 * Per-row tombstone for a revoked registration. NFR-044 requires the push
 * token to be deleted immediately; the non-null unique `push_token` column
 * needs a distinct value per revoked row that contains no token material.
 */
function revokedPushTokenFor(deviceRegistrationId: string): string {
  return `${REVOKED_TOKEN_PREFIX}${deviceRegistrationId}`;
}

function encodeNotificationCursor(createdAt: Date, id: string): string {
  return Buffer.from(
    JSON.stringify({ v: 1, createdAt: createdAt.toISOString(), id }),
    "utf8",
  ).toString("base64url");
}

function parseNotificationCursor(cursor: string): {
  readonly createdAt: Date;
  readonly id: string;
} | null {
  if (!/^[A-Za-z0-9_-]+$/.test(cursor)) {
    return null;
  }
  try {
    const raw = JSON.parse(
      Buffer.from(cursor, "base64url").toString("utf8"),
    ) as unknown;
    if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
      return null;
    }
    const record = raw as Record<string, unknown>;
    if (
      record["v"] !== 1 ||
      typeof record["createdAt"] !== "string" ||
      typeof record["id"] !== "string" ||
      record["id"].length === 0
    ) {
      return null;
    }
    const createdAt = new Date(record["createdAt"]);
    if (
      Number.isNaN(createdAt.getTime()) ||
      createdAt.toISOString() !== record["createdAt"]
    ) {
      return null;
    }
    return { createdAt, id: record["id"] };
  } catch {
    return null;
  }
}

/**
 * Notification Delivery domain service: in-app Notification writes and read
 * state, Push Notification Service attempts, and DeviceRegistration lifecycle
 * (FEAT-013, NFR-037, NFR-040, NFR-044, C-050–C-053).
 */
export class NotificationService {
  private readonly db: NotificationsDatabase;
  private readonly analytics: AnalyticsDispatcher;
  private readonly pushDelivery: PushDelivery | undefined;
  private readonly logger: Logger;
  private readonly clock: () => Date;

  constructor(dependencies: NotificationServiceDependencies) {
    this.db = dependencies.db;
    this.analytics = dependencies.analytics;
    this.pushDelivery = dependencies.pushDelivery;
    this.logger = dependencies.logger ?? createLogger({ level: "info" });
    this.clock = dependencies.clock ?? (() => new Date());
  }

  /**
   * Write the in-app Notification without attempting push. Use this inside a
   * caller transaction via `options.db`, then call `dispatchNotificationPush`
   * only after the transaction commits (services/core/AGENTS.md).
   */
  async writeNotification(
    input: RecordNotificationInput,
    options: WriteNotificationOptions = {},
  ): Promise<WrittenNotification> {
    const parsed = parseInput(RecordNotificationInputSchema, input);
    const db = options.db ?? this.db;
    const id = notificationIdFor(parsed.accountId, parsed.sourceEventId);
    const now = this.clock();

    const [inserted] = await db
      .insert(notifications)
      .values({
        id,
        accountId: parsed.accountId,
        kind: parsed.kind,
        summary: parsed.summary,
        createdAt: now,
        ...(parsed.actingPersonalAgentId === undefined
          ? {}
          : { actingPersonalAgentId: parsed.actingPersonalAgentId }),
        ...(parsed.friendshipId === undefined ? {} : { friendshipId: parsed.friendshipId }),
        ...(parsed.friendThreadId === undefined ? {} : { friendThreadId: parsed.friendThreadId }),
        ...(parsed.approvalRequestId === undefined
          ? {}
          : { approvalRequestId: parsed.approvalRequestId }),
        ...(parsed.connectedActionId === undefined
          ? {}
          : { connectedActionId: parsed.connectedActionId }),
        ...(parsed.safetyReportId === undefined
          ? {}
          : { safetyReportId: parsed.safetyReportId }),
      })
      .onConflictDoNothing({ target: notifications.id })
      .returning();

    if (inserted !== undefined) {
      return { notification: projectNotification(inserted), created: true };
    }

    const [existing] = await db
      .select()
      .from(notifications)
      .where(and(eq(notifications.id, id), eq(notifications.accountId, parsed.accountId)))
      .limit(1);
    if (existing === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return { notification: projectNotification(existing), created: false };
  }

  /**
   * Record an in-app Notification and, only after it is committed, attempt
   * push delivery to active devices (FEAT-013, NFR-037). Push failures are
   * logged without token material and never remove the in-app record.
   */
  async recordNotification(
    input: RecordNotificationInput,
    context: NotificationTriggerContext = {},
  ): Promise<NotificationView> {
    const written = await this.writeNotification(input);
    if (written.created) {
      await this.dispatchNotificationPush(written.notification, context);
    }
    return written.notification;
  }

  /**
   * Attempt push delivery for an already committed Notification to every
   * active DeviceRegistration belonging to its owner. A failed or denied push
   * is local to the attempt; the in-app Notification remains unchanged.
   */
  async dispatchNotificationPush(
    notification: NotificationView,
    context: NotificationTriggerContext = {},
  ): Promise<void> {
    const pushDelivery = this.pushDelivery;
    if (pushDelivery === undefined) {
      return;
    }
    const correlationId = context.correlationId;
    const log =
      correlationId === undefined || correlationId.length === 0
        ? this.logger
        : this.logger.child(correlationId);

    let devices: readonly Pick<DeviceRegistration, "id" | "pushToken">[];
    try {
      devices = await this.db
        .select({
          id: deviceRegistrations.id,
          pushToken: deviceRegistrations.pushToken,
        })
        .from(deviceRegistrations)
        .where(
          and(
            eq(deviceRegistrations.accountId, notification.accountId),
            eq(deviceRegistrations.status, "active"),
          ),
        )
        .orderBy(asc(deviceRegistrations.createdAt), asc(deviceRegistrations.id));
    } catch (error) {
      log.warn("notifications.push.device_lookup_failed", {
        notificationId: notification.id,
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      return;
    }

    await Promise.all(
      devices.map(async (device) => {
        if (
          device.pushToken.length === 0 ||
          device.pushToken.startsWith(REVOKED_TOKEN_PREFIX)
        ) {
          return;
        }
        try {
          await pushDelivery.send(
            buildNotificationPushMessage(notification, device.pushToken),
          );
        } catch (error) {
          const fields: Record<string, unknown> = {
            notificationId: notification.id,
            notificationKind: notification.kind,
            deviceRegistrationId: device.id,
            errorName: error instanceof Error ? error.name : "UnknownError",
          };
          if (error instanceof DeliveryError) {
            fields["code"] = error.code;
            fields["provider"] = error.provider;
            if (error.status !== undefined) {
              fields["status"] = error.status;
            }
          }
          log.warn("notifications.push.failed", fields);
        }
      }),
    );
  }

  /** C-050: owner-scoped newest-first Notification list with unread count. */
  async listNotifications(
    accountId: string,
    query: {
      readonly filter?: "all" | "unread";
      readonly cursor?: string;
      readonly limit?: number;
    } = {},
  ): Promise<NotificationPageView> {
    const filter = query.filter ?? "all";
    const limit = query.limit ?? DEFAULT_NOTIFICATION_PAGE_SIZE;
    if (
      (filter !== "all" && filter !== "unread") ||
      !Number.isInteger(limit) ||
      limit < 1 ||
      limit > MAX_CURSOR_LIMIT
    ) {
      throw new HttpError(400, "invalid_request", "Check the request details and try again.");
    }

    let cursor: { readonly createdAt: Date; readonly id: string } | undefined;
    if (query.cursor !== undefined) {
      const parsedCursor = parseNotificationCursor(query.cursor);
      if (parsedCursor === null) {
        throw new HttpError(400, "invalid_request", "Check the request details and try again.");
      }
      cursor = parsedCursor;
    }

    const conditions = [eq(notifications.accountId, accountId)];
    if (filter === "unread") {
      conditions.push(isNull(notifications.readAt));
    }
    if (cursor !== undefined) {
      const olderThanCursor = or(
        lt(notifications.createdAt, cursor.createdAt),
        and(
          eq(notifications.createdAt, cursor.createdAt),
          lt(notifications.id, cursor.id),
        ),
      );
      if (olderThanCursor !== undefined) {
        conditions.push(olderThanCursor);
      }
    }

    const [rows, unreadRows] = await Promise.all([
      this.db
        .select()
        .from(notifications)
        .where(and(...conditions))
        .orderBy(desc(notifications.createdAt), desc(notifications.id))
        .limit(limit + 1),
      this.db
        .select({ value: count() })
        .from(notifications)
        .where(and(eq(notifications.accountId, accountId), isNull(notifications.readAt))),
    ]);

    const unreadValue = unreadRows[0]?.value;
    const unreadCount = typeof unreadValue === "number" ? unreadValue : Number(unreadValue ?? 0);
    const pageRows = rows.slice(0, limit);
    const page: {
      items: NotificationView[];
      nextCursor?: string;
      unreadCount: number;
    } = {
      items: pageRows.map(projectNotification),
      unreadCount,
    };

    if (rows.length > limit) {
      const last = pageRows[pageRows.length - 1];
      if (last !== undefined) {
        page.nextCursor = encodeNotificationCursor(last.createdAt, last.id);
      }
    }
    return page;
  }

  /** C-051: mark one owner Notification read and emit EVT-017 if opened. */
  async markNotificationRead(
    accountId: string,
    notificationId: string,
    context: NotificationReadContext,
  ): Promise<NotificationView> {
    const now = this.clock();
    const [updated] = await this.db
      .update(notifications)
      .set({ readAt: now })
      .where(
        and(
          eq(notifications.id, notificationId),
          eq(notifications.accountId, accountId),
          isNull(notifications.readAt),
        ),
      )
      .returning();

    let row = updated;
    if (row === undefined) {
      const [existing] = await this.db
        .select()
        .from(notifications)
        .where(
          and(
            eq(notifications.id, notificationId),
            eq(notifications.accountId, accountId),
          ),
        )
        .limit(1);
      row = existing;
    }
    if (row === undefined) {
      throw new HttpError(
        404,
        "notification_not_found",
        "The requested resource was not found.",
      );
    }

    const view = projectNotification(row);
    const analyticsContext: NotificationAnalyticsContext = {
      correlationId: context.correlationId,
      accountId,
      occurredAt: now,
      ...(context.sessionId === undefined ? {} : { sessionId: context.sessionId }),
      ...(context.platform === undefined ? {} : { platform: context.platform }),
      ...(context.locale === undefined ? {} : { locale: context.locale }),
    };
    await emitNotificationAnalyticsEvent(
      this.analytics,
      this.logger,
      analyticsContext,
      "notification_opened",
      view,
    );
    return view;
  }

  /** C-050: mark every unread Notification for the owner read (idempotent). */
  async markAllNotificationsRead(accountId: string): Promise<void> {
    const now = this.clock();
    await this.db
      .update(notifications)
      .set({ readAt: now })
      .where(and(eq(notifications.accountId, accountId), isNull(notifications.readAt)));
  }

  /**
   * C-052: create or refresh the active DeviceRegistration for the owner and
   * Push Notification Service registration token. The token is stored server
   * side only and never returned in the DeviceRegistrationView.
   */
  async registerDevice(
    accountId: string,
    input: RegisterDeviceRequest,
  ): Promise<DeviceRegistrationView> {
    const parsed = parseInput(RegisterDeviceRequestSchema, input);
    const now = this.clock();
    const [row] = await this.db
      .insert(deviceRegistrations)
      .values({
        id: randomUUID(),
        accountId,
        platform: parsed.platform,
        pushToken: parsed.pushToken,
        status: "active",
        createdAt: now,
        updatedAt: now,
      })
      .onConflictDoUpdate({
        target: deviceRegistrations.pushToken,
        set: {
          accountId,
          platform: parsed.platform,
          status: "active",
          updatedAt: now,
        },
      })
      .returning();
    if (row === undefined) {
      throw new HttpError(500, "internal_error", "Something went wrong. Please try again.");
    }
    return projectDeviceRegistration(row);
  }

  /**
   * C-053: revoke an owner-scoped DeviceRegistration and remove its push
   * token immediately (NFR-044). Unknown or foreign ids return 404.
   */
  async revokeDevice(accountId: string, deviceRegistrationId: string): Promise<void> {
    const revoked = await this.revokeOwnedDevice(
      accountId,
      deviceRegistrationId,
      this.db,
    );
    if (!revoked) {
      throw new HttpError(404, "device_not_found", "The requested resource was not found.");
    }
  }

  /**
   * Sign-out hook (FEAT-013, FEAT-014, NFR-044): revoke only the supplied
   * DeviceRegistration when it belongs to the signing-out owner and delete the
   * stored push token immediately. Supply a transaction executor to keep the
   * session and device revocations atomic.
   */
  async revokeDeviceForSignOut(
    accountId: string,
    deviceRegistrationId: string | undefined,
    options: DeviceRevocationOptions = {},
  ): Promise<boolean> {
    if (deviceRegistrationId === undefined || deviceRegistrationId.length === 0) {
      return false;
    }
    return this.revokeOwnedDevice(
      accountId,
      deviceRegistrationId,
      options.db ?? this.db,
    );
  }

  /**
   * Sign-out/recovery/account deletion hook (FEAT-013, FEAT-014, NFR-044):
   * revoke every DeviceRegistration owned by the account and delete all push
   * tokens. Supply a transaction executor to keep revocation atomic.
   */
  async revokeAllDevicesForAccount(
    accountId: string,
    options: DeviceRevocationOptions = {},
  ): Promise<number> {
    const now = this.clock();
    const rows = await (options.db ?? this.db)
      .update(deviceRegistrations)
      .set({
        status: "revoked",
        pushToken: sql<string>`${REVOKED_TOKEN_PREFIX} || ${deviceRegistrations.id}`,
        updatedAt: now,
      })
      .where(eq(deviceRegistrations.accountId, accountId))
      .returning({ id: deviceRegistrations.id });
    return rows.length;
  }

  private async revokeOwnedDevice(
    accountId: string,
    deviceRegistrationId: string,
    db: NotificationsDatabase,
  ): Promise<boolean> {
    const now = this.clock();
    const [row] = await db
      .update(deviceRegistrations)
      .set({
        status: "revoked",
        pushToken: revokedPushTokenFor(deviceRegistrationId),
        updatedAt: now,
      })
      .where(
        and(
          eq(deviceRegistrations.id, deviceRegistrationId),
          eq(deviceRegistrations.accountId, accountId),
        ),
      )
      .returning({ id: deviceRegistrations.id });
    return row !== undefined;
  }
}

export function createNotificationService(
  dependencies: NotificationServiceDependencies,
): NotificationService {
  return new NotificationService(dependencies);
}

/** Plural alias matching the notifications domain folder name. */
export const createNotificationsService = createNotificationService;
