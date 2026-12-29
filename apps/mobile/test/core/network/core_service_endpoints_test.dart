import 'package:envoy/core/contracts/contracts.dart';
import 'package:envoy/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_core_transport.dart';

typedef _Invoke = Future<void> Function(CoreServiceClient client);

typedef _EndpointCase = ({
  String label,
  CoreHttpMethod method,
  String path,
  Map<String, String> query,
  bool authenticated,
  int status,
  Object? body,
  Map<String, String> headers,
  _Invoke invoke,
});

Map<String, Object?> _signedIn() => <String, Object?>{
  'status': 'signedIn',
  'accessToken': 'access-1',
  'refreshToken': 'refresh-1',
  'expiresAt': '2026-12-30T09:00:00.000Z',
  'session': sessionJson(),
  'account': accountJson(),
};

Map<String, Object?> _ownerProfile() => <String, Object?>{
  'id': 'op_1',
  'accountId': 'acc_1',
  'availabilityText': '',
  'preferencesText': '',
  'boundariesText': '',
  'createdAt': '2026-12-29T09:00:00.000Z',
  'updatedAt': '2026-12-29T09:00:00.000Z',
};

Map<String, Object?> _privacyRequest() => <String, Object?>{
  'id': 'pr_1',
  'accountId': 'acc_1',
  'requestType': 'export',
  'status': 'open',
  'requestedAt': '2026-12-29T09:00:00.000Z',
  'updatedAt': '2026-12-29T09:00:00.000Z',
};

Map<String, Object?> _friendGroupView() => <String, Object?>{
  'friendGroup': <String, Object?>{
    'id': 'fg_1',
    'ownerAccountId': 'acc_1',
    'name': 'Weekend crew',
    'createdAt': '2026-12-29T09:00:00.000Z',
    'updatedAt': '2026-12-29T09:00:00.000Z',
  },
  'members': <Object?>[],
};

Map<String, Object?> _deviceView() => <String, Object?>{
  'id': 'dev_1',
  'accountId': 'acc_1',
  'platform': 'ios',
  'status': 'active',
  'createdAt': '2026-12-29T09:00:00.000Z',
  'updatedAt': '2026-12-29T09:00:00.000Z',
};

