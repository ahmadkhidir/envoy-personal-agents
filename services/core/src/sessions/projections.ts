import type { OwnerSession, SessionMessage } from "../db/schema.js";
import type { OwnerSessionView, SessionMessageView } from "./contracts.js";

/**
 * Transport projection of OwnerSession (schema.md OwnerSession, C-025/C-026).
 * Required entity fields are always present; `deletedAt` is omitted unless
 * the session is soft-deleted.
 */

export function projectOwnerSession(session: OwnerSession): OwnerSessionView {
  const view: {
    id: string;
    accountId: string;
    personalAgentId: string;
    title: string;
    previewText: string;
    status: OwnerSession["status"];
    deletedAt?: string;
    createdAt: string;
    updatedAt: string;
  } = {
    id: session.id,
    accountId: session.accountId,
    personalAgentId: session.personalAgentId,
    title: session.title,
    previewText: session.previewText,
    status: session.status,
    createdAt: session.createdAt.toISOString(),
    updatedAt: session.updatedAt.toISOString(),
  };
  if (session.deletedAt !== null) {
    view.deletedAt = session.deletedAt.toISOString();
  }
  return view;
}

/**
 * Transport projection of SessionMessage (schema.md SessionMessage, C-027).
 * `senderPersonalAgentId` is omitted for owner messages.
 */

export function projectSessionMessage(message: SessionMessage): SessionMessageView {
  const view: {
    id: string;
    ownerSessionId: string;
    senderKind: SessionMessage["senderKind"];
    senderAccountId: string;
    senderPersonalAgentId?: string;
    body: string;
    createdAt: string;
  } = {
    id: message.id,
    ownerSessionId: message.ownerSessionId,
    senderKind: message.senderKind,
    senderAccountId: message.senderAccountId,
    body: message.body,
    createdAt: message.createdAt.toISOString(),
  };
  if (message.senderPersonalAgentId !== null) {
    view.senderPersonalAgentId = message.senderPersonalAgentId;
  }
  return view;
}

/** Page envelope returned by GET /owner-sessions/{ownerSessionId}/messages. */
export interface SessionMessagePageView {
  readonly items: readonly SessionMessageView[];
  readonly nextCursor?: string;
}

/** Default C-027 message page size when `limit` is omitted. */
export const DEFAULT_SESSION_MESSAGE_PAGE_SIZE = 50;

/** Derive the owner-visible session title from the first owner message. */
export function deriveSessionTitle(body: string): string {
  return body.trim().slice(0, 100);
}

/** Derive the latest-message preview text (max 200 characters). */
export function deriveSessionPreview(body: string): string {
  return body.trim().slice(0, 200);
}
