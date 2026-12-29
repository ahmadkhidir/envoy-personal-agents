import type { SafetyReport } from "../db/schema.js";

/**
 * Transport projection of SafetyReport (docs/Envoy/schema.md SafetyReport,
 * C-054). Absent optional fields are omitted rather than serialized as null,
 * and no owner-session or unrelated target content is included.
 */
export interface SafetyReportView {
  readonly id: string;
  readonly reporterAccountId: string;
  readonly reportedAccountId?: string;
  readonly reportedFriendshipId?: string;
  readonly reportedPersonalAgentId?: string;
  readonly reportedFriendThreadId?: string;
  readonly reportedThreadMessageId?: string;
  readonly reportedActionLogEntryId?: string;
  readonly reasonCode: SafetyReport["reasonCode"];
  readonly descriptionText?: string;
  readonly status: SafetyReport["status"];
  readonly createdAt: string;
  readonly closedAt?: string;
}

export function projectSafetyReport(row: SafetyReport): SafetyReportView {
  const view: {
    id: string;
    reporterAccountId: string;
    reportedAccountId?: string;
    reportedFriendshipId?: string;
    reportedPersonalAgentId?: string;
    reportedFriendThreadId?: string;
    reportedThreadMessageId?: string;
    reportedActionLogEntryId?: string;
    reasonCode: SafetyReport["reasonCode"];
    descriptionText?: string;
    status: SafetyReport["status"];
    createdAt: string;
    closedAt?: string;
  } = {
    id: row.id,
    reporterAccountId: row.reporterAccountId,
    reasonCode: row.reasonCode,
    status: row.status,
    createdAt: row.createdAt.toISOString(),
  };

  if (row.reportedAccountId !== null) {
    view.reportedAccountId = row.reportedAccountId;
  }
  if (row.reportedFriendshipId !== null) {
    view.reportedFriendshipId = row.reportedFriendshipId;
  }
  if (row.reportedPersonalAgentId !== null) {
    view.reportedPersonalAgentId = row.reportedPersonalAgentId;
  }
  if (row.reportedFriendThreadId !== null) {
    view.reportedFriendThreadId = row.reportedFriendThreadId;
  }
  if (row.reportedThreadMessageId !== null) {
    view.reportedThreadMessageId = row.reportedThreadMessageId;
  }
  if (row.reportedActionLogEntryId !== null) {
    view.reportedActionLogEntryId = row.reportedActionLogEntryId;
  }
  if (row.descriptionText !== null) {
    view.descriptionText = row.descriptionText;
  }
  if (row.closedAt !== null) {
    view.closedAt = row.closedAt.toISOString();
  }
  return view;
}

/** Envelope for GET /safety-reports (C-054). */
export interface SafetyReportListResponse {
  readonly items: readonly SafetyReportView[];
}
