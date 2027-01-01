/// Wire enums shared by the Core Service contracts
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

/// Owner session lifecycle state (`OwnerSession.status`; C-025, C-026).
enum OwnerSessionStatus {
  active('active'),
  closed('closed'),
  deleted('deleted');

  const OwnerSessionStatus(this.wire);
  final String wire;

  static final Map<String, OwnerSessionStatus> byWire =
      <String, OwnerSessionStatus>{
        for (final OwnerSessionStatus value in values) value.wire: value,
      };
}

/// Sender kind of a session message (`SessionMessage.senderKind`; C-027).
enum SessionMessageSenderKind {
  owner('owner'),
  personalAgent('personalAgent');

  const SessionMessageSenderKind(this.wire);
  final String wire;

  static final Map<String, SessionMessageSenderKind> byWire =
      <String, SessionMessageSenderKind>{
        for (final SessionMessageSenderKind value in values) value.wire: value,
      };
}

/// Turn outcome of a C-027 owner-session message submission.
enum SessionTurnStatus {
  completed('completed'),
  failed('failed');

  const SessionTurnStatus(this.wire);
  final String wire;

  static final Map<String, SessionTurnStatus> byWire =
      <String, SessionTurnStatus>{
        for (final SessionTurnStatus value in values) value.wire: value,
      };
}

/// Action category governed by a policy rule or approval request
/// (`PolicyRule.actionCategory`, `ApprovalRequest.actionCategory`; C-035 to
/// C-037, C-045, C-046).
enum PolicyActionCategory {
  messaging('messaging'),
  scheduling('scheduling'),
  dataSharing('dataSharing'),
  purchases('purchases');

  const PolicyActionCategory(this.wire);
  final String wire;

  static final Map<String, PolicyActionCategory> byWire =
      <String, PolicyActionCategory>{
        for (final PolicyActionCategory value in values) value.wire: value,
      };
}

/// Scope kind of a policy rule (`PolicyRule.scopeType`; C-035 to C-037).
enum PolicyScopeType {
  friend('friend'),
  friendGroup('friendGroup'),
  allFriends('allFriends');

  const PolicyScopeType(this.wire);
  final String wire;

  static final Map<String, PolicyScopeType> byWire = <String, PolicyScopeType>{
    for (final PolicyScopeType value in values) value.wire: value,
  };
}

/// Permission decision of a policy rule (`PolicyRule.effect`; C-035 to C-037).
enum PolicyEffect {
  allow('allow'),
  deny('deny'),
  approvalRequired('approvalRequired');

  const PolicyEffect(this.wire);
  final String wire;

  static final Map<String, PolicyEffect> byWire = <String, PolicyEffect>{
    for (final PolicyEffect value in values) value.wire: value,
  };
}

/// Confirmed memory lifecycle state (`ConfirmedMemory.status`; C-043, C-044).
enum ConfirmedMemoryStatus {
  active('active'),
  deleted('deleted');

  const ConfirmedMemoryStatus(this.wire);
  final String wire;

  static final Map<String, ConfirmedMemoryStatus> byWire =
      <String, ConfirmedMemoryStatus>{
        for (final ConfirmedMemoryStatus value in values) value.wire: value,
      };
}

/// Owner decision state of an approval request (`ApprovalRequest.status`;
/// C-045, C-046).
enum ApprovalRequestStatus {
  pending('pending'),
  approved('approved'),
  denied('denied');

  const ApprovalRequestStatus(this.wire);
  final String wire;

  static final Map<String, ApprovalRequestStatus> byWire =
      <String, ApprovalRequestStatus>{
        for (final ApprovalRequestStatus value in values) value.wire: value,
      };
}

/// Kind of gated action presented to the owner (`ApprovalRequest.actionType`;
/// C-045, C-046).
enum ApprovalActionType {
  email('email'),
  calendar('calendar'),
  purchase('purchase'),
  contract('contract'),
  other('other');

  const ApprovalActionType(this.wire);
  final String wire;

  static final Map<String, ApprovalActionType> byWire =
      <String, ApprovalActionType>{
        for (final ApprovalActionType value in values) value.wire: value,
      };
}

/// Why a gated action requires owner approval (`ApprovalRequest.approvalReason`;
/// C-045, C-046).
enum ApprovalReason {
  highRisk('highRisk'),
  overSpendLimit('overSpendLimit'),
  contract('contract');

  const ApprovalReason(this.wire);
  final String wire;

  static final Map<String, ApprovalReason> byWire = <String, ApprovalReason>{
    for (final ApprovalReason value in values) value.wire: value,
  };
}

/// Owner decision submitted to C-046 `PATCH /approvals/{approvalRequestId}`.
enum ApprovalDecision {
  approve('approve'),
  deny('deny');

  const ApprovalDecision(this.wire);
  final String wire;
}

/// Kind of connected action attempted (`ConnectedAction.actionType`; C-045,
/// C-046).
enum ConnectedActionType {
  emailSend('emailSend'),
  calendarCreate('calendarCreate'),
  calendarUpdate('calendarUpdate'),
  purchase('purchase'),
  other('other');

  const ConnectedActionType(this.wire);
  final String wire;

  static final Map<String, ConnectedActionType> byWire =
      <String, ConnectedActionType>{
        for (final ConnectedActionType value in values) value.wire: value,
      };
}

/// Execution outcome of a connected action (`ConnectedAction.status`; C-045,
/// C-046). Unknown outcomes are never retried automatically.
enum ConnectedActionStatus {
  proposed('proposed'),
  executed('executed'),
  failed('failed'),
  denied('denied'),
  unknown('unknown');

  const ConnectedActionStatus(this.wire);
  final String wire;

  static final Map<String, ConnectedActionStatus> byWire =
      <String, ConnectedActionStatus>{
        for (final ConnectedActionStatus value in values) value.wire: value,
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
