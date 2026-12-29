import type {
  Account,
  ActionLogEntry,
  ApprovalRequest,
  ConfirmedMemory,
  ConnectedAccount,
  ConnectedAction,
  FriendGroup,
  FriendGroupMember,
  FriendThread,
  Friendship,
  LegalAcceptance,
  ModelUsageRecord,
  Notification,
  OwnerProfile,
  OwnerSession,
  PaymentMethod,
  PersonalAgent,
  PolicyRule,
  PrivacyRequest,
  ResponseDesign,
  SafetyReport,
  SessionMessage,
  ThreadMessage,
  ThreadParticipant,
} from "../db/schema.js";

/** Transport projection of PrivacyRequest (C-016, schema.md PrivacyRequest). */
export interface PrivacyRequestView {
  readonly id: string;
  readonly accountId: string;
  readonly requestType: PrivacyRequest["requestType"];
  readonly status: PrivacyRequest["status"];
  readonly requestedAt: string;
  readonly completedAt?: string;
  readonly updatedAt: string;
}

export function projectPrivacyRequest(request: PrivacyRequest): PrivacyRequestView {
  const view: {
    id: string;
    accountId: string;
    requestType: PrivacyRequest["requestType"];
    status: PrivacyRequest["status"];
    requestedAt: string;
    completedAt?: string;
    updatedAt: string;
  } = {
    id: request.id,
    accountId: request.accountId,
    requestType: request.requestType,
    status: request.status,
    requestedAt: request.requestedAt.toISOString(),
    updatedAt: request.updatedAt.toISOString(),
  };
  if (request.completedAt !== null) {
    view.completedAt = request.completedAt.toISOString();
  }
  return view;
}

/**
 * Export projections for the PrivacyExport envelope (C-017, FEAT-014).
 * Optional fields are omitted rather than serialized as null, matching the
 * emitted entity schemas. ConnectedAccount.secretReference,
 * PaymentMethod.providerReference, DeviceRegistration.pushToken, and
 * AccountSession credential material have no projection and are never
 * exported.
 */

export function projectExportAccount(account: Account): Record<string, unknown> {
  return {
    id: account.id,
    externalSubjectId: account.externalSubjectId,
    email: account.email,
    ...(account.pendingEmail === null ? {} : { pendingEmail: account.pendingEmail }),
    ...(account.emailVerifiedAt === null
      ? {}
      : { emailVerifiedAt: account.emailVerifiedAt.toISOString() }),
    ...(account.ageConfirmedAt === null
      ? {}
      : { ageConfirmedAt: account.ageConfirmedAt.toISOString() }),
    ...(account.onboardingCompletedAt === null
      ? {}
      : { onboardingCompletedAt: account.onboardingCompletedAt.toISOString() }),
    mfaEnabled: account.mfaEnabled,
    ...(account.credentialUpdatedAt === null
      ? {}
      : { credentialUpdatedAt: account.credentialUpdatedAt.toISOString() }),
    displayName: account.displayName,
    status: account.status,
    locale: account.locale,
    ...(account.spendLimitMinor === null
      ? {}
      : {
          spendLimitMinor: account.spendLimitMinor,
          ...(account.spendCurrency === null ? {} : { spendCurrency: account.spendCurrency }),
        }),
    createdAt: account.createdAt.toISOString(),
    updatedAt: account.updatedAt.toISOString(),
  };
}

export function projectExportPersonalAgent(agent: PersonalAgent): Record<string, unknown> {
  return {
    id: agent.id,
    accountId: agent.accountId,
    status: agent.status,
    createdAt: agent.createdAt.toISOString(),
    updatedAt: agent.updatedAt.toISOString(),
  };
}

export function projectExportOwnerProfile(profile: OwnerProfile): Record<string, unknown> {
  return {
    id: profile.id,
    accountId: profile.accountId,
    availabilityText: profile.availabilityText,
    preferencesText: profile.preferencesText,
    boundariesText: profile.boundariesText,
    createdAt: profile.createdAt.toISOString(),
    updatedAt: profile.updatedAt.toISOString(),
  };
}