Map<String, Object?> _exportJson() => <String, Object?>{
  'exportedAt': '2026-12-29T09:00:00.000Z',
  'account': <String, Object?>{},
  'personalAgent': <String, Object?>{},
  'ownerProfile': <String, Object?>{},
  'responseDesign': <String, Object?>{},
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

const AccountSignUpRequest _signUpRequest = AccountSignUpRequest(
  identityAssertion: 'assertion',
  displayName: 'Maya',
  locale: 'en-US',
  ageConfirmed: true,
  legalAcceptances: <LegalAcceptanceSubmission>[
    LegalAcceptanceSubmission(
      documentType: LegalDocumentType.terms,
      documentVersion: '1.0',
    ),
    LegalAcceptanceSubmission(
      documentType: LegalDocumentType.privacy,
      documentVersion: '1.0',
    ),
    LegalAcceptanceSubmission(
      documentType: LegalDocumentType.aiDisclosure,
      documentVersion: '1.0',
    ),
  ],
  deviceLabel: 'Maya iPhone',
  platform: Platform.ios,
);

const Map<String, String> _noHeaders = <String, String>{};

final List<_EndpointCase> _cases = <_EndpointCase>[
  (
    label: 'C-002 createAccount',
    method: CoreHttpMethod.post,
    path: '/v1/auth/sign-up',
    query: <String, String>{},
    authenticated: false,
    status: 201,
    body: signUpResultJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.createAccount(_signUpRequest);
    },
  ),
  (
    label: 'C-003 signIn',
    method: CoreHttpMethod.post,
    path: '/v1/auth/sign-in',
    query: <String, String>{},
    authenticated: false,
    status: 200,
    body: _signedIn(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.signIn(
        const SignInRequest(
          identityAssertion: 'assertion',
          deviceLabel: 'Maya iPhone',
          platform: Platform.ios,
        ),
      );
    },
  ),
  (
    label: 'C-004 continueSignIn',
    method: CoreHttpMethod.post,
    path: '/v1/auth/sign-in/continuation',
    query: <String, String>{},
    authenticated: false,
    status: 200,
    body: _signedIn(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.continueSignIn(
        const MfaSignInContinuation(mfaChallengeId: 'mfa_1', code: '123456'),
      );
    },
  ),
  (
    label: 'C-005 completeAccountRecovery',
    method: CoreHttpMethod.post,
    path: '/v1/auth/recovery/complete',
    query: <String, String>{},
    authenticated: false,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.completeAccountRecovery(
        const AccountRecoveryRequest(identityAssertion: 'assertion'),
      );
    },
  ),
  (
    label: 'C-006 rotateSession',
    method: CoreHttpMethod.post,
    path: '/v1/auth/session',
    query: <String, String>{},
    authenticated: false,
    status: 200,
    body: <String, Object?>{
      'accessToken': 'access-2',
      'refreshToken': 'refresh-2',
      'expiresAt': '2026-12-30T09:00:00.000Z',
      'session': sessionJson(),
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.rotateSession();
    },
  ),
  (
    label: 'C-006 signOut',
    method: CoreHttpMethod.delete,
    path: '/v1/auth/session',
    query: <String, String>{},
    authenticated: true,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.signOut();
    },
  ),
  (
    label: 'C-007 listLegalDocuments',
    method: CoreHttpMethod.get,
    path: '/v1/legal-documents',
    query: <String, String>{'documentType': 'terms'},
    authenticated: false,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[legalDocumentJson()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listLegalDocuments(documentType: LegalDocumentType.terms);
    },
  ),
  (
    label: 'C-008 listLegalAcceptances',
    method: CoreHttpMethod.get,
    path: '/v1/account/legal-acceptances',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[
        <String, Object?>{
          'currentDocument': legalDocumentJson(),
          'requiresAcceptance': false,
        },
      ],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listLegalAcceptances();
    },
  ),
  (
    label: 'C-008 acceptLegalDocument',
    method: CoreHttpMethod.post,
    path: '/v1/account/legal-acceptances',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: legalAcceptanceJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.acceptLegalDocument(
        const AcceptLegalDocumentRequest(
          documentType: LegalDocumentType.terms,
          documentVersion: '1.0',
        ),
      );
    },
  ),
  (
    label: 'C-009 getOnboardingState',
    method: CoreHttpMethod.get,
    path: '/v1/account/onboarding',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: <String, Object?>{'steps': <Object?>[]},
    headers: _noHeaders,
    invoke: (client) async {
      await client.getOnboardingState();
    },
  ),
  (
    label: 'C-009 completeOnboarding',
    method: CoreHttpMethod.post,
    path: '/v1/account/onboarding',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.completeOnboarding();
    },
  ),
  (
    label: 'C-010 getPersonalAgent',
    method: CoreHttpMethod.get,
    path: '/v1/account/personal-agent',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: personalAgentJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.getPersonalAgent();
    },
  ),
  (
    label: 'C-010 provisionPersonalAgent',
    method: CoreHttpMethod.post,
    path: '/v1/account/personal-agent',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: personalAgentJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.provisionPersonalAgent();
    },
  ),
  (
    label: 'C-011 getAccount',
    method: CoreHttpMethod.get,
    path: '/v1/account',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.getAccount();
    },
  ),
  (
    label: 'C-011 updateAccount',
    method: CoreHttpMethod.patch,
    path: '/v1/account',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(displayName: 'Maya K'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.updateAccount(
        const AccountSettingsUpdate(displayName: 'Maya K'),
      );
    },
  ),
  (
    label: 'C-011 deleteAccount',
    method: CoreHttpMethod.delete,
    path: '/v1/account',
    query: <String, String>{},
    authenticated: true,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.deleteAccount();
    },
  ),
  (
    label: 'C-012 deactivateAccount',
    method: CoreHttpMethod.post,
    path: '/v1/account/deactivation',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(status: 'deactivated'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.deactivateAccount();
    },
  ),
  (
    label: 'C-013 startOrResendEmailChange',
    method: CoreHttpMethod.post,
    path: '/v1/account/email-change',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(pendingEmail: 'new@example.com'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.startOrResendEmailChange(
        const EmailChangeRequest(email: 'new@example.com'),
      );
    },
  ),
  (
    label: 'C-013 verifyEmailChange',
    method: CoreHttpMethod.put,
    path: '/v1/account/email-change',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(email: 'new@example.com'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.verifyEmailChange(
        const VerifyEmailChangeRequest(verificationCode: '123456'),
      );
    },
  ),
  (
    label: 'C-013 cancelEmailChange',
    method: CoreHttpMethod.delete,
    path: '/v1/account/email-change',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: accountJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.cancelEmailChange();
    },
  ),
  (
    label: 'C-014 listAccountSessions',
    method: CoreHttpMethod.get,
    path: '/v1/account/sessions',
    query: <String, String>{'status': 'active'},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[sessionJson()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listAccountSessions(status: AccountSessionStatus.active);
    },
  ),
  (
    label: 'C-015 revokeAccountSession',
    method: CoreHttpMethod.delete,
    path: '/v1/account/sessions/ses_1',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: sessionJson(status: 'revoked'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.revokeAccountSession('ses_1');
    },
  ),
  (
    label: 'C-016 listPrivacyRequests',
    method: CoreHttpMethod.get,
    path: '/v1/account/privacy-requests',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[_privacyRequest()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listPrivacyRequests();
    },
  ),
  (
    label: 'C-016 createPrivacyRequest',
    method: CoreHttpMethod.post,
    path: '/v1/account/privacy-requests',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: _privacyRequest(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.createPrivacyRequest(PrivacyRequestType.export);
    },
  ),
  (
    label: 'C-017 downloadPrivacyExport',
    method: CoreHttpMethod.get,
    path: '/v1/account/privacy-requests/pr_1/export',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: _exportJson(),
    headers: <String, String>{
      'content-disposition': 'attachment; filename="envoy-export-pr_1.json"',
    },
    invoke: (client) async {
      await client.downloadPrivacyExport('pr_1');
    },
  ),
  (
    label: 'C-018 getOwnerProfile',
    method: CoreHttpMethod.get,
    path: '/v1/account/profile',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: _ownerProfile(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.getOwnerProfile();
    },
  ),
  (
    label: 'C-018 updateOwnerProfile',
    method: CoreHttpMethod.put,
    path: '/v1/account/profile',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: _ownerProfile(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.updateOwnerProfile(
        const OwnerProfileUpdate(
          availabilityText: '',
          preferencesText: '',
          boundariesText: '',
        ),
      );
    },
  ),
  (
    label: 'C-019 listFriendships',
    method: CoreHttpMethod.get,
    path: '/v1/friendships',
    query: <String, String>{'view': 'blocked'},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[friendshipViewJson()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listFriendships(view: FriendshipViewFilter.blocked);
    },
  ),
  (
    label: 'C-019 inviteFriend',
    method: CoreHttpMethod.post,
    path: '/v1/friendships',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: friendshipViewJson(status: 'pending'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.inviteFriend(
        const FriendInviteRequest(email: 'sam@example.com'),
      );
    },
  ),
  (
    label: 'C-020 respondToFriendshipConsent',
    method: CoreHttpMethod.post,
    path: '/v1/friendships/fr_1/consent',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: friendshipViewJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.respondToFriendshipConsent(
        'fr_1',
        const FriendshipConsentRequest(
          decision: FriendshipConsentDecision.consent,
        ),
      );
    },
  ),
  (
    label: 'C-021 cancelOrRemoveFriendship',
    method: CoreHttpMethod.delete,
    path: '/v1/friendships/fr_1',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: friendshipViewJson(status: 'withdrawn'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.cancelOrRemoveFriendship('fr_1');
    },
  ),
  (
    label: 'C-022 blockFriendship',
    method: CoreHttpMethod.post,
    path: '/v1/friendships/fr_1/block',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: friendshipViewJson(status: 'blocked'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.blockFriendship('fr_1');
    },
  ),
  (
    label: 'C-022 unblockFriendship',
    method: CoreHttpMethod.delete,
    path: '/v1/friendships/fr_1/block',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: friendshipViewJson(status: 'pending'),
    headers: _noHeaders,
    invoke: (client) async {
      await client.unblockFriendship('fr_1');
    },
  ),
  (
    label: 'C-023 listFriendGroups',
    method: CoreHttpMethod.get,
    path: '/v1/friend-groups',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[_friendGroupView()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listFriendGroups();
    },
  ),
  (
    label: 'C-023 createFriendGroup',
    method: CoreHttpMethod.post,
    path: '/v1/friend-groups',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: _friendGroupView(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.createFriendGroup(
        const FriendGroupCreateRequest(
          name: 'Weekend crew',
          memberAccountIds: <String>['acc_2'],
        ),
      );
    },
  ),
  (
    label: 'C-024 updateFriendGroup',
    method: CoreHttpMethod.patch,
    path: '/v1/friend-groups/fg_1',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: _friendGroupView(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.updateFriendGroup(
        'fg_1',
        const FriendGroupUpdateRequest(name: 'Crew'),
      );
    },
  ),
  (
    label: 'C-024 deleteFriendGroup',
    method: CoreHttpMethod.delete,
    path: '/v1/friend-groups/fg_1',
    query: <String, String>{},
    authenticated: true,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.deleteFriendGroup('fg_1');
    },
  ),
  (
    label: 'C-050 listNotifications',
    method: CoreHttpMethod.get,
    path: '/v1/notifications',
    query: <String, String>{
      'filter': 'unread',
      'cursor': 'cursor-1',
      'limit': '20',
    },
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[notificationJson()],
      'unreadCount': 1,
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listNotifications(
        filter: NotificationFilter.unread,
        cursor: 'cursor-1',
        limit: 20,
      );
    },
  ),
  (
    label: 'C-050 markAllNotificationsRead',
    method: CoreHttpMethod.put,
    path: '/v1/notifications',
    query: <String, String>{},
    authenticated: true,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.markAllNotificationsRead();
    },
  ),
  (
    label: 'C-051 markNotificationRead',
    method: CoreHttpMethod.put,
    path: '/v1/notifications/n_1/read',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: notificationJson(read: true),
    headers: _noHeaders,
    invoke: (client) async {
      await client.markNotificationRead('n_1');
    },
  ),
  (
    label: 'C-052 registerDevice',
    method: CoreHttpMethod.post,
    path: '/v1/devices',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: _deviceView(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.registerDevice(
        const DeviceRegistrationRequest(
          platform: Platform.ios,
          pushToken: 'fcm-token-1',
        ),
      );
    },
  ),
  (
    label: 'C-053 revokeDevice',
    method: CoreHttpMethod.delete,
    path: '/v1/devices/dev_1',
    query: <String, String>{},
    authenticated: true,
    status: 204,
    body: null,
    headers: _noHeaders,
    invoke: (client) async {
      await client.revokeDevice('dev_1');
    },
  ),
  (
    label: 'C-054 listSafetyReports',
    method: CoreHttpMethod.get,
    path: '/v1/safety-reports',
    query: <String, String>{},
    authenticated: true,
    status: 200,
    body: <String, Object?>{
      'items': <Object?>[safetyReportJson()],
    },
    headers: _noHeaders,
    invoke: (client) async {
      await client.listSafetyReports();
    },
  ),
  (
    label: 'C-054 createSafetyReport',
    method: CoreHttpMethod.post,
    path: '/v1/safety-reports',
    query: <String, String>{},
    authenticated: true,
    status: 201,
    body: safetyReportJson(),
    headers: _noHeaders,
    invoke: (client) async {
      await client.createSafetyReport(
        const SafetyReportRequest(
          reportedAccountId: 'acc_2',
          reasonCode: SafetyReportReason.spam,
        ),
      );
    },
  ),
];

