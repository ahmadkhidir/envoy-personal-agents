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
