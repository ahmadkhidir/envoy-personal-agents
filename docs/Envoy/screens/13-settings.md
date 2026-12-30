## Screen 13: Settings

**Route:** `/settings`
**Device Classes:** All
**Purpose:** Let the owner manage profile details, email, legal documents, account security, privacy requests, account lifecycle, and links to agent controls, memory, profile, payments, and safety settings.
**Visual Focus:** Account profile and security settings form
**Design note:** Account details own the top of the screen; security, privacy requests, and lifecycle actions stay in clearly separated sections.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Notifications](12-notifications.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Sign In](01-sign-in.md), [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Onboarding](11-onboarding.md), [Notifications](12-notifications.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No privacy requests route | Show an owner with no privacy request yet what access, export, correction, and erasure requests are for, and point to the Request data export action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Account details | Form | Edits display name and locale, starts an email change with a verification code, shows the pending email with resend and cancel actions, verifies the code to replace the email and sync the address to the Authentication Service, and saves profile changes | All | Primary | `READ[Account(displayName, locale, email, pendingEmail, emailVerifiedAt)]; WRITE[Account(displayName, locale, updatedAt, pendingEmail, email, emailVerifiedAt)]` |
| Sign-in security | Form | Turns Core Service multi-factor authentication on or off, explains the second-factor email code delivered through the Email Delivery Service, changes the sign-in credential through the Authentication Service, records the change time in the Core Service, and revokes other active sessions | All | Secondary | `READ[Account(mfaEnabled, credentialUpdatedAt)]; WRITE[Account(mfaEnabled, credentialUpdatedAt, updatedAt)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Active sessions | Collection | Shows signed-in sessions with device label, platform, last activity, and status and revokes a selected active session | All | Secondary | `READ[AccountSession(deviceLabel, platform, lastActiveAt, status)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Legal documents | Collection | Shows each legal document type with accepted version, acceptance time, and current published version, shows when a current version requires re-acceptance while signed in, accepts the updated version, and opens Legal document for a selected accepted or updated version | All | Secondary | `READ[LegalAcceptance(documentType, documentVersion, acceptedAt), LegalDocument(documentType, version, title)]; WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Legal document | Overlay | Opens from Legal documents; blocks until closed or dismissed; shows the selected legal document title and full text and closes back to Settings | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Privacy requests | Collection | Shows each privacy request type, status, request time, and completion time, submits access or export, correction, and erasure requests, and downloads a completed export as one UTF-8 JSON file named `envoy-export-<privacyRequestId>.json`; empty state shows the No privacy requests route illustration | All | Secondary | `READ[PrivacyRequest(id, requestType, status, requestedAt, completedAt)]; WRITE[PrivacyRequest(accountId, requestType, status, requestedAt)]` |
| Settings navigation | Navigation | Opens Agent Controls, Memory, the Onboarding checklist, Owner Profile, Payment Methods, Safety & Help, and device notification settings for Envoy | All | Secondary | `READ[PolicyRule(effect), ConfirmedMemory(label), Account(onboardingCompletedAt), PaymentMethod(status), SafetyReport(status)]; READ[OwnerProfile]` |
| Account lifecycle | Content | Offers sign-out, which revokes the active session and device push registration and returns to Sign In, and opens Deactivate account confirmation or Delete account confirmation | All | Tertiary | `READ[Account(displayName)]; WRITE[DeviceRegistration(status)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Deactivate account confirmation | Overlay | Opens from Account lifecycle; blocks until confirmed or cancelled; shows the selected account and confirms deactivation, stopping personal agent actions, signing the owner out, and explaining reactivation on next sign-in | All | Tertiary | `READ[Account(displayName)]; WRITE[Account(status, updatedAt)]` |
| Delete account confirmation | Overlay | Opens from Account lifecycle; blocks until confirmed or cancelled; shows the selected account and confirms account deletion and sign-out | All | Tertiary | `READ[Account(displayName)]; WRITE[Account(status, updatedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Account settings are being fetched | Progress indicator over the screen |
| Screen | error | Settings failed to load | Inline error with retry; previous values stay |
| Screen | offline | No connection | Cached settings readable; save, email, security, privacy request, lifecycle, and sign-out actions disabled |
| Account details | profileError | Profile save failed | Inline error with retry; previous values stay |
| Account details | emailError | Pending email save or verification code delivery failed | Inline error with retry; old email stays |
| Account details | pendingEmail | A pending email address awaits verification | Pending email address shown with resend and cancel actions |
| Account details | resendError | Verification code could not be resent | Inline error with retry; old email stays and previous code is invalid |
| Account details | cancelError | Pending email change could not be cancelled | Inline error with retry; pending email stays visible |
| Account details | codeError | The verification code is wrong or expired | Inline error with retry; old email stays |
| Sign-in security | mfaError | MFA setting failed to save | Inline error with retry; previous setting stays |
| Sign-in security | credentialError | The new credential is rejected | Inline error with retry; existing credential stays |
| Active sessions | empty | No active session exists | Message that active signed-in sessions appear here |
| Active sessions | error | Active sessions failed to load | Inline error with retry over the list |
| Active sessions | revokeError | Session revocation failed | Inline error with retry; the session stays active |
| Legal documents | pending | A current legal document version differs from the latest acceptance | Notice naming the updated document with actions to view and accept it; account and agent actions pause until accepted |
| Legal documents | acceptError | Legal re-acceptance failed to save | Inline error with retry; pending notice stays |
| Legal document | loading | Legal document text is being fetched | Progress indicator inside the overlay; acceptance stays paused |
| Legal document | error | Legal document text failed to load | Inline error with retry inside the overlay |
| Legal document | offline | No connection when loading the legal document | Cached title appears when available and retry waits for reconnection; acceptance stays paused |
| Privacy requests | empty | No privacy request exists yet | No privacy requests route illustration with the Request data export action |
| Privacy requests | downloadError | No completed export is available or download failed | Inline error with retry; request status stays shown |
| Deactivate account confirmation | error | Deactivation failed | Inline error with retry; the account stays active |
| Deactivate account confirmation | offline | No connection when confirming deactivation | Confirm action disabled until reconnected |
| Delete account confirmation | error | Account deletion failed | Inline error with retry; the account stays active |
| Delete account confirmation | offline | No connection when confirming deletion | Confirm action disabled until reconnected |
