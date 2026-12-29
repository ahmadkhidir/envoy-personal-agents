/// Wire enums shared by the Phase 1 Core Service contracts
/// (`docs/Envoy/schema.md` entity properties and `.contracts/api/paths/`).
library;

/// Mobile platform of an account session or device registration.
enum Platform {
  ios('ios'),
  android('android');

  const Platform(this.wire);
  final String wire;

  static final Map<String, Platform> byWire = <String, Platform>{
    for (final Platform value in values) value.wire: value,
  };
}

/// Kind of published legal document (`LegalDocument.documentType`).
enum LegalDocumentType {
  terms('terms'),
  privacy('privacy'),
  aiDisclosure('aiDisclosure');

  const LegalDocumentType(this.wire);
  final String wire;

  static final Map<String, LegalDocumentType> byWire =
      <String, LegalDocumentType>{
        for (final LegalDocumentType value in values) value.wire: value,
      };
}

/// Account lifecycle state (`Account.status`).
enum AccountStatus {
  active('active'),
  deactivated('deactivated'),
  deleted('deleted');

  const AccountStatus(this.wire);
  final String wire;

  static final Map<String, AccountStatus> byWire = <String, AccountStatus>{
    for (final AccountStatus value in values) value.wire: value,
  };
}

/// Personal agent acting state (`PersonalAgent.status`).
enum PersonalAgentStatus {
  active('active'),
  paused('paused'),
  suspended('suspended');

  const PersonalAgentStatus(this.wire);
  final String wire;

  static final Map<String, PersonalAgentStatus> byWire =
      <String, PersonalAgentStatus>{
        for (final PersonalAgentStatus value in values) value.wire: value,
      };
}

/// Signed-in session lifecycle state (`AccountSession.status`).
enum AccountSessionStatus {
  active('active'),
  revoked('revoked');

  const AccountSessionStatus(this.wire);
  final String wire;

  static final Map<String, AccountSessionStatus> byWire =
      <String, AccountSessionStatus>{
        for (final AccountSessionStatus value in values) value.wire: value,
      };
}

/// Push registration lifecycle state (`DeviceRegistration.status`).
enum DeviceRegistrationStatus {
  active('active'),
  revoked('revoked');

  const DeviceRegistrationStatus(this.wire);
  final String wire;

  static final Map<String, DeviceRegistrationStatus> byWire =
      <String, DeviceRegistrationStatus>{
        for (final DeviceRegistrationStatus value in values) value.wire: value,
      };
}

/// Privacy request category (`PrivacyRequest.requestType`).
enum PrivacyRequestType {
  access('access'),
  export('export'),
  correction('correction'),
  erasure('erasure');

  const PrivacyRequestType(this.wire);
  final String wire;

  static final Map<String, PrivacyRequestType> byWire =
      <String, PrivacyRequestType>{
        for (final PrivacyRequestType value in values) value.wire: value,
      };
}

/// Privacy request handling state (`PrivacyRequest.status`).
enum PrivacyRequestStatus {
  open('open'),
  inProgress('inProgress'),
  completed('completed'),
  rejected('rejected');

  const PrivacyRequestStatus(this.wire);
  final String wire;

  static final Map<String, PrivacyRequestStatus> byWire =
      <String, PrivacyRequestStatus>{
        for (final PrivacyRequestStatus value in values) value.wire: value,
      };
}

/// Sign-in step outcome returned by C-003 and C-004.
enum SignInStatus {
  signedIn('signedIn'),
  mfaRequired('mfaRequired'),
  legalReacceptanceRequired('legalReacceptanceRequired'),
  reactivationRequired('reactivationRequired');

  const SignInStatus(this.wire);
  final String wire;

  static final Map<String, SignInStatus> byWire = <String, SignInStatus>{
    for (final SignInStatus value in values) value.wire: value,
  };
}

/// Onboarding checklist step key (`OnboardingState.steps[].step`).
enum OnboardingStepKey {
  ownerProfile('ownerProfile'),
  agentControls('agentControls'),
  memory('memory'),
  friendConnections('friendConnections'),
  paymentMethods('paymentMethods');

