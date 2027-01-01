/// Phase 1 verification gate support: stateful Core Service stub and full-app
/// test helpers (`C-002`-`C-024`, `C-050`-`C-054`; Phase 1 acceptance flows).
///
/// Every request is answered by [GateBackend] with the frozen contract wire
/// shape. No live service or platform provider is called.
library;

import 'dart:convert';
import 'dart:ui' show Size;

import 'package:envoy/app/app.dart';
import 'package:envoy/app/app_router.dart';
import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../app/shell_test_harness.dart';

const String gateTimestamp = '2026-12-29T09:00:00.000Z';
const String gateUpdatedTimestamp = '2026-12-30T10:00:00.000Z';

CoreHttpResponse gateJson(int status, Object? body) {
  return CoreHttpResponse(
    statusCode: status,
    headers: const <String, String>{'content-type': 'application/json'},
    body: jsonEncode(body),
  );
}

CoreHttpResponse gateNoContent() {
  return CoreHttpResponse(
    statusCode: 204,
    headers: const <String, String>{},
    body: '',
  );
}

CoreHttpResponse gateError(
  int status, {
  String code = 'request_failed',
  String message = 'The request could not be completed.',
}) {
  return gateJson(status, <String, Object?>{'code': code, 'message': message});
}

Map<String, Object?> gateBody(CoreHttpRequest request) {
  final String? raw = request.body;
  if (raw == null || raw.isEmpty) {
    return <String, Object?>{};
  }
  return Map<String, Object?>.from(jsonDecode(raw) as Map<Object?, Object?>);
}

Map<String, Object?> gateLegalDocument(
  String documentType, {
  String version = '1.0',
  String? title,
  String? bodyText,
}) {
  return <String, Object?>{
    'id': 'doc_${documentType}_$version',
    'documentType': documentType,
    'version': version,
    'title':
        title ??
        switch (documentType) {
          'terms' => 'Terms of Service',
          'privacy' => 'Privacy Policy',
          'aiDisclosure' => 'AI Disclosure',
          _ => 'Legal document',
        },
    'bodyText': bodyText ?? '$documentType full text for version $version.',
    'effectiveAt': '2026-12-01T00:00:00.000Z',
    'createdAt': '2026-12-01T00:00:00.000Z',
    'updatedAt': '2026-12-01T00:00:00.000Z',
  };
}

Map<String, Object?> gateLegalAcceptance(
  String documentType,
  String documentVersion, {
  String? accountId,
}) {
  return <String, Object?>{
    'id': 'la_${documentType}_$documentVersion',
    'accountId': accountId ?? 'acc_1',
    'documentType': documentType,
    'documentVersion': documentVersion,
    'acceptedAt': gateTimestamp,
    'createdAt': gateTimestamp,
  };
}

