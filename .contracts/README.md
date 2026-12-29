# Contracts

The frozen boundaries between parties: client and server, service and service, producer and consumer,
package and its consumers. `docs/Envoy/` owns the specification and its entities; this directory
owns the wire shape — methods, paths, auth, status codes, error payloads, and guarantees.

One interface, one file, named `C-###-<slug>.<ext>`. The format is the profile for that surface. This
directory carries only the surfaces this product ships; a surface the product does not declare has no
row, no folder, and no tooling here. `AGENTS.md` carries the profile rules, the lifecycle, and the
conformance commands for those surfaces.

| Surface | Profile | Files |
|---|---|---|
| HTTP / JSON | OpenAPI 3.1 (`api/`) | `api/openapi.yaml`, `api/paths/C-###-*.yaml` |

`schemas/<Entity>.json` holds the entity schemas emitted from `docs/Envoy/schema.md`. They are
generated: regenerate with `scaffold.mjs entities --emit` and never edit one by hand.

## Contract index

| ID | Interface | Boundary | Entities | File |
|---|---|---|---|---|
| C-001 | Sign-up email verification codes (retired; Authentication Service client flow) | Mobile App ↔ Authentication Service | Account | [C-001-auth-email-verification-codes.yaml](api/paths/C-001-auth-email-verification-codes.yaml) |
| C-002 | Sign-up and account creation | Mobile App ↔ Core Service | Account, PersonalAgent, LegalAcceptance, LegalDocument, AccountSession | [C-002-auth-sign-up.yaml](api/paths/C-002-auth-sign-up.yaml) |
| C-003 | Sign-in and session bootstrap | Mobile App ↔ Core Service | Account, AccountSession, LegalAcceptance, LegalDocument | [C-003-auth-sign-in.yaml](api/paths/C-003-auth-sign-in.yaml) |
| C-004 | Sign-in MFA, legal re-acceptance, and reactivation continuation | Mobile App ↔ Core Service | Account, AccountSession, LegalAcceptance, LegalDocument | [C-004-auth-sign-in-continuation.yaml](api/paths/C-004-auth-sign-in-continuation.yaml) |
| C-005 | Account recovery completion | Mobile App ↔ Core Service | Account, AccountSession, DeviceRegistration | [C-005-auth-recovery.yaml](api/paths/C-005-auth-recovery.yaml) |
| C-006 | Session rotation and sign-out | Mobile App ↔ Core Service | AccountSession, DeviceRegistration | [C-006-auth-session.yaml](api/paths/C-006-auth-session.yaml) |
| C-007 | Published legal documents | Mobile App ↔ Core Service | LegalDocument | [C-007-legal-documents.yaml](api/paths/C-007-legal-documents.yaml) |
| C-008 | Owner legal acceptances | Mobile App ↔ Core Service | LegalAcceptance, LegalDocument | [C-008-account-legal-acceptances.yaml](api/paths/C-008-account-legal-acceptances.yaml) |
| C-009 | Onboarding state and checklist | Mobile App ↔ Core Service | Account, OwnerProfile, PolicyRule, ConfirmedMemory, Friendship, PaymentMethod | [C-009-account-onboarding.yaml](api/paths/C-009-account-onboarding.yaml) |
| C-010 | Personal agent provisioning and status | Mobile App ↔ Core Service | PersonalAgent, Account | [C-010-account-personal-agent.yaml](api/paths/C-010-account-personal-agent.yaml) |
| C-011 | Owner account settings and deletion | Mobile App ↔ Core Service | Account, AccountSession, DeviceRegistration, PersonalAgent | [C-011-account.yaml](api/paths/C-011-account.yaml) |
| C-012 | Account deactivation | Mobile App ↔ Core Service | Account, AccountSession, DeviceRegistration, PersonalAgent | [C-012-account-deactivation.yaml](api/paths/C-012-account-deactivation.yaml) |
| C-013 | Email change | Mobile App ↔ Core Service | Account | [C-013-account-email-change.yaml](api/paths/C-013-account-email-change.yaml) |
| C-014 | Active signed-in sessions | Mobile App ↔ Core Service | AccountSession | [C-014-account-sessions.yaml](api/paths/C-014-account-sessions.yaml) |
| C-015 | Session revocation | Mobile App ↔ Core Service | AccountSession | [C-015-account-session-revoke.yaml](api/paths/C-015-account-session-revoke.yaml) |
| C-016 | Privacy requests | Mobile App ↔ Core Service | PrivacyRequest | [C-016-account-privacy-requests.yaml](api/paths/C-016-account-privacy-requests.yaml) |
| C-017 | Completed export download | Mobile App ↔ Core Service | PrivacyRequest, Account, PersonalAgent, OwnerProfile, LegalAcceptance, Friendship, FriendGroup, FriendGroupMember, OwnerSession, SessionMessage, FriendThread, ThreadParticipant, ThreadMessage, ConfirmedMemory, PolicyRule, ResponseDesign, ApprovalRequest, ConnectedAccount, ConnectedAction, ActionLogEntry, Notification, SafetyReport, PaymentMethod, ModelUsageRecord | [C-017-account-privacy-export.yaml](api/paths/C-017-account-privacy-export.yaml) |
| C-018 | Owner profile | Mobile App ↔ Core Service | OwnerProfile | [C-018-account-profile.yaml](api/paths/C-018-account-profile.yaml) |
| C-019 | Friend connections and invitations | Mobile App ↔ Core Service | Friendship, Account | [C-019-friendships.yaml](api/paths/C-019-friendships.yaml) |
| C-020 | Friendship consent response | Mobile App ↔ Core Service | Friendship, Account | [C-020-friendship-consent.yaml](api/paths/C-020-friendship-consent.yaml) |
| C-021 | Friendship cancellation and removal | Mobile App ↔ Core Service | Friendship, Account | [C-021-friendship-removal.yaml](api/paths/C-021-friendship-removal.yaml) |
| C-022 | Block and unblock | Mobile App ↔ Core Service | Friendship, Account | [C-022-friendship-block.yaml](api/paths/C-022-friendship-block.yaml) |
| C-023 | Friend groups | Mobile App ↔ Core Service | FriendGroup, FriendGroupMember, Account | [C-023-friend-groups.yaml](api/paths/C-023-friend-groups.yaml) |
| C-024 | Friend group update and deletion | Mobile App ↔ Core Service | FriendGroup, FriendGroupMember, Account, PolicyRule | [C-024-friend-group.yaml](api/paths/C-024-friend-group.yaml) |
| C-025 | Owner sessions | Mobile App ↔ Core Service | OwnerSession | [C-025-owner-sessions.yaml](api/paths/C-025-owner-sessions.yaml) |
| C-026 | Owner session detail, rename, and deletion | Mobile App ↔ Core Service | OwnerSession | [C-026-owner-session.yaml](api/paths/C-026-owner-session.yaml) |
| C-027 | Owner session messages, search, and turns | Mobile App ↔ Core Service | OwnerSession, SessionMessage, ConfirmedMemory, FriendThread, ThreadParticipant, Account, PersonalAgent | [C-027-owner-session-messages.yaml](api/paths/C-027-owner-session-messages.yaml) |
| C-028 | Friend-thread proposal confirmation | Mobile App ↔ Core Service | FriendThread, ThreadParticipant, Friendship, Account, PersonalAgent, Notification | [C-028-friend-thread-proposal-confirmation.yaml](api/paths/C-028-friend-thread-proposal-confirmation.yaml) |
| C-029 | Friend threads list | Mobile App ↔ Core Service | FriendThread, ThreadParticipant, Account, PersonalAgent | [C-029-friend-threads.yaml](api/paths/C-029-friend-threads.yaml) |
| C-030 | Friend thread detail and close | Mobile App ↔ Core Service | FriendThread, ThreadParticipant, Account, PersonalAgent | [C-030-friend-thread.yaml](api/paths/C-030-friend-thread.yaml) |
| C-031 | Own thread participation, control, and leave | Mobile App ↔ Core Service | ThreadParticipant, FriendThread, Account | [C-031-thread-participation.yaml](api/paths/C-031-thread-participation.yaml) |
| C-032 | Thread messages and takeover send | Mobile App ↔ Core Service | ThreadMessage, ThreadParticipant, Account | [C-032-thread-messages.yaml](api/paths/C-032-thread-messages.yaml) |
| C-033 | Add-participant proposals | Mobile App ↔ Core Service | FriendThread, ThreadParticipant, Friendship, Account, PersonalAgent, OwnerSession | [C-033-thread-participant-proposals.yaml](api/paths/C-033-thread-participant-proposals.yaml) |
| C-034 | Add participant confirmation | Mobile App ↔ Core Service | ThreadParticipant, FriendThread, Friendship, Account, PersonalAgent, Notification | [C-034-thread-participants.yaml](api/paths/C-034-thread-participants.yaml) |
| C-035 | Policy rules | Mobile App ↔ Core Service | PolicyRule | [C-035-policy-rules.yaml](api/paths/C-035-policy-rules.yaml) |
| C-036 | Policy rule conflict validation | Mobile App ↔ Core Service | PolicyRule | [C-036-policy-rule-validation.yaml](api/paths/C-036-policy-rule-validation.yaml) |
| C-037 | Policy rule edit and deletion | Mobile App ↔ Core Service | PolicyRule | [C-037-policy-rule.yaml](api/paths/C-037-policy-rule.yaml) |
| C-038 | Response design | Mobile App ↔ Core Service | ResponseDesign | [C-038-response-design.yaml](api/paths/C-038-response-design.yaml) |
| C-039 | Connected email and calendar accounts | Mobile App ↔ Core Service | ConnectedAccount | [C-039-connected-accounts.yaml](api/paths/C-039-connected-accounts.yaml) |
| C-040 | Connected account reconnect and disconnect | Mobile App ↔ Core Service | ConnectedAccount | [C-040-connected-account.yaml](api/paths/C-040-connected-account.yaml) |
| C-041 | Payment methods | Mobile App ↔ Core Service | PaymentMethod | [C-041-payment-methods.yaml](api/paths/C-041-payment-methods.yaml) |
| C-042 | Payment method default, reconnect, and removal | Mobile App ↔ Core Service | PaymentMethod | [C-042-payment-method.yaml](api/paths/C-042-payment-method.yaml) |
| C-043 | Confirmed memory | Mobile App ↔ Core Service | ConfirmedMemory | [C-043-memories.yaml](api/paths/C-043-memories.yaml) |
| C-044 | Confirmed memory correction and deletion | Mobile App ↔ Core Service | ConfirmedMemory | [C-044-memory.yaml](api/paths/C-044-memory.yaml) |
| C-045 | Approval requests list | Mobile App ↔ Core Service | ApprovalRequest, PersonalAgent, Account, OwnerSession, FriendThread, ConnectedAction | [C-045-approvals.yaml](api/paths/C-045-approvals.yaml) |
| C-046 | Approval request detail and decision | Mobile App ↔ Core Service | ApprovalRequest, ConnectedAction, PersonalAgent, Account, OwnerSession, FriendThread | [C-046-approval.yaml](api/paths/C-046-approval.yaml) |
| C-047 | Action log list and filters | Mobile App ↔ Core Service | ActionLogEntry, ConnectedAction, PersonalAgent, Account, OwnerSession, FriendThread | [C-047-action-log.yaml](api/paths/C-047-action-log.yaml) |
| C-048 | Action log undo | Mobile App ↔ Core Service | ActionLogEntry, ConnectedAction | [C-048-action-log-undo.yaml](api/paths/C-048-action-log-undo.yaml) |
| C-049 | Action log retry | Mobile App ↔ Core Service | ConnectedAction, ApprovalRequest, ActionLogEntry | [C-049-action-log-retry.yaml](api/paths/C-049-action-log-retry.yaml) |
| C-050 | Notifications and mark all read | Mobile App ↔ Core Service | Notification | [C-050-notifications.yaml](api/paths/C-050-notifications.yaml) |
| C-051 | Notification mark read | Mobile App ↔ Core Service | Notification | [C-051-notification-read.yaml](api/paths/C-051-notification-read.yaml) |
| C-052 | Device push registration | Mobile App ↔ Core Service | DeviceRegistration | [C-052-devices.yaml](api/paths/C-052-devices.yaml) |
| C-053 | Device registration revocation | Mobile App ↔ Core Service | DeviceRegistration | [C-053-device.yaml](api/paths/C-053-device.yaml) |
| C-054 | Safety reports | Mobile App ↔ Core Service | SafetyReport | [C-054-safety-reports.yaml](api/paths/C-054-safety-reports.yaml) |
| C-055 | Core Service health | Mobile App ↔ Core Service | — | [C-055-health.yaml](api/paths/C-055-health.yaml) |


