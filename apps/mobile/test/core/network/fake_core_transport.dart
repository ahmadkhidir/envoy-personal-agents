import 'dart:convert';

import 'package:envoy/core/network/network.dart';

/// Deterministic in-memory transport for Core Service contract tests.
class FakeCoreTransport implements CoreHttpTransport {
  final List<CoreHttpRequest> requests = <CoreHttpRequest>[];
  final List<CoreHttpResponse> _queued = <CoreHttpResponse>[];

  /// Optional handler for concurrent or multi-step scenarios. When null the
  /// next queued response is returned.
  Future<CoreHttpResponse> Function(CoreHttpRequest request, int index)?
  handler;

  bool closed = false;

  void enqueue(CoreHttpResponse response) {
    _queued.add(response);
  }

  void enqueueJson(
    int statusCode, {
    Object? body,
    Map<String, String> headers = const <String, String>{},
  }) {
    enqueue(
      CoreHttpResponse(
        statusCode: statusCode,
        headers: headers,
        body: body == null ? '' : jsonEncode(body),
      ),
    );
  }

  @override
  Future<CoreHttpResponse> send(CoreHttpRequest request) async {
    requests.add(request);
    final handler = this.handler;
    if (handler != null) {
      return handler(request, requests.length - 1);
    }
    if (_queued.isEmpty) {
      throw StateError(
        'No fake response queued for ${request.method.wire} ${request.uri}',
      );
    }
    return _queued.removeAt(0);
  }

  @override
  void close() {
    closed = true;
  }
}

Map<String, Object?> jsonBodyOf(CoreHttpRequest request) {
  final String? body = request.body;
  if (body == null) {
    throw StateError('Request has no body.');
  }
  return Map<String, Object?>.from(jsonDecode(body) as Map);
}

/// Minimal valid fixtures for Phase 1 contract responses.
Map<String, Object?> accountJson({
  String id = 'acc_1',
  String email = 'maya@example.com',
  String displayName = 'Maya',
  String status = 'active',
  String locale = 'en-US',
  bool? mfaEnabled,
  int? spendLimitMinor,
  String? spendCurrency,
  String? pendingEmail,
  String? onboardingCompletedAt,
}) {
  return <String, Object?>{
    'id': id,
    'email': email,
    'displayName': displayName,
    'status': status,
    'locale': locale,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
    'mfaEnabled': ?mfaEnabled,
    'spendLimitMinor': ?spendLimitMinor,
    'spendCurrency': ?spendCurrency,
    'pendingEmail': ?pendingEmail,
    'onboardingCompletedAt': ?onboardingCompletedAt,
  };
}

