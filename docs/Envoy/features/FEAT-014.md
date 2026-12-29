## FEAT-014: Account self-service

**Priority:** P0
**Driver:** Maya
**Effort:** L
**Depends On:** FEAT-001

**User Story:**
As Maya, I want to manage my account details, recover access, and exercise my privacy rights myself so that my profile stays accurate and I stay in control of my data.

**Description:**
The owner manages account details in Settings: display name, locale, email address, legal document versions, notification settings, MFA, sign-in credential, active sessions, and sign-out. Sign-in credential changes and email changes are mediated by the Core Service and synced to the Authentication Service. Changing the sign-in credential records the change time and revokes other active sessions; the owner can review active sessions and revoke any of them, and can enable or disable MFA for sign-in. The owner can submit access, export, correction, and erasure requests and see each request's status, and can download a completed export. A completed export is delivered as a single UTF-8 JSON file with media type `application/json` and attachment filename `envoy-export-<privacyRequestId>.json`. The file contains the owner's account data across these entity categories: account, personal agent, owner profile, legal acceptances, friendships and friend groups, owner sessions and messages, friend threads, thread participants, and thread messages, confirmed memory, policy rules and response design, approvals, connected account metadata, connected actions, action log, notifications, safety reports and blocks, privacy requests, payment-method display metadata, and owner-scoped model usage records. Provider credentials and secrets, sign-in credential verifiers, short-lived authentication artifacts, payment-method provider references, push tokens, and signing secrets are excluded. The owner can deactivate or delete the account; both stop personal agent actions, and deletion signs the owner out and applies the retention rules in NFR-028 through NFR-036. Deactivation is confirmed first and is reversible by reactivating at sign-in. Changing email saves a pending email that must be verified by code before it replaces the old address; the owner can resend the code or cancel the pending change, and the verified address is synced to the Authentication Service. If the current Terms, Privacy, or AI disclosure version changes, sign-in pauses at a legal re-acceptance notice until the owner reads the updated document and accepts it, and a signed-in owner sees the pending legal notice on authenticated screens and in Settings until accepted. An owner who cannot sign in requests a password reset through the Authentication Service; after the reset completes, the Core Service revokes existing AccountSession and DeviceRegistration records and emits EVT-021. The recovery response does not reveal whether an email holds an account. MFA is a Core Service gate that requires a second-factor email code delivered through the Email Delivery Service after the Authentication Service verifies the owner's identity. Signing out revokes the active session and the device push registration.

**Acceptance Criteria:**
- **Given** an owner edits display name or locale, **When** they save, **Then** the saved values appear on later screens and in owner and personal agent labels.
- **Given** an owner submits a new email address, **When** the change is saved, **Then** the address is stored as pending and a verification code is sent before the old address is replaced.
- **Given** an owner submits the correct verification code for the pending email, **When** the code is verified, **Then** the account email is updated, the new address is synced to the Authentication Service, and future sign-in uses it.
- **Given** an owner has a pending email change, **When** they resend the verification code or cancel the pending change, **Then** resending invalidates the previous code and sends a new one, and cancelling clears the pending email while keeping the old email.
- **Given** an owner changes their sign-in credential while signed in, **When** the change is saved, **Then** the change time is recorded, the credential is updated through the Authentication Service, and other active sessions are revoked.
- **Given** an owner turns MFA on or off, **When** the setting is saved, **Then** the Core Service MFA setting is updated and later sign-in requires a second-factor email code after Authentication Service identity verification while on.
- **Given** an owner opens active sessions in Settings, **When** the list loads, **Then** each session shows device label, platform, last activity, and status, and Revoke session revokes the selected session.
- **Given** an owner opens legal documents in Settings, **When** the list loads, **Then** each document type shows the accepted version, acceptance time, and current published version, and the current version is readable.
- **Given** a current legal document version differs from the owner's latest acceptance, **When** the owner signs in, **Then** sign-in pauses at the legal re-acceptance notice where the updated document can be viewed before acceptance.
- **Given** a current legal document version differs while the owner is signed in, **When** an authenticated screen or Settings loads, **Then** the pending legal notice is shown and account and agent actions pause until the owner views and accepts the current version.
- **Given** an owner requests a recovery email, **When** the request is submitted, **Then** the response is the same whether or not the email matches an account, and a password reset message is sent through the Authentication Service only when an account exists.
- **Given** an owner cannot sign in, **When** they complete a password reset through the Authentication Service, **Then** existing AccountSession and DeviceRegistration records are revoked, EVT-021 is emitted, and they return to Sign In.
- **Given** an owner submits an access, export, correction, or erasure request, **When** the request is saved, **Then** a PrivacyRequest is created with status open and its type and status appear in Settings.
- **Given** a privacy request is an export with status completed, **When** the owner opens download, **Then** a single UTF-8 JSON file is delivered with media type `application/json` and attachment filename `envoy-export-<privacyRequestId>.json`.
- **Given** an owner has account data in the schema entity categories, **When** a completed export is delivered, **Then** the file contains the owner's data for account, personal agent, owner profile, legal acceptances, friendships and friend groups, owner sessions and messages, friend threads, thread participants, and thread messages, confirmed memory, policy rules and response design, approvals, connected account metadata, connected actions, action log, notifications, safety reports and blocks, privacy requests, payment-method display metadata, and owner-scoped model usage records, and omits provider credentials and secrets, sign-in credential verifiers, short-lived authentication artifacts, payment-method provider references, push tokens, and signing secrets.
- **Given** an owner confirms deactivation, **When** the confirmation is saved, **Then** the account is deactivated, every personal agent action is refused, and the owner is signed out.
- **Given** a deactivated account owner signs in, **When** their identity is verified through the Authentication Service, **Then** the reactivation notice is shown and Reactivate account restores the account to active.
- **Given** an owner confirms deletion, **When** the confirmation is saved, **Then** the account is deleted, the owner is signed out, and data retention follows NFR-028 through NFR-036.
- **Given** an owner signs out, **When** sign-out completes, **Then** the active session and device push registration are revoked and Sign In is shown.

**Edge Cases & Failure States:**
- Display name or locale is edited to empty → the save is refused and the previous values stay.
- The new email verification code is wrong or expired → the old email stays, the pending email stays visible, and the verification step shows a retry.
- A pending email change is cancelled while a code is in flight → the pending email clears and the old email stays; the late code is rejected.
- The recovery email matches no account → the same confirmation is shown, no reset message is sent, and no account is revealed.
- Resending a recovery email through the Authentication Service → the previous reset link is invalidated and only the new message is accepted.
- A privacy request is submitted twice while one of the same type is open → the existing open request is returned and no duplicate is created.
- A completed export is unavailable when download is requested → the request status stays completed with an inline retry.
- Provider credentials or secrets, sign-in credential verifiers, short-lived authentication artifacts, payment-method provider references, push tokens, or signing secrets exist for the owner → none of them appears in the exported JSON file.
- Deactivation fails to save → the account stays active and an inline retry is shown.
- Reactivation fails to save → the account stays deactivated and an inline retry is shown.
- Saving MFA or changing the credential fails → the previous setting and credential stay and an inline retry is shown.
- Revoking a session fails → the session stays active and an inline retry is shown.
- The reset link is expired or invalid → the credential stays unchanged and Recover Access shows a retry path to request a new recovery email.
- Too many recovery emails or reset attempts in a short period → Recover Access shows a cooldown or lockout with retry-after time and disables the action until it expires.
- Deletion is confirmed while a friend thread is active → the owner's personal agent stops sending in that thread and the account deletion proceeds under the NFR retention rules.