  const OnboardingStepKey(this.wire);
  final String wire;

  static final Map<String, OnboardingStepKey> byWire =
      <String, OnboardingStepKey>{
        for (final OnboardingStepKey value in values) value.wire: value,
      };
}

/// Per-side consent state (`Friendship.accountAConsentStatus` and
/// `accountBConsentStatus`).
enum ConsentStatus {
  pending('pending'),
  consented('consented'),
  declined('declined'),
  withdrawn('withdrawn');

  const ConsentStatus(this.wire);
  final String wire;

  static final Map<String, ConsentStatus> byWire = <String, ConsentStatus>{
    for (final ConsentStatus value in values) value.wire: value,
  };
}

/// Derived friendship eligibility state (`Friendship.status`).
enum FriendshipStatus {
  pending('pending'),
  active('active'),
  blocked('blocked'),
  withdrawn('withdrawn');

  const FriendshipStatus(this.wire);
  final String wire;

  static final Map<String, FriendshipStatus> byWire =
      <String, FriendshipStatus>{
        for (final FriendshipStatus value in values) value.wire: value,
      };
}

/// Acting owner's side in a `FriendshipView`.
enum FriendshipDirection {
  sent('sent'),
  received('received');

  const FriendshipDirection(this.wire);
  final String wire;

  static final Map<String, FriendshipDirection> byWire =
      <String, FriendshipDirection>{
        for (final FriendshipDirection value in values) value.wire: value,
      };
}

/// List filter for C-019 `GET /friendships?view=`.
enum FriendshipViewFilter {
  all('all'),
  received('received'),
  sent('sent'),
  blocked('blocked');

  const FriendshipViewFilter(this.wire);
  final String wire;
}

/// Consent decision accepted by C-020.
enum FriendshipConsentDecision {
  consent('consent'),
  decline('decline'),
  withdraw('withdraw');

  const FriendshipConsentDecision(this.wire);
  final String wire;
}

/// Notification category (`Notification.kind`).
enum NotificationKind {
  friendInvitation('friendInvitation'),
  joinRequest('joinRequest'),
  negotiationOutcome('negotiationOutcome'),
  approvalRequest('approvalRequest'),
  actionResult('actionResult'),
  safety('safety'),
  system('system');

  const NotificationKind(this.wire);
  final String wire;

  static final Map<String, NotificationKind> byWire =
      <String, NotificationKind>{
        for (final NotificationKind value in values) value.wire: value,
      };
}

/// Unread filter for C-050 `GET /notifications?filter=`.
enum NotificationFilter {
  all('all'),
  unread('unread');

  const NotificationFilter(this.wire);
  final String wire;
}

/// Safety report category (`SafetyReport.reasonCode`).
enum SafetyReportReason {
  impersonation('impersonation'),
  unwantedContact('unwantedContact'),
  harmfulContent('harmfulContent'),
  spam('spam'),
  other('other');

  const SafetyReportReason(this.wire);
  final String wire;

  static final Map<String, SafetyReportReason> byWire =
      <String, SafetyReportReason>{
        for (final SafetyReportReason value in values) value.wire: value,
      };
}

/// Safety report handling state (`SafetyReport.status`).
enum SafetyReportStatus {
  open('open'),
  actioned('actioned'),
  dismissed('dismissed');

  const SafetyReportStatus(this.wire);
  final String wire;

  static final Map<String, SafetyReportStatus> byWire =
      <String, SafetyReportStatus>{
        for (final SafetyReportStatus value in values) value.wire: value,
      };
}

/// Includes a non-null map value only when present, matching
/// `additionalProperties: false` response serialization.
Map<String, Object?> withOptionalFields(Map<String, Object?> values) {
  final Map<String, Object?> result = <String, Object?>{};
  for (final MapEntry<String, Object?> entry in values.entries) {
    if (entry.value != null) {
      result[entry.key] = entry.value;
    }
  }
  return result;
}