Map<String, Object?> personalAgentJson({
  String id = 'pa_1',
  String accountId = 'acc_1',
  String status = 'active',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'status': status,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> sessionJson({
  String id = 'ses_1',
  String accountId = 'acc_1',
  String deviceLabel = 'Maya iPhone',
  String platform = 'ios',
  String status = 'active',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'deviceLabel': deviceLabel,
    'platform': platform,
    'lastActiveAt': '2026-12-29T09:00:00.000Z',
    'status': status,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> signUpResultJson({bool includeAgent = true}) {
  return <String, Object?>{
    'account': accountJson(),
    if (includeAgent) 'personalAgent': personalAgentJson(),
    'legalAcceptances': <Map<String, Object?>>[
      legalAcceptanceJson(documentType: 'terms'),
      legalAcceptanceJson(documentType: 'privacy'),
      legalAcceptanceJson(documentType: 'aiDisclosure'),
    ],
    'accessToken': 'access-1',
    'refreshToken': 'refresh-1',
    'expiresAt': '2026-12-30T09:00:00.000Z',
    'session': sessionJson(),
  };
}

Map<String, Object?> legalDocumentJson({
  String id = 'doc_terms',
  String documentType = 'terms',
  String version = '1.0',
}) {
  return <String, Object?>{
    'id': id,
    'documentType': documentType,
    'version': version,
    'title': 'Terms of Service',
    'bodyText': 'Terms body',
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

Map<String, Object?> legalAcceptanceJson({
  String id = 'la_1',
  String documentType = 'terms',
  String documentVersion = '1.0',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'documentType': documentType,
    'documentVersion': documentVersion,
    'acceptedAt': '2026-12-29T09:00:00.000Z',
    'createdAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> friendshipJson({
  String id = 'fr_1',
  String status = 'active',
}) {
  return <String, Object?>{
    'id': id,
    'accountAId': 'acc_1',
    'accountBId': 'acc_2',
    'accountAConsentStatus': 'consented',
    'accountBConsentStatus': 'consented',
    'status': status,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> friendshipViewJson({
  String id = 'fr_1',
  String status = 'active',
}) {
  return <String, Object?>{
    'friendship': friendshipJson(id: id, status: status),
    'otherAccount': <String, Object?>{'id': 'acc_2', 'displayName': 'Sam'},
    'direction': 'received',
  };
}

Map<String, Object?> notificationJson({
  String id = 'n_1',
  bool read = false,
  String? actingPersonalAgentId = 'pa_1',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': 'acc_1',
    'kind': 'approvalRequest',
    'summary': 'Your personal agent needs approval.',
    'actingPersonalAgentId': ?actingPersonalAgentId,
    if (read) 'readAt': '2026-12-29T10:00:00.000Z',
    'createdAt': '2026-12-29T09:30:00.000Z',
  };
}

Map<String, Object?> safetyReportJson({
  String id = 'sr_1',
  String? reasonCode = 'spam',
}) {
  return <String, Object?>{
    'id': id,
    'reporterAccountId': 'acc_1',
    'reasonCode': ?reasonCode,
    'status': 'open',
    'createdAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> errorJson({
  String code = 'invalid_request',
  String message = 'The request could not be completed.',
  int? retryAfterSeconds,
  String? correlationId,
}) {
  return <String, Object?>{
    'code': code,
    'message': message,
    'retryAfterSeconds': ?retryAfterSeconds,
    'correlationId': ?correlationId,
  };
}

Map<String, Object?> ownerSessionJson({
  String id = 'os_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String title = 'Weekend plans',
  String? previewText = 'Let us plan Saturday.',
  String status = 'active',
  String? deletedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'title': title,
    'previewText': ?previewText,
    'status': status,
    'deletedAt': ?deletedAt,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:05:00.000Z',
  };
}

Map<String, Object?> sessionMessageJson({
  String id = 'sm_1',
  String ownerSessionId = 'os_1',
  String senderKind = 'owner',
  String senderAccountId = 'acc_1',
  String? senderPersonalAgentId,
  String body = 'Plan a dinner for Saturday.',
}) {
  final String? agentId = senderKind == 'personalAgent'
      ? (senderPersonalAgentId ?? 'pa_1')
      : senderPersonalAgentId;
  return <String, Object?>{
    'id': id,
    'ownerSessionId': ownerSessionId,
    'senderKind': senderKind,
    'senderAccountId': senderAccountId,
    'senderPersonalAgentId': ?agentId,
    'body': body,
    'createdAt': '2026-12-29T09:01:00.000Z',
  };
}

Map<String, Object?> memoryProposalJson({
  String label = 'Dinner preference',
  String detailText = 'Prefers vegetarian restaurants.',
}) {
  return <String, Object?>{'label': label, 'detailText': detailText};
}

Map<String, Object?> proposalParticipantJson({
  String accountId = 'acc_2',
  String personalAgentId = 'pa_2',
  String displayName = 'Sam',
}) {
  return <String, Object?>{
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'displayName': displayName,
  };
}

Map<String, Object?> friendThreadProposalJson({
  String proposalId = 'prop_1',
  String purpose = 'Coordinate Saturday dinner.',
  List<Object?>? participants,
}) {
  return <String, Object?>{
    'proposalId': proposalId,
    'purpose': purpose,
    'participants': participants ?? <Object?>[proposalParticipantJson()],
  };
}

Map<String, Object?> addParticipantProposalJson({
  String proposalId = 'prop_2',
  String friendThreadId = 'ft_1',
  String? ownerSessionId = 'os_1',
  String accountId = 'acc_3',
  String personalAgentId = 'pa_3',
  String displayName = 'Alex',
  String purpose = 'Plan the trip.',
}) {
  return <String, Object?>{
    'proposalId': proposalId,
    'friendThreadId': friendThreadId,
    'ownerSessionId': ?ownerSessionId,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'displayName': displayName,
    'purpose': purpose,
  };
}

Map<String, Object?> sessionTurnResultJson({
  String status = 'completed',
  String ownerSessionId = 'os_1',
  Map<String, Object?>? ownerMessage,
  Map<String, Object?>? agentMessage,
  List<Object?>? searchResults,
  Map<String, Object?>? memoryProposal,
  Map<String, Object?>? friendThreadProposal,
  Map<String, Object?>? addParticipantProposal,
}) {
  return <String, Object?>{
    'status': status,
    'ownerMessage':
        ownerMessage ??
        sessionMessageJson(id: 'sm_owner', ownerSessionId: ownerSessionId),
    'agentMessage': ?agentMessage,
    'searchResults': ?searchResults,
    'memoryProposal': ?memoryProposal,
    'friendThreadProposal': ?friendThreadProposal,
    'addParticipantProposal': ?addParticipantProposal,
  };
}

Map<String, Object?> policyRuleJson({
  String id = 'pr_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String actionCategory = 'messaging',
  String scopeType = 'allFriends',
  String? scopeAccountId,
  String? scopeFriendGroupId,
  String effect = 'allow',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'actionCategory': actionCategory,
    'scopeType': scopeType,
    'scopeAccountId': ?scopeAccountId,
    'scopeFriendGroupId': ?scopeFriendGroupId,
    'effect': effect,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> policyRuleValidationJson({
  List<Object?> conflicts = const <Object?>[],
}) {
  return <String, Object?>{'conflicts': conflicts};
}

Map<String, Object?> responseDesignJson({
  String id = 'rd_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String instructionText = 'Keep replies short and concrete.',
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'instructionText': instructionText,
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> confirmedMemoryJson({
  String id = 'cm_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String? sourceOwnerSessionId = 'os_1',
  String label = 'Dinner preference',
  String detailText = 'Prefers vegetarian restaurants.',
  String status = 'active',
  String? deletedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'sourceOwnerSessionId': ?sourceOwnerSessionId,
    'label': label,
    'detailText': detailText,
    'status': status,
    'deletedAt': ?deletedAt,
    'confirmedAt': '2026-12-29T09:02:00.000Z',
    'updatedAt': '2026-12-29T09:02:00.000Z',
  };
}

Map<String, Object?> personalAgentActorJson({
  String personalAgentId = 'pa_1',
  String accountId = 'acc_1',
  String ownerDisplayName = 'Maya',
}) {
  return <String, Object?>{
    'personalAgentId': personalAgentId,
    'accountId': accountId,
    'ownerDisplayName': ownerDisplayName,
  };
}

Map<String, Object?> approvalRequestJson({
  String id = 'ar_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String? ownerSessionId = 'os_1',
  String? friendThreadId,
  String actionCategory = 'purchases',
  String actionType = 'purchase',
  String actionSummary = 'Buy two concert tickets.',
  String counterpartyLabel = 'Ticket seller',
  int? amountMinor = 12000,
  String? amountCurrency = 'USD',
  String? approvalReason = 'overSpendLimit',
  String status = 'pending',
  String? decidedAt,
}) {
  return <String, Object?>{
    'id': id,
    'accountId': accountId,
    'personalAgentId': personalAgentId,
    'ownerSessionId': ?ownerSessionId,
    'friendThreadId': ?friendThreadId,
    'actionCategory': actionCategory,
    'actionType': actionType,
    'actionSummary': actionSummary,
    'counterpartyLabel': counterpartyLabel,
    'amountMinor': ?amountMinor,
    'amountCurrency': ?amountCurrency,
    'approvalReason': ?approvalReason,
    'status': status,
    'decidedAt': ?decidedAt,
    'createdAt': '2026-12-29T09:00:00.000Z',
  };
}

Map<String, Object?> connectedActionJson({
  String id = 'ca_1',
  String connectedAccountId = 'acc_google_1',
  String? approvalRequestId = 'ar_1',
  String personalAgentId = 'pa_1',
  String actionType = 'emailSend',
  String targetSummary = 'Send dinner invitation to Sam.',
  int? amountMinor,
  String? amountCurrency,
  String idempotencyKey = 'idem_1',
  String status = 'executed',
  String? resultSummary = 'Message sent.',
  String? completedAt,
}) {
  final bool terminal =
      status == 'executed' || status == 'failed' || status == 'denied';
  final String? resolvedCompletedAt =
      completedAt ?? (terminal ? '2026-12-29T09:04:00.000Z' : null);
  return <String, Object?>{
    'id': id,
    'connectedAccountId': connectedAccountId,
    'approvalRequestId': ?approvalRequestId,
    'personalAgentId': personalAgentId,
    'actionType': actionType,
    'targetSummary': targetSummary,
    'amountMinor': ?amountMinor,
    'amountCurrency': ?amountCurrency,
    'idempotencyKey': idempotencyKey,
    'status': status,
    'resultSummary': ?resultSummary,
    'createdAt': '2026-12-29T09:03:00.000Z',
    'completedAt': ?resolvedCompletedAt,
  };
}

Map<String, Object?> approvalRequestViewJson({
  Map<String, Object?>? approvalRequest,
  Map<String, Object?>? requester,
  bool sourceAvailable = true,
  Map<String, Object?>? connectedAction,
}) {
  return <String, Object?>{
    'approvalRequest': approvalRequest ?? approvalRequestJson(),
    'requester': requester ?? personalAgentActorJson(),
    'sourceAvailable': sourceAvailable,
    'connectedAction': ?connectedAction,
  };
}

Map<String, Object?> approvalDecisionResultJson({
  Map<String, Object?>? approvalRequest,
  Map<String, Object?>? connectedAction,
}) {
  return <String, Object?>{
    'approvalRequest':
        approvalRequest ??
        approvalRequestJson(
          status: 'approved',
          decidedAt: '2026-12-29T09:10:00.000Z',
        ),
    'connectedAction': ?connectedAction,
  };
}

Map<String, Object?> approvalPageJson({
  List<Object?>? items,
  int pendingCount = 1,
}) {
  return <String, Object?>{
    'items': items ?? <Object?>[approvalRequestViewJson()],
    'pendingCount': pendingCount,
  };
}
