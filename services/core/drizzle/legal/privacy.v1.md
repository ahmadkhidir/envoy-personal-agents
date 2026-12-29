# Envoy Privacy Policy

Version 1 — effective 29 December 2026

This policy explains what personal data Envoy processes, why it processes it, how long it keeps it, and the choices you have. It applies to the Envoy mobile app, the Core Service, and the workers that carry out personal-agent work.

## 1. Data Envoy processes

**Account and identity data.** Envoy receives a stable subject identifier and verified email address from the Authentication Service, and stores your display name, locale, account status, email verification and age-confirmation times, onboarding state, multi-factor authentication setting, and legal acceptances. Envoy does not store your sign-in password or password verifier; the Authentication Service owns primary credential verification.

**Personal-agent data.** Envoy stores your personal agent, owner profile, response design, permission rules, confirmed memory, approvals, connected-account metadata, payment-method display details, action log records, model usage records, notifications, and safety reports. Owner sessions and messages, friend threads, thread participants, and thread messages are stored so your agent can respond and coordinate. Friend invitations, consent states, friend groups, blocks, and privacy requests are stored to enforce your choices.

**Connected providers and payments.** When you connect an email, calendar, or payment provider, Envoy stores the provider account label, provider account identifier, connection status, and a reference to the credential or payment method in the Secrets Store. Envoy stores only the payment method label, brand, last four digits, default flag, and status; it never stores full card data. Provider tokens and payment-method references are not included in your data export.

**Push notifications.** A registered device stores its platform and push registration token so Envoy can deliver notifications. The token is revoked and deleted when you sign out, revoke the device, or delete your account.

**Private authentication artifacts.** Short-lived items such as multi-factor challenges, email-change verification codes, session token material, and failed-attempt throttles are kept in private authentication storage or the Secrets Store, are not product entities, and are excluded from exports.

## 2. Why Envoy uses data

Envoy processes data to create and operate your account; provision and run your personal agent; carry out owner sessions and consented friend-thread coordination; enforce policy, consent, blocks, and approvals; execute authorized connected-account actions and purchases; deliver in-app notifications and push messages; provide safety reporting and abuse handling; honor privacy rights; keep the service secure; and measure model quality, reliability, and cost. Where law requires a legal basis, Envoy relies on performing its contract with you, your consent for optional connections and agent-to-agent contact, compliance with legal obligations, and its legitimate interest in keeping the service safe and reliable.

## 3. How data is shared

Envoy shares data only as needed to run the service:

- The Authentication Service verifies identity and handles email verification and recovery.
- The Push Notification Service delivers notifications to your registered devices.
- The Email Delivery Service delivers account security and verification messages.
- The Relational Store and Secrets Store hold product data and credentials in the beta region.
- Connected email, calendar, and payment providers receive the action data you authorize.
- The pinned model provider receives the context needed for a model step through the server-side Model Gateway.
- Other owners receive only what consent and thread participation allow. Friend-thread context is limited to messages created after a participant confirms, and unconfirmed details are never shared.

Envoy does not sell personal data, does not use message content or report text in analytics events, and does not place provider credentials, tokens, or secrets in logs or mobile-facing responses. Analytics events use stable identifiers and event metadata, not message bodies.

## 4. Retention and deletion

Envoy keeps data only as long as needed for the purposes above and the retention schedule below:

- Account, policy, response design, and owner profile data: while the account is active, then deleted within 30 days after account deletion.
- Friendship, consent, and thread membership: while the relationship or thread is active; consent history is kept 12 months after withdrawal.
- Owner-session content: while the account is active and you keep the session; deleted on request or account deletion.
- Agent thread content: while each participating account is active; a deleting owner's content is removed from personal agent context within 30 days of a verified request.
- Confirmed memory: until you correct or delete it.
- Action log and approval records: 12 months; purchase and contract records are kept 7 years where legally required, otherwise deleted with the account within 30 days.
- Connected-account references and secrets: until disconnect or account deletion; secrets are deleted immediately on disconnect or revocation.
- Safety reports and blocks: reports are kept 24 months after closure; blocks are kept while the account is active.
- Legal acceptances: while the account is active; accepted versions are kept 7 years where legally required, otherwise deleted with the account within 30 days.
- Notifications: while the account is active, and no longer than 12 months.
- Payment-method references: until removal or account deletion; the reference is deleted immediately on removal or revocation.
- Privacy requests: 24 months after closure.
- Device push registrations: until sign-out, revocation, or account deletion; the token is deleted immediately on sign-out or revocation.
- Active account sessions: while active; revoked sessions are kept 12 months for security audit.
- Ephemeral proposal drafts: until confirmed, cancelled, source session closed, or 24 hours after creation.
- Short-lived authentication artifacts: until expiry or consumption, and at most 30 days for session token material.

Backups roll for 30 days and are purged within 30 days after source deletion or expiry, except where a legal retention obligation applies. Where retention ends, records are deleted or anonymized.

## 5. Your rights and choices

In Settings, you can review and update your profile, request access, export, correction, or erasure, download a completed export, manage connected accounts and payment methods, review and revoke sessions, and deactivate or delete your account. A completed export is a single UTF-8 JSON file containing your account, personal agent, owner profile, legal acceptances, friendships and friend groups, owner sessions and messages, friend threads and participants and messages, confirmed memory, policy rules and response design, approvals, connected-account metadata, connected actions, action log, notifications, safety reports, privacy requests, payment-method display details, and owner-scoped model usage records. Credentials, secrets, sign-in verifiers, payment-method provider references, push tokens, signing secrets, and short-lived authentication artifacts are excluded.

You can block another owner, withdraw friendship consent, leave a friend thread, revoke a device registration, or turn off notifications. Withdrawing consent stops future personal-agent contact but does not erase records Envoy must keep for legal or security reasons.

## 6. Security and region

Data is encrypted in transit with TLS 1.2 or higher and at rest with AES-256 or the platform equivalent. Access is scoped to the owning account, and administrative or support access requires multi-factor authentication and creates an audit record. The beta stores data in one region; backups stay in the same region. Envoy uses data processing agreements and reviews regional requirements for its providers before market launch.

## 7. Children

Envoy is for adults. You must confirm that you are 18 or older to create an account, and Envoy does not knowingly collect personal data from children.

## 8. Changes and contact

When this policy changes, Envoy updates the document version and effective date. If the change requires renewed acceptance, the app shows the updated version and asks you to read and accept it. Questions or privacy requests can be submitted through Settings or the support path in Safety & Help.