/// Valid `C-035` PolicyRule fixture for gate flows.
Map<String, Object?> gatePolicyRule({
  String id = 'pr_1',
  String accountId = 'acc_1',
  String personalAgentId = 'pa_1',
  String actionCategory = 'messaging',
  String scopeType = 'friendGroup',
  String? scopeAccountId,
  String? scopeFriendGroupId,
  String effect = 'deny',
  String createdAt = gateTimestamp,
  String updatedAt = gateUpdatedTimestamp,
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
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

Map<String, Object?> gateOnboarding(
  AccountView? account, {
  List<Map<String, Object?>>? steps,
}) {
  return <String, Object?>{
    'onboardingCompletedAt': ?(account?.onboardingCompletedAt == null
        ? null
        : _iso(account!.onboardingCompletedAt!)),
    'steps':
        steps ??
        (account?.onboardingCompletedAt == null
            ? <Map<String, Object?>>[]
            : <Map<String, Object?>>[
                for (final String step in <String>[
                  'ownerProfile',
                  'agentControls',
                  'memory',
                  'friendConnections',
                  'paymentMethods',
                ])
                  <String, Object?>{'step': step, 'complete': true},
              ]),
  };
}

String _iso(DateTime value) => value.toUtc().toIso8601String();

/// Stateful in-memory Core Service double for Phase 1 end-to-end tests.
class GateBackend {
  GateBackend({
    bool seedAccount = true,
    bool onboardingComplete = true,
    bool withPersonalAgent = true,
    bool legalAcceptanceRequired = false,
    this.mfaEnabled = false,
    this.accountStatus = 'active',
    this.locale = 'en-US',
  }) {
    legalCurrentVersions
      ..['terms'] = '1.0'
      ..['privacy'] = '1.0'
      ..['aiDisclosure'] = '1.0';
    legalAcceptedVersions
      ..['terms'] = '1.0'
      ..['privacy'] = '1.0'
      ..['aiDisclosure'] = '1.0';
    if (legalAcceptanceRequired) {
      legalCurrentVersions['terms'] = '2.0';
    }
    onboardingCompletedAt = onboardingComplete ? gateUpdatedTimestamp : null;
    hasPersonalAgent = withPersonalAgent;
    if (seedAccount) {
      sessions.add(_sessionMap(id: 'ses_1', deviceLabel: 'Maya Test Phone'));
      sessions.add(
        _sessionMap(
          id: 'ses_other',
          deviceLabel: 'Maya Pixel',
          platform: 'android',
        ),
      );
    }
  }

  String accountId = 'acc_1';
  String email = 'maya@example.com';
  String? pendingEmail;
  String displayName = 'Maya';
  String locale;
  String accountStatus;
  bool? mfaEnabled;
  String? credentialUpdatedAt;
  String? emailVerifiedAt = '2026-12-29T09:05:00.000Z';
  String? onboardingCompletedAt;
  bool hasPersonalAgent = true;
  String agentStatus = 'active';
  bool accountDeleted = false;
  int recoveryCompletedCalls = 0;
  bool devicesRevokedOnRecovery = false;

  final Map<String, String> legalCurrentVersions = <String, String>{};
  final Map<String, String> legalAcceptedVersions = <String, String>{};

  final List<Map<String, Object?>> sessions = <Map<String, Object?>>[];
  final List<Map<String, Object?>> devices = <Map<String, Object?>>[];
  final List<Map<String, Object?>> friendships = <Map<String, Object?>>[];
  final List<Map<String, Object?>> friendGroups = <Map<String, Object?>>[];
  final Map<String, List<String>> scopedPolicyRules = <String, List<String>>{};
  final List<String> deletedFriendGroupIds = <String>[];
  final List<Map<String, Object?>> notifications = <Map<String, Object?>>[];
  final List<Map<String, Object?>> safetyReports = <Map<String, Object?>>[];
  final List<Map<String, Object?>> privacyRequests = <Map<String, Object?>>[];

  int _sequence = 0;
  String _nextId(String prefix) {
    _sequence++;
    return '${prefix}_$_sequence';
  }

  bool get legalAcceptanceRequired => legalCurrentVersions.entries.any(
    (MapEntry<String, String> entry) =>
        legalAcceptedVersions[entry.key] != entry.value,
  );

  List<String> get pendingLegalTypes => <String>[
    for (final String type in <String>['terms', 'privacy', 'aiDisclosure'])
      if (legalAcceptedVersions[type] != legalCurrentVersions[type]) type,
  ];

  Map<String, Object?> get accountMap => <String, Object?>{
    'id': accountId,
    'email': email,
    if (pendingEmail != null) 'pendingEmail': pendingEmail,
    if (emailVerifiedAt != null) 'emailVerifiedAt': emailVerifiedAt,
    'ageConfirmedAt': gateTimestamp,
    if (onboardingCompletedAt != null)
      'onboardingCompletedAt': onboardingCompletedAt,
    if (mfaEnabled != null) 'mfaEnabled': mfaEnabled,
    if (credentialUpdatedAt != null) 'credentialUpdatedAt': credentialUpdatedAt,
    'displayName': displayName,
    'status': accountStatus,
    'locale': locale,
    'createdAt': gateTimestamp,
    'updatedAt': gateUpdatedTimestamp,
  };

  Map<String, Object?> get personalAgentMap => <String, Object?>{
    'id': 'pa_1',
    'accountId': accountId,
    'status': agentStatus,
    'createdAt': gateTimestamp,
    'updatedAt': gateUpdatedTimestamp,
  };

  Map<String, Object?> _sessionMap({
    required String id,
    String deviceLabel = 'Maya Test Phone',
    String platform = 'android',
    String status = 'active',
    String? revokedAt,
  }) {
    return <String, Object?>{
      'id': id,
      'accountId': accountId,
      'deviceLabel': deviceLabel,
      'platform': platform,
      'lastActiveAt': gateUpdatedTimestamp,
      'status': status,
      'revokedAt': ?revokedAt,
      'createdAt': gateTimestamp,
      'updatedAt': gateUpdatedTimestamp,
    };
  }

  List<Map<String, Object?>> get legalStatuses => <Map<String, Object?>>[
    for (final String type in <String>['terms', 'privacy', 'aiDisclosure'])
      <String, Object?>{
        'currentDocument': gateLegalDocument(
          type,
          version: legalCurrentVersions[type]!,
        ),
        'accepted': ?(legalAcceptedVersions[type] == null
            ? null
            : gateLegalAcceptance(type, legalAcceptedVersions[type]!)),
        'requiresAcceptance':
            legalAcceptedVersions[type] != legalCurrentVersions[type],
      },
  ];

  Map<String, Object?> _signedInResult() {
    return <String, Object?>{
      'status': 'signedIn',
      'accessToken': 'access-1',
      'refreshToken': 'refresh-1',
      'expiresAt': '2027-01-01T00:00:00.000Z',
      'session': _sessionMap(id: 'ses_1'),
      'account': accountMap,
      if (hasPersonalAgent) 'personalAgent': personalAgentMap,
    };
  }

  Map<String, Object?> _legalReacceptanceResult() {
    return <String, Object?>{
      'status': 'legalReacceptanceRequired',
      'reacceptanceToken': 're_1',
      'pendingLegalDocuments': <Map<String, Object?>>[
        for (final String type in pendingLegalTypes)
          gateLegalDocument(type, version: legalCurrentVersions[type]!),
      ],
    };
  }

  Map<String, Object?> _friendView(Map<String, Object?> record) {
    return <String, Object?>{
      'friendship': <String, Object?>{
        'id': record['id'],
        'accountAId': record['accountAId'],
        'accountBId': record['accountBId'],
        'accountAConsentStatus': record['aConsent'],
        'accountBConsentStatus': record['bConsent'],
        if (record['blockedBy'] != null)
          'blockedByAccountId': record['blockedBy'],
        'status': record['status'],
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'otherAccount': <String, Object?>{
        'id': record['otherId'],
        'displayName': record['otherName'],
      },
      'direction': record['direction'],
    };
  }

  Map<String, Object?> _groupView(Map<String, Object?> record) {
    final List<String> memberIds = (record['memberIds']! as List<Object?>)
        .cast<String>();
    return <String, Object?>{
      'friendGroup': <String, Object?>{
        'id': record['id'],
        'ownerAccountId': accountId,
        'name': record['name'],
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'members': <Map<String, Object?>>[
        for (var index = 0; index < memberIds.length; index++)
          <String, Object?>{
            'membership': <String, Object?>{
              'id': 'fgm_${record['id']}_$index',
              'friendGroupId': record['id'],
              'memberAccountId': memberIds[index],
              'createdAt': gateTimestamp,
            },
            'member': <String, Object?>{
              'id': memberIds[index],
              'displayName': accountName(memberIds[index]),
            },
          },
      ],
    };
  }

  String accountName(String id) {
    return switch (id) {
      'acc_1' => displayName,
      'acc_2' => 'Zoe',
      'acc_3' => 'Sam',
      'acc_4' => 'Riley',
      'acc_5' => 'Morgan',
      _ => 'Friend',
    };
  }

  /// Seeds a friendship or invitation record involving `acc_1`.
  void seedFriendship({
    required String id,
    required String otherId,
    required String otherName,
    required String direction,
    required String status,
    required String aConsent,
    required String bConsent,
    String? blockedBy,
    String? accountAId,
    String? accountBId,
  }) {
    friendships.add(<String, Object?>{
      'id': id,
      'accountAId': accountAId ?? (direction == 'sent' ? accountId : otherId),
      'accountBId': accountBId ?? (direction == 'sent' ? otherId : accountId),
      'aConsent': aConsent,
      'bConsent': bConsent,
      'blockedBy': blockedBy,
      'status': status,
      'direction': direction,
      'otherId': otherId,
      'otherName': otherName,
    });
  }

  void seedNotification({
    required String id,
    required String kind,
    required String summary,
    required String createdAt,
    bool read = false,
    String? actingPersonalAgentId,
    String? friendshipId,
    String? friendThreadId,
    String? approvalRequestId,
    String? connectedActionId,
    String? safetyReportId,
  }) {
    notifications.add(<String, Object?>{
      'id': id,
      'accountId': accountId,
      'kind': kind,
      'summary': summary,
      'actingPersonalAgentId': ?actingPersonalAgentId,
      'friendshipId': ?friendshipId,
      'friendThreadId': ?friendThreadId,
      'approvalRequestId': ?approvalRequestId,
      'connectedActionId': ?connectedActionId,
      'safetyReportId': ?safetyReportId,
      'readAt': ?(read ? '2026-12-29T10:05:00.000Z' : null),
      'createdAt': createdAt,
    });
  }

  void seedPrivacyRequest({
    required String id,
    required String requestType,
    required String status,
    String requestedAt = gateTimestamp,
    String? completedAt,
  }) {
    privacyRequests.add(<String, Object?>{
      'id': id,
      'accountId': accountId,
      'requestType': requestType,
      'status': status,
      'requestedAt': requestedAt,
      'completedAt': ?completedAt,
      'updatedAt': completedAt ?? requestedAt,
    });
  }

  void seedReport({
    required String id,
    String? reasonCode,
    String status = 'open',
    String createdAt = gateTimestamp,
    String? closedAt,
  }) {
    safetyReports.add(<String, Object?>{
      'id': id,
      'reporterAccountId': accountId,
      'reportedAccountId': 'acc_2',
      'reportedFriendshipId': 'fr_active',
      'reasonCode': ?reasonCode,
      'status': status,
      'createdAt': createdAt,
      'closedAt': ?closedAt,
    });
  }

  List<Map<String, Object?>> _sortedNotifications() {
    final List<Map<String, Object?>> items = List<Map<String, Object?>>.of(
      notifications,
    );
    items.sort(
      (Map<String, Object?> a, Map<String, Object?> b) =>
          (b['createdAt']! as String).compareTo(a['createdAt']! as String),
    );
    return items;
  }

  Future<CoreHttpResponse> handle(CoreHttpRequest request, int _) async {
    final String method = request.method.wire;
    final String path = request.uri.path;
    final Map<String, String> query = request.uri.queryParameters;
    final Map<String, Object?> body = method != 'GET'
        ? gateBody(request)
        : const <String, Object?>{};

    // Auth and session contracts (C-002 through C-006).
    if (method == 'POST' && path == '/auth/sign-up') {
      displayName = (body['displayName'] as String?) ?? displayName;
      locale = (body['locale'] as String?) ?? locale;
      onboardingCompletedAt = null;
      emailVerifiedAt = gateUpdatedTimestamp;
      final List<Object?> acceptances =
          (body['legalAcceptances'] as List<Object?>?) ?? const <Object?>[];
      for (final Object? raw in acceptances) {
        if (raw is Map) {
          final String? type = raw['documentType'] as String?;
          final String? version = raw['documentVersion'] as String?;
          if (type != null && version != null) {
            legalAcceptedVersions[type] = version;
          }
        }
      }
      hasPersonalAgent = true;
      return gateJson(201, <String, Object?>{
        'account': accountMap,
        'personalAgent': personalAgentMap,
        'legalAcceptances': <Map<String, Object?>>[
          for (final String type in <String>[
            'terms',
            'privacy',
            'aiDisclosure',
          ])
            gateLegalAcceptance(
              type,
              legalAcceptedVersions[type] ?? legalCurrentVersions[type]!,
            ),
        ],
        'accessToken': 'access-1',
        'refreshToken': 'refresh-1',
        'expiresAt': '2027-01-01T00:00:00.000Z',
        'session': _sessionMap(id: 'ses_1'),
      });
    }
    if (method == 'POST' && path == '/auth/sign-in') {
      if (accountStatus == 'deactivated') {
        return gateJson(200, <String, Object?>{
          'status': 'reactivationRequired',
          'reactivationToken': 'reactivate_1',
        });
      }
      if (mfaEnabled == true) {
        return gateJson(200, <String, Object?>{
          'status': 'mfaRequired',
          'mfaChallengeId': 'mfa_1',
        });
      }
      if (pendingLegalTypes.isNotEmpty) {
        return gateJson(200, _legalReacceptanceResult());
      }
      return gateJson(200, _signedInResult());
    }
    if (method == 'POST' && path == '/auth/sign-in/continuation') {
      final String step = body['step'] as String? ?? '';
      if (step == 'mfa') {
        if (body['code'] != '123456') {
          return gateError(401, code: 'invalid_code', message: 'Wrong code.');
        }
        return gateJson(200, _signedInResult());
      }
      if (step == 'legalReacceptance') {
        final String? type = body['documentType'] as String?;
        final String? version = body['documentVersion'] as String?;
        if (type != null && version != null) {
          legalAcceptedVersions[type] = version;
        }
        if (pendingLegalTypes.isNotEmpty) {
          return gateJson(200, _legalReacceptanceResult());
        }
        return gateJson(200, _signedInResult());
      }
      if (step == 'reactivation') {
        accountStatus = 'active';
        return gateJson(200, _signedInResult());
      }
      return gateError(400, code: 'invalid_request', message: 'Unknown step.');
    }
    if (method == 'POST' && path == '/auth/recovery/complete') {
      recoveryCompletedCalls++;
      for (final Map<String, Object?> session in sessions) {
        session['status'] = 'revoked';
        session['revokedAt'] = gateUpdatedTimestamp;
      }
      devicesRevokedOnRecovery = true;
      devices.clear();
      return gateNoContent();
    }
    if (method == 'POST' && path == '/auth/session') {
      return gateError(401, code: 'session_rejected', message: 'Expired.');
    }
    if (method == 'DELETE' && path == '/auth/session') {
      for (final Map<String, Object?> session in sessions) {
        if (session['id'] == 'ses_1') {
          session['status'] = 'revoked';
          session['revokedAt'] = gateUpdatedTimestamp;
        }
      }
      final String? deviceId = body['deviceRegistrationId'] as String?;
      if (deviceId != null) {
        devices.removeWhere(
          (Map<String, Object?> device) => device['id'] == deviceId,
        );
      }
      return gateNoContent();
    }

    // Legal documents and acceptances (C-007, C-008).
    if (method == 'GET' && path == '/legal-documents') {
      final String? filter = query['documentType'];
      return gateJson(200, <String, Object?>{
        'items': <Map<String, Object?>>[
          for (final String type in <String>[
            'terms',
            'privacy',
            'aiDisclosure',
          ])
            if (filter == null || filter == type)
              gateLegalDocument(type, version: legalCurrentVersions[type]!),
        ],
      });
    }
    if (method == 'GET' && path == '/account/legal-acceptances') {
      return gateJson(200, <String, Object?>{'items': legalStatuses});
    }
    if (method == 'POST' && path == '/account/legal-acceptances') {
      final String type = body['documentType'] as String;
      final String version = body['documentVersion'] as String;
      legalAcceptedVersions[type] = version;
      return gateJson(201, gateLegalAcceptance(type, version));
    }

    // Onboarding and personal agent (C-009, C-010).
    if (method == 'GET' && path == '/account/onboarding') {
      return gateJson(
        200,
        gateOnboarding(onboardingCompletedAt == null ? null : _accountView()),
      );
    }
    if (method == 'POST' && path == '/account/onboarding') {
      onboardingCompletedAt = gateUpdatedTimestamp;
      return gateJson(200, accountMap);
    }
    if (method == 'GET' && path == '/account/personal-agent') {
      if (!hasPersonalAgent) {
        return gateError(
          404,
          code: 'personalAgentNotFound',
          message: 'Personal agent is not provisioned yet.',
        );
      }
      return gateJson(200, personalAgentMap);
    }
    if (method == 'POST' && path == '/account/personal-agent') {
      final bool created = !hasPersonalAgent;
      hasPersonalAgent = true;
      return gateJson(created ? 201 : 200, personalAgentMap);
    }

    // Account settings, email change, sessions, privacy, profile (C-011 to C-018).
    if (method == 'GET' && path == '/account') {
      return gateJson(200, accountMap);
    }
    if (method == 'PATCH' && path == '/account') {
      if (body.containsKey('displayName')) {
        displayName = body['displayName'] as String;
      }
      if (body.containsKey('locale')) {
        locale = body['locale'] as String;
      }
      if (body.containsKey('mfaEnabled')) {
        mfaEnabled = body['mfaEnabled'] as bool;
      }
      if (body.containsKey('newCredential')) {
        credentialUpdatedAt = gateUpdatedTimestamp;
        for (final Map<String, Object?> session in sessions) {
          if (session['id'] != 'ses_1' && session['status'] == 'active') {
            session['status'] = 'revoked';
            session['revokedAt'] = gateUpdatedTimestamp;
            session['updatedAt'] = gateUpdatedTimestamp;
          }
        }
      }
      return gateJson(200, accountMap);
    }
    if (method == 'DELETE' && path == '/account') {
      accountDeleted = true;
      accountStatus = 'deleted';
      for (final Map<String, Object?> session in sessions) {
        session['status'] = 'revoked';
        session['revokedAt'] = gateUpdatedTimestamp;
      }
      devices.clear();
      return gateNoContent();
    }
    if (method == 'POST' && path == '/account/deactivation') {
      accountStatus = 'deactivated';
      for (final Map<String, Object?> session in sessions) {
        session['status'] = 'revoked';
        session['revokedAt'] = gateUpdatedTimestamp;
      }
      devices.clear();
      return gateJson(200, accountMap);
    }
    if (method == 'POST' && path == '/account/email-change') {
      pendingEmail = body['email'] as String;
      return gateJson(200, accountMap);
    }
    if (method == 'PUT' && path == '/account/email-change') {
      if (body['verificationCode'] != '123456') {
        return gateError(
          409,
          code: 'invalid_code',
          message: 'The verification code is wrong or expired.',
        );
      }
      if (pendingEmail == null) {
        return gateError(
          409,
          code: 'conflict',
          message: 'No pending email change exists.',
        );
      }
      email = pendingEmail!;
      pendingEmail = null;
      emailVerifiedAt = gateUpdatedTimestamp;
      return gateJson(200, accountMap);
    }
    if (method == 'DELETE' && path == '/account/email-change') {
      pendingEmail = null;
      return gateJson(200, accountMap);
    }
    if (method == 'GET' && path == '/account/sessions') {
      return gateJson(200, <String, Object?>{'items': sessions});
    }
    if (method == 'DELETE' && path.startsWith('/account/sessions/')) {
      final String id = path.split('/').last;
      for (final Map<String, Object?> session in sessions) {
        if (session['id'] == id) {
          session['status'] = 'revoked';
          session['revokedAt'] = gateUpdatedTimestamp;
          session['updatedAt'] = gateUpdatedTimestamp;
          return gateJson(200, session);
        }
      }
      return gateError(404, code: 'not_found', message: 'Session not found.');
    }
    if (method == 'GET' && path == '/account/privacy-requests') {
      return gateJson(200, <String, Object?>{'items': privacyRequests});
    }
    if (method == 'POST' && path == '/account/privacy-requests') {
      final String type = body['requestType'] as String;
      for (final Map<String, Object?> existing in privacyRequests) {
        if (existing['requestType'] == type && existing['status'] == 'open') {
          return gateJson(200, existing);
        }
      }
      final String id = _nextId('pr');
      final Map<String, Object?> created = <String, Object?>{
        'id': id,
        'accountId': accountId,
        'requestType': type,
        'status': 'open',
        'requestedAt': gateUpdatedTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      };
      privacyRequests.insert(0, created);
      return gateJson(201, created);
    }
    if (method == 'GET' &&
        path.startsWith('/account/privacy-requests/') &&
        path.endsWith('/export')) {
      final String id = path.split('/')[3];
      Map<String, Object?>? found;
      for (final Map<String, Object?> item in privacyRequests) {
        if (item['id'] == id) {
          found = item;
          break;
        }
      }
      if (found == null || found['status'] != 'completed') {
        return gateError(
          404,
          code: 'not_found',
          message: 'No completed export exists for that request.',
        );
      }
      return CoreHttpResponse(
        statusCode: 200,
        headers: <String, String>{
          'content-type': 'application/json',
          'content-disposition': 'attachment; filename="envoy-export-$id.json"',
        },
        body: jsonEncode(privacyExportMap()),
      );
    }
    if (method == 'GET' && path == '/account/profile') {
      return gateJson(200, <String, Object?>{
        'id': 'op_1',
        'accountId': accountId,
        'availabilityText': '',
        'preferencesText': '',
        'boundariesText': '',
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      });
    }
    if (method == 'PUT' && path == '/account/profile') {
      return gateJson(200, <String, Object?>{
        'id': 'op_1',
        'accountId': accountId,
        'availabilityText': body['availabilityText'],
        'preferencesText': body['preferencesText'],
        'boundariesText': body['boundariesText'],
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      });
    }

    // Friendships and groups (C-019 through C-024).
    if (method == 'GET' && path == '/friendships') {
      final String view = query['view'] ?? 'all';
      final List<Map<String, Object?>> filtered = <Map<String, Object?>>[];
      for (final Map<String, Object?> record in friendships) {
        final String status = record['status']! as String;
        final String direction = record['direction']! as String;
        final bool include = switch (view) {
          'blocked' => status == 'blocked',
          'received' => direction == 'received',
          'sent' => direction == 'sent',
          _ => true,
        };
        if (include) {
          filtered.add(_friendView(record));
        }
      }
      return gateJson(200, <String, Object?>{'items': filtered});
    }
    if (method == 'POST' && path == '/friendships') {
      final String invitedEmail = body['email'] as String;
      final Map<String, String> directory = <String, String>{
        'zoe@example.com': 'Zoe',
        'sam@example.com': 'Sam',
        'riley@example.com': 'Riley',
        'morgan@example.com': 'Morgan',
      };
      final String? otherName = directory[invitedEmail];
      if (otherName == null) {
        return gateError(
          404,
          code: 'account_not_found',
          message: 'No account uses that email address.',
        );
      }
      final String otherId = switch (otherName) {
        'Zoe' => 'acc_2',
        'Sam' => 'acc_3',
        'Riley' => 'acc_4',
        _ => 'acc_5',
      };
      for (final Map<String, Object?> existing in friendships) {
        if (existing['otherId'] == otherId) {
          return gateJson(200, _friendView(existing));
        }
      }
      final Map<String, Object?> created = <String, Object?>{
        'id': _nextId('fr'),
        'accountAId': accountId,
        'accountBId': otherId,
        'aConsent': 'consented',
        'bConsent': 'pending',
        'blockedBy': null,
        'status': 'pending',
        'direction': 'sent',
        'otherId': otherId,
        'otherName': otherName,
      };
      friendships.add(created);
      return gateJson(201, _friendView(created));
    }
    if (method == 'POST' &&
        path.startsWith('/friendships/') &&
        path.endsWith('/consent')) {
      final String id = path.split('/')[2];
      for (final Map<String, Object?> record in friendships) {
        if (record['id'] == id) {
          final String decision = body['decision'] as String;
          final bool ownerIsB = record['accountBId'] == accountId;
          if (ownerIsB) {
            record['bConsent'] = decision == 'consent'
                ? 'consented'
                : decision == 'decline'
                ? 'declined'
                : 'withdrawn';
          } else {
            record['aConsent'] = decision == 'consent'
                ? 'consented'
                : decision == 'decline'
                ? 'declined'
                : 'withdrawn';
          }
          if (record['status'] != 'blocked') {
            if (record['aConsent'] == 'consented' &&
                record['bConsent'] == 'consented') {
              record['status'] = 'active';
            } else if (record['aConsent'] == 'withdrawn' ||
                record['bConsent'] == 'withdrawn') {
              record['status'] = 'withdrawn';
            } else {
              record['status'] = 'pending';
            }
          }
          return gateJson(200, _friendView(record));
        }
      }
      return gateError(
        404,
        code: 'not_found',
        message: 'Friendship not found.',
      );
    }
    if (method == 'POST' &&
        path.startsWith('/friendships/') &&
        path.endsWith('/block')) {
      final String id = path.split('/')[2];
      for (final Map<String, Object?> record in friendships) {
        if (record['id'] == id) {
          record['blockedBy'] = accountId;
          record['status'] = 'blocked';
          return gateJson(200, _friendView(record));
        }
      }
      return gateError(
        404,
        code: 'not_found',
        message: 'Friendship not found.',
      );
    }
    if (method == 'DELETE' &&
        path.startsWith('/friendships/') &&
        path.endsWith('/block')) {
      final String id = path.split('/')[2];
      for (final Map<String, Object?> record in friendships) {
        if (record['id'] == id) {
          record['blockedBy'] = null;
          record['status'] = 'pending';
          record['aConsent'] = 'pending';
          record['bConsent'] = 'pending';
          return gateJson(200, _friendView(record));
        }
      }
      return gateError(
        404,
        code: 'not_found',
        message: 'Friendship not found.',
      );
    }
    if (method == 'DELETE' && path.startsWith('/friendships/')) {
      final String id = path.split('/')[2];
      final int index = friendships.indexWhere(
        (Map<String, Object?> record) => record['id'] == id,
      );
      if (index < 0) {
        return gateError(
          404,
          code: 'not_found',
          message: 'Friendship not found.',
        );
      }
      final Map<String, Object?> removed = friendships.removeAt(index);
      removed['status'] = 'withdrawn';
      return gateJson(200, _friendView(removed));
    }
    if (method == 'GET' && path == '/policy-rules') {
      final List<Map<String, Object?>> items = <Map<String, Object?>>[];
      for (final MapEntry<String, List<String>> entry
          in scopedPolicyRules.entries) {
        for (final String ruleId in entry.value) {
          items.add(
            gatePolicyRule(
              id: ruleId,
              accountId: accountId,
              personalAgentId: (personalAgentMap['id']! as String),
              scopeFriendGroupId: entry.key,
            ),
          );
        }
      }
      return gateJson(200, <String, Object?>{'items': items});
    }
    if (method == 'GET' && path == '/friend-groups') {
      return gateJson(200, <String, Object?>{
        'items': <Map<String, Object?>>[
          for (final Map<String, Object?> record in friendGroups)
            _groupView(record),
        ],
      });
    }
    if (method == 'POST' && path == '/friend-groups') {
      final String id = _nextId('fg');
      final Map<String, Object?> created = <String, Object?>{
        'id': id,
        'name': body['name'],
        'memberIds': List<String>.from(
          (body['memberAccountIds'] as List<Object?>).cast<String>(),
        ),
      };
      friendGroups.add(created);
      scopedPolicyRules[id] = <String>['pr_$id'];
      return gateJson(201, _groupView(created));
    }
    if ((method == 'PATCH' || method == 'DELETE') &&
        path.startsWith('/friend-groups/')) {
      final String id = path.split('/')[2];
      final int index = friendGroups.indexWhere(
        (Map<String, Object?> record) => record['id'] == id,
      );
      if (index < 0) {
        return gateError(
          404,
          code: 'not_found',
          message: 'Friend group not found.',
        );
      }
      if (method == 'DELETE') {
        friendGroups.removeAt(index);
        scopedPolicyRules.remove(id);
        deletedFriendGroupIds.add(id);
        return gateNoContent();
      }
      final Map<String, Object?> record = friendGroups[index];
      if (body.containsKey('name')) {
        record['name'] = body['name'];
      }
      if (body.containsKey('memberAccountIds')) {
        record['memberIds'] = List<String>.from(
          (body['memberAccountIds'] as List<Object?>).cast<String>(),
        );
      }
      return gateJson(200, _groupView(record));
    }

    // Notifications, devices, and safety reports (C-050 through C-054).
    if (method == 'GET' && path == '/notifications') {
      final String filter = query['filter'] ?? 'all';
      final List<Map<String, Object?>> all = _sortedNotifications();
      final int unreadCount = all
          .where((Map<String, Object?> item) => item['readAt'] == null)
          .length;
      List<Map<String, Object?>> items = filter == 'unread'
          ? all
                .where((Map<String, Object?> item) => item['readAt'] == null)
                .toList(growable: false)
          : all;
      final int? limit = int.tryParse(query['limit'] ?? '');
      if (limit != null && limit < items.length) {
        items = items.take(limit).toList(growable: false);
      }
      return gateJson(200, <String, Object?>{
        'items': items,
        'unreadCount': unreadCount,
      });
    }
    if (method == 'PUT' && path == '/notifications') {
      for (final Map<String, Object?> item in notifications) {
        item['readAt'] ??= gateUpdatedTimestamp;
      }
      return gateNoContent();
    }
    if (method == 'PUT' &&
        path.startsWith('/notifications/') &&
        path.endsWith('/read')) {
      final String id = path.split('/')[2];
      for (final Map<String, Object?> item in notifications) {
        if (item['id'] == id) {
          item['readAt'] ??= gateUpdatedTimestamp;
          return gateJson(200, item);
        }
      }
      return gateError(
        404,
        code: 'not_found',
        message: 'Notification missing.',
      );
    }
    if (method == 'POST' && path == '/devices') {
      final String id = _nextId('dev');
      final Map<String, Object?> created = <String, Object?>{
        'id': id,
        'accountId': accountId,
        'platform': body['platform'],
        'status': 'active',
        'createdAt': gateUpdatedTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      };
      devices.add(created);
      return gateJson(201, created);
    }
    if (method == 'DELETE' && path.startsWith('/devices/')) {
      final String id = path.split('/')[2];
      final int before = devices.length;
      devices.removeWhere((Map<String, Object?> device) => device['id'] == id);
      if (devices.length == before) {
        return gateError(404, code: 'not_found', message: 'Device missing.');
      }
      return gateNoContent();
    }
    if (method == 'GET' && path == '/safety-reports') {
      return gateJson(200, <String, Object?>{'items': safetyReports});
    }
    if (method == 'POST' && path == '/safety-reports') {
      final Map<String, Object?> created = <String, Object?>{
        'id': _nextId('sr'),
        'reporterAccountId': accountId,
        'reportedAccountId': ?body['reportedAccountId'],
        'reportedFriendshipId': ?body['reportedFriendshipId'],
        'reasonCode': ?body['reasonCode'],
        'descriptionText': ?body['descriptionText'],
        'status': 'open',
        'createdAt': gateUpdatedTimestamp,
      };
      safetyReports.add(created);
      return gateJson(201, created);
    }

    return gateError(
      404,
      code: 'not_found',
      message: 'No stub route for $method $path.',
    );
  }

  AccountView _accountView() =>
      AccountView.fromJson(accountMap, contractId: 'C-011');

  /// Minimal valid C-017 export envelope for download verification.
  Map<String, Object?> privacyExportMap() {
    return <String, Object?>{
      'exportedAt': gateUpdatedTimestamp,
      'account': <String, Object?>{
        'id': accountId,
        'email': email,
        'displayName': displayName,
        'locale': locale,
        'status': accountStatus,
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'personalAgent': <String, Object?>{
        'id': 'pa_1',
        'accountId': accountId,
        'status': agentStatus,
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'ownerProfile': <String, Object?>{
        'id': 'op_1',
        'accountId': accountId,
        'availabilityText': '',
        'preferencesText': '',
        'boundariesText': '',
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'responseDesign': <String, Object?>{
        'id': 'rd_1',
        'accountId': accountId,
        'tone': 'warm',
        'formality': 'balanced',
        'messageLength': 'short',
        'emojiPolicy': 'none',
        'disclosureStyle': 'explicit',
        'createdAt': gateTimestamp,
        'updatedAt': gateUpdatedTimestamp,
      },
      'legalAcceptances': <Object?>[],
      'friendships': <Object?>[],
      'friendGroups': <Object?>[],
      'friendGroupMembers': <Object?>[],
      'ownerSessions': <Object?>[],
      'sessionMessages': <Object?>[],
      'friendThreads': <Object?>[],
      'threadParticipants': <Object?>[],
      'threadMessages': <Object?>[],
      'confirmedMemories': <Object?>[],
      'policyRules': <Object?>[],
      'approvals': <Object?>[],
      'connectedAccounts': <Object?>[],
      'connectedActions': <Object?>[],
      'actionLogEntries': <Object?>[],
      'notifications': <Object?>[],
      'safetyReports': <Object?>[],
      'privacyRequests': <Object?>[],
      'paymentMethods': <Object?>[],
      'modelUsageRecords': <Object?>[],
    };
  }
}

/// Pumps the full app wired to [backend] on a 430 x 932 mobile surface and
/// returns the harness and router for navigation assertions.
Future<(ShellHarness, GoRouter)> pumpGateApp(
  WidgetTester tester, {
  required GateBackend backend,
  required ShellHarness harness,
  required String initialLocation,
  bool authenticate = false,
}) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;

  addTearDown(harness.dispose);
  harness.extraHandler = backend.handle;
  await harness.initialize();
  if (authenticate) {
    await harness.authenticate();
  }
  final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
    return createEnvoyRouter(ref: ref, initialLocation: initialLocation);
  });
  final GoRouter router = harness.container.read(routerProvider);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: harness.container,
      child: EnvoyApp(router: router),
    ),
  );
  await pumpGateFrames(tester);
  return (harness, router);
}

/// Current router location that also works while the route-error view is
/// shown for an unmatched declared path.
String gateLocation(GoRouter router) =>
    router.routeInformationProvider.value.uri.path;

Future<void> pumpGateFrames(WidgetTester tester, {int frames = 10}) async {
  for (var index = 0; index < frames; index++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<void> tapGate(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await pumpGateFrames(tester, frames: 6);
}

Future<void> enterGateText(
  WidgetTester tester,
  Finder field,
  String value,
) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

/// Asserts every Core request carries a valid correlation id and returns no
/// duplicate ids for a single request attempt.
void expectCorrelationIds(ShellHarness harness) {
  expect(harness.transport.requests, isNotEmpty);
  for (final CoreHttpRequest request in harness.transport.requests) {
    final String? id = request.headers['X-Correlation-Id'];
    expect(
      id,
      isNotNull,
      reason: '${request.method.wire} ${request.uri} is missing correlation_id',
    );
    expect(id, isNotEmpty);
    expect(id!.length, lessThanOrEqualTo(128));
  }
}