CoreServiceClient _client(
  FakeCoreTransport transport,
  CoreSessionManager sessions,
) {
  return CoreServiceClient(
    baseUri: Uri.parse('https://api.test/v1'),
    transport: transport,
    sessionManager: sessions,
    correlationIdGenerator: () => 'corr-endpoint',
  );
}

void main() {
  for (final _EndpointCase item in _cases) {
    test('${item.label}: ${item.method.wire} ${item.path}', () async {
      final FakeCoreTransport transport = FakeCoreTransport();
      final CoreSessionManager sessions = CoreSessionManager(
        initialSession: CoreSession(
          accessToken: 'access-1',
          refreshToken: 'refresh-1',
          expiresAt: DateTime.utc(2027),
        ),
      );
      addTearDown(sessions.dispose);
      final CoreServiceClient client = _client(transport, sessions);
      transport.enqueueJson(
        item.status,
        body: item.body,
        headers: item.headers,
      );

      await item.invoke(client);

      final CoreHttpRequest request = transport.requests.single;
      expect(request.method, item.method);
      expect(request.uri.path, item.path);
      expect(request.uri.queryParameters, item.query);
      expect(request.headers['X-Correlation-Id'], 'corr-endpoint');
      if (item.authenticated) {
        expect(request.headers['Authorization'], 'Bearer access-1');
      } else {
        expect(request.headers.containsKey('Authorization'), isFalse);
      }
      await client.close();
    });
  }
}