export function projectExportLegalAcceptance(row: LegalAcceptance): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    documentType: row.documentType,
    documentVersion: row.documentVersion,
    acceptedAt: row.acceptedAt.toISOString(),
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportFriendship(row: Friendship): Record<string, unknown> {
  return {
    id: row.id,
    accountAId: row.accountAId,
    accountBId: row.accountBId,
    accountAConsentStatus: row.accountAConsentStatus,
    accountBConsentStatus: row.accountBConsentStatus,
    ...(row.blockedByAccountId === null ? {} : { blockedByAccountId: row.blockedByAccountId }),
    status: row.status,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportFriendGroup(row: FriendGroup): Record<string, unknown> {
  return {
    id: row.id,
    ownerAccountId: row.ownerAccountId,
    name: row.name,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportFriendGroupMember(row: FriendGroupMember): Record<string, unknown> {
  return {
    id: row.id,
    friendGroupId: row.friendGroupId,
    memberAccountId: row.memberAccountId,
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportOwnerSession(row: OwnerSession): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    title: row.title,
    previewText: row.previewText,
    status: row.status,
    ...(row.deletedAt === null ? {} : { deletedAt: row.deletedAt.toISOString() }),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportSessionMessage(row: SessionMessage): Record<string, unknown> {
  return {
    id: row.id,
    ownerSessionId: row.ownerSessionId,
    senderKind: row.senderKind,
    senderAccountId: row.senderAccountId,
    ...(row.senderPersonalAgentId === null
      ? {}
      : { senderPersonalAgentId: row.senderPersonalAgentId }),
    body: row.body,
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportFriendThread(row: FriendThread): Record<string, unknown> {
  return {
    id: row.id,
    purpose: row.purpose,
    status: row.status,
    negotiationStatus: row.negotiationStatus,
    ...(row.closedAt === null ? {} : { closedAt: row.closedAt.toISOString() }),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportThreadParticipant(row: ThreadParticipant): Record<string, unknown> {
  return {
    id: row.id,
    friendThreadId: row.friendThreadId,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    joiningStatus: row.joiningStatus,
    controlMode: row.controlMode,
    ...(row.confirmedAt === null ? {} : { confirmedAt: row.confirmedAt.toISOString() }),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportThreadMessage(row: ThreadMessage): Record<string, unknown> {
  return {
    id: row.id,
    friendThreadId: row.friendThreadId,
    senderKind: row.senderKind,
    senderAccountId: row.senderAccountId,
    ...(row.senderPersonalAgentId === null
      ? {}
      : { senderPersonalAgentId: row.senderPersonalAgentId }),
    body: row.body,
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportConfirmedMemory(row: ConfirmedMemory): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    ...(row.sourceOwnerSessionId === null
      ? {}
      : { sourceOwnerSessionId: row.sourceOwnerSessionId }),
    label: row.label,
    detailText: row.detailText,
    status: row.status,
    confirmedAt: row.confirmedAt.toISOString(),
    ...(row.deletedAt === null ? {} : { deletedAt: row.deletedAt.toISOString() }),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportPolicyRule(row: PolicyRule): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    actionCategory: row.actionCategory,
    scopeType: row.scopeType,
    ...(row.scopeAccountId === null ? {} : { scopeAccountId: row.scopeAccountId }),
    ...(row.scopeFriendGroupId === null
      ? {}
      : { scopeFriendGroupId: row.scopeFriendGroupId }),
    effect: row.effect,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportResponseDesign(row: ResponseDesign): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    instructionText: row.instructionText,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportApproval(row: ApprovalRequest): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    personalAgentId: row.personalAgentId,
    ...(row.ownerSessionId === null ? {} : { ownerSessionId: row.ownerSessionId }),
    ...(row.friendThreadId === null ? {} : { friendThreadId: row.friendThreadId }),
    actionCategory: row.actionCategory,
    actionType: row.actionType,
    actionSummary: row.actionSummary,
    counterpartyLabel: row.counterpartyLabel,
    ...(row.amountMinor === null
      ? {}
      : {
          amountMinor: row.amountMinor,
          ...(row.amountCurrency === null ? {} : { amountCurrency: row.amountCurrency }),
        }),
    ...(row.approvalReason === null ? {} : { approvalReason: row.approvalReason }),
    status: row.status,
    ...(row.decidedAt === null ? {} : { decidedAt: row.decidedAt.toISOString() }),
    createdAt: row.createdAt.toISOString(),
  };
}

/** ConnectedAccountExport: connected account metadata without secretReference (C-017). */
export function projectExportConnectedAccount(row: ConnectedAccount): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    provider: row.provider,
    providerAccountLabel: row.providerAccountLabel,
    externalAccountId: row.externalAccountId,
    status: row.status,
    connectedAt: row.connectedAt.toISOString(),
    ...(row.revokedAt === null ? {} : { revokedAt: row.revokedAt.toISOString() }),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportConnectedAction(row: ConnectedAction): Record<string, unknown> {
  return {
    id: row.id,
    connectedAccountId: row.connectedAccountId,
    ...(row.approvalRequestId === null
      ? {}
      : { approvalRequestId: row.approvalRequestId }),
    personalAgentId: row.personalAgentId,
    actionType: row.actionType,
    targetSummary: row.targetSummary,
    ...(row.amountMinor === null
      ? {}
      : {
          amountMinor: row.amountMinor,
          ...(row.amountCurrency === null ? {} : { amountCurrency: row.amountCurrency }),
        }),
    idempotencyKey: row.idempotencyKey,
    status: row.status,
    ...(row.resultSummary === null ? {} : { resultSummary: row.resultSummary }),
    createdAt: row.createdAt.toISOString(),
    ...(row.completedAt === null ? {} : { completedAt: row.completedAt.toISOString() }),
  };
}

export function projectExportActionLogEntry(row: ActionLogEntry): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    ...(row.personalAgentId === null ? {} : { personalAgentId: row.personalAgentId }),
    actorKind: row.actorKind,
    ...(row.ownerSessionId === null ? {} : { ownerSessionId: row.ownerSessionId }),
    ...(row.friendThreadId === null ? {} : { friendThreadId: row.friendThreadId }),
    ...(row.approvalRequestId === null
      ? {}
      : { approvalRequestId: row.approvalRequestId }),
    ...(row.connectedActionId === null
      ? {}
      : { connectedActionId: row.connectedActionId }),
    summary: row.summary,
    outcome: row.outcome,
    undoStatus: row.undoStatus,
    ...(row.relatedEntryId === null ? {} : { relatedEntryId: row.relatedEntryId }),
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportNotification(row: Notification): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    kind: row.kind,
    summary: row.summary,
    ...(row.actingPersonalAgentId === null
      ? {}
      : { actingPersonalAgentId: row.actingPersonalAgentId }),
    ...(row.friendshipId === null ? {} : { friendshipId: row.friendshipId }),
    ...(row.friendThreadId === null ? {} : { friendThreadId: row.friendThreadId }),
    ...(row.approvalRequestId === null
      ? {}
      : { approvalRequestId: row.approvalRequestId }),
    ...(row.connectedActionId === null
      ? {}
      : { connectedActionId: row.connectedActionId }),
    ...(row.safetyReportId === null ? {} : { safetyReportId: row.safetyReportId }),
    ...(row.readAt === null ? {} : { readAt: row.readAt.toISOString() }),
    createdAt: row.createdAt.toISOString(),
  };
}

export function projectExportSafetyReport(row: SafetyReport): Record<string, unknown> {
  return {
    id: row.id,
    reporterAccountId: row.reporterAccountId,
    ...(row.reportedAccountId === null
      ? {}
      : { reportedAccountId: row.reportedAccountId }),
    ...(row.reportedFriendshipId === null
      ? {}
      : { reportedFriendshipId: row.reportedFriendshipId }),
    ...(row.reportedPersonalAgentId === null
      ? {}
      : { reportedPersonalAgentId: row.reportedPersonalAgentId }),
    ...(row.reportedFriendThreadId === null
      ? {}
      : { reportedFriendThreadId: row.reportedFriendThreadId }),
    ...(row.reportedThreadMessageId === null
      ? {}
      : { reportedThreadMessageId: row.reportedThreadMessageId }),
    ...(row.reportedActionLogEntryId === null
      ? {}
      : { reportedActionLogEntryId: row.reportedActionLogEntryId }),
    reasonCode: row.reasonCode,
    ...(row.descriptionText === null ? {} : { descriptionText: row.descriptionText }),
    status: row.status,
    createdAt: row.createdAt.toISOString(),
    ...(row.closedAt === null ? {} : { closedAt: row.closedAt.toISOString() }),
  };
}

export function projectExportPrivacyRequest(row: PrivacyRequest): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    requestType: row.requestType,
    status: row.status,
    requestedAt: row.requestedAt.toISOString(),
    ...(row.completedAt === null ? {} : { completedAt: row.completedAt.toISOString() }),
    updatedAt: row.updatedAt.toISOString(),
  };
}

/** PaymentMethodExport: display metadata without providerReference (C-017). */
export function projectExportPaymentMethod(row: PaymentMethod): Record<string, unknown> {
  return {
    id: row.id,
    accountId: row.accountId,
    provider: row.provider,
    label: row.label,
    brand: row.brand,
    last4: row.last4,
    isDefault: row.isDefault,
    status: row.status,
    connectedAt: row.connectedAt.toISOString(),
    ...(row.revokedAt === null ? {} : { revokedAt: row.revokedAt.toISOString() }),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function projectExportModelUsageRecord(row: ModelUsageRecord): Record<string, unknown> {
  return {
    id: row.id,
    featureId: row.featureId,
    ...(row.accountId === null ? {} : { accountId: row.accountId }),
    ...(row.personalAgentId === null ? {} : { personalAgentId: row.personalAgentId }),
    ...(row.ownerSessionId === null ? {} : { ownerSessionId: row.ownerSessionId }),
    ...(row.friendThreadId === null ? {} : { friendThreadId: row.friendThreadId }),
    provider: row.provider,
    modelVersion: row.modelVersion,
    inputTokens: row.inputTokens,
    outputTokens: row.outputTokens,
    costMinor: row.costMinor,
    costCurrency: row.costCurrency,
    createdAt: row.createdAt.toISOString(),
  };
}
