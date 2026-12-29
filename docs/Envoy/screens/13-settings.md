## Screen 13: Settings

**Route:** `/settings`
**Device Classes:** All
**Purpose:** Let the owner manage profile details, email, legal documents, account security, privacy requests, account lifecycle, and links to agent controls, memory, profile, payments, and safety settings.
**Visual Focus:** Account profile and security settings form
**Design note:** Account details own the top of the screen; security, privacy requests, and lifecycle actions stay in clearly separated sections.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Notifications](12-notifications.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Sign In](01-sign-in.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Onboarding](11-onboarding.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md), [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No privacy requests route | Show an owner with no privacy request yet what access, export, correction, and erasure requests are for, and point to the Request data export action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Profile form (Card) | Input | Edits the owner's display name and locale | All | Secondary | `WRITE[Account(displayName, locale)]` |
| Save profile | Action | Saves the displayed display name and locale | All | Primary | `WRITE[Account(displayName, locale, updatedAt)]` |
| Email address field (Text field) | Input | Collects a new email address for the owner account | All | Secondary | `WRITE[Account(pendingEmail)]` |
| Change email | Action | Saves the pending email address and sends a verification code before replacing the old address; the verified address is synced to the Authentication Service | All | Secondary | `WRITE[Account(pendingEmail)]` |
| Pending email change notice (Card) | Display | Shows the pending email address that is awaiting verification with Resend and Cancel actions | All | Secondary | `READ[Account(pendingEmail)]` |
| Resend verification code | Action | Sends a new verification code to the pending email address and invalidates the previous code | All | Secondary | `READ[Screen state]` |
| Cancel pending email change | Action | Clears the pending email address and keeps the old email | All | Secondary | `WRITE[Account(pendingEmail)]` |
| Verification code (Text field) | Input | Collects the verification code sent to the pending email address | All | Secondary | `READ[Screen state]` |
| Verify new email | Action | Verifies the code, replaces the account email address, syncs the address to the Authentication Service, and clears the pending email | All | Secondary | `WRITE[Account(email, emailVerifiedAt, pendingEmail)]` |
| Notification settings link | Action | Opens the device notification settings for Envoy | All | Secondary | `—` |
| MFA switch (Switch) | Input | Turns multi-factor authentication on or off for owner sign-in; when on, the Core Service requires a second-factor email code delivered through the Email Delivery Service after Authentication Service identity verification | All | Secondary | `WRITE[Account(mfaEnabled)]` |
| Save MFA setting | Action | Saves the displayed multi-factor authentication setting | All | Secondary | `WRITE[Account(mfaEnabled, updatedAt)]` |
| New sign-in credential (Text field) | Input | Collects a replacement sign-in credential while the owner is signed in | All | Secondary | `READ[Screen state]` |
| Change sign-in credential | Action | Updates the new credential through the Authentication Service, records the change time in the Core Service, and revokes other active sessions | All | Secondary | `WRITE[Account(credentialUpdatedAt)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Active sessions list (List) | Data | Shows signed-in sessions with device label, platform, last activity, and status | All | — | `READ[AccountSession(deviceLabel, platform, lastActiveAt, status)]` |
| Revoke session | Action | Revokes the selected active session | All | Tertiary | `READ[AccountSession(status)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Legal documents list (List) | Display | Shows each legal document type with accepted version, acceptance time, and current published version | All | — | `READ[LegalAcceptance(documentType, documentVersion, acceptedAt), LegalDocument(documentType, version, title)]` |
| Pending legal acceptance notice (Card) | Display | Shows when a current legal document version requires re-acceptance while the owner is signed in | All | Secondary | `READ[LegalAcceptance(documentType, documentVersion, acceptedAt), LegalDocument(documentType, version, title)]` |
| Accept updated legal document | Action | Records acceptance of the current legal document version while signed in | All | Secondary | `WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| View legal document | Action | Opens the selected accepted or updated legal document version | All | Secondary | `READ[LegalDocument(documentType, version, title)]` |
| Legal document (Modal) | Overlay | Shows the selected legal document title and full text and closes back to Settings | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Privacy requests list (List) | Data | Shows each privacy request type, status, request time, and completion time; empty state shows the No privacy requests route illustration | All | — | `READ[PrivacyRequest(requestType, status, requestedAt, completedAt)]` |
| Request data export | Action | Submits an access or export privacy request and shows it in the request list | All | Secondary | `WRITE[PrivacyRequest(accountId, requestType, status, requestedAt)]` |
| Request data correction | Action | Submits a correction privacy request and shows it in the request list | All | Secondary | `WRITE[PrivacyRequest(accountId, requestType, status, requestedAt)]` |
| Request data erasure | Action | Submits an erasure privacy request and shows it in the request list | All | Secondary | `WRITE[PrivacyRequest(accountId, requestType, status, requestedAt)]` |
| Download data export | Action | Downloads the completed export as the single UTF-8 JSON file named `envoy-export-<privacyRequestId>.json` when its status is completed | All | Secondary | `READ[PrivacyRequest(id, requestType, status, completedAt)]` |
| Open agent controls | Action | Opens Agent Controls for policy, response design, spend limit, and connected accounts | All | Secondary | `READ[PolicyRule(effect)]` |
| Open memory | Action | Opens Memory for confirmed memory review and editing | All | Secondary | `READ[ConfirmedMemory(label)]` |
| Open onboarding checklist | Action | Reopens Onboarding to review the setup checklist | All | Secondary | `READ[Account(onboardingCompletedAt)]` |
| Open owner profile | Action | Opens Owner Profile for availability, preferences, and boundaries | All | Secondary | `READ[OwnerProfile]` |
| Open payment methods | Action | Opens Payment Methods | All | Secondary | `READ[PaymentMethod(status)]` |
| Open safety and help | Action | Opens Safety & Help | All | Secondary | `READ[SafetyReport(status)]` |
| Sign out | Action | Revokes the active session and the device push registration and returns to Sign In | All | Secondary | `WRITE[DeviceRegistration(status)]; WRITE[AccountSession(status, revokedAt, updatedAt)]` |
| Deactivate account | Action | Opens Destructive confirmation to deactivate the account and stop personal agent actions | All | Tertiary | `READ[Account(displayName)]` |
| Deactivate account confirmation (Modal) | Library: Destructive confirmation | Confirms deactivation, signs the owner out, and explains reactivation on next sign-in | All | Tertiary | `READ[Account(displayName -> Slot.title)]; WRITE[Account(status, updatedAt)]` |
| Delete account | Action | Opens Destructive confirmation for account deletion | All | Tertiary | `READ[Account(displayName)]` |
| Delete account confirmation (Modal) | Library: Destructive confirmation | Confirms account deletion and signs the owner out | All | Tertiary | `READ[Account(displayName -> Slot.title)]; WRITE[Account(status, updatedAt)]` |
| Settings feedback (Snackbar) | Feedback | Shows profile, email, security, legal, privacy, lifecycle, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Account settings, legal documents, sessions, and privacy requests are being fetched | Progress indicator over the screen |
| Screen | empty | Owner profile fields are empty and no privacy request exists yet | Form with empty profile fields and the privacy request empty illustration |
| Screen | error | Settings load, save, legal document, security, privacy request, or lifecycle action failed | Inline error with retry; previous values stay |
| Screen | offline | No connection | Cached settings readable; save, email, security, privacy request, lifecycle, and sign-out actions disabled |
| Profile form (Card) | error | Display name or locale is empty or save failed | Inline error with retry; previous values stay |
| Change email | error | Pending email save or verification code delivery failed | Inline error with retry; old email stays |
| Pending email change notice (Card) | pending | A pending email address awaits verification | Pending email address shown with Resend verification code and Cancel pending email change actions |
| Resend verification code | error | Verification code could not be resent | Inline error with retry; old email stays and previous code is invalid |
| Cancel pending email change | error | Pending email change could not be cancelled | Inline error with retry; pending email stays visible |
| Verification code (Text field) | error | The verification code is wrong or expired | Inline error with retry; old email stays |
| MFA switch (Switch) | error | MFA setting failed to save | Inline error with retry; previous setting stays |
| New sign-in credential (Text field) | error | The new credential is empty or rejected | Inline error with retry; existing credential stays |
| Active sessions list (List) | empty | No active session exists | Message that active signed-in sessions appear here |
| Active sessions list (List) | error | Active sessions failed to load | Inline error with retry over the list |
| Revoke session | error | Session revocation failed | Inline error with retry; the session stays active |
| Pending legal acceptance notice (Card) | pending | A current legal document version differs from the latest acceptance | Notice naming the updated document, View legal document, and Accept updated legal document; account and agent actions pause until accepted |
| Accept updated legal document | error | Legal re-acceptance failed to save | Inline error with retry; pending notice stays |
| Legal document (Modal) | error | Legal document text failed to load | Inline error with retry inside the modal |
| Privacy requests list (List) | empty | No privacy request exists yet | No privacy requests route illustration with the Request data export action |
| Download data export | error | No completed export is available or download failed | Inline error with retry; request status stays shown |
| Deactivate account confirmation (Modal) | error | Deactivation failed | Inline error with retry; the account stays active |
| Deactivate account confirmation (Modal) | offline | No connection when confirming deactivation | Confirm action disabled until reconnected |
| Delete account confirmation (Modal) | error | Account deletion failed | Inline error with retry; the account stays active |
| Delete account confirmation (Modal) | offline | No connection when confirming deletion | Confirm action disabled until reconnected |
