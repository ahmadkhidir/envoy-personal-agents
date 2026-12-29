## FEAT-012: Owner onboarding

**Priority:** P0
**Driver:** Maya
**Effort:** L
**Depends On:** FEAT-001

**User Story:**
As Maya, I want to create my account, confirm I am an adult, accept the legal terms, and understand what my personal agent will do so that I can start using Envoy with confidence.

**Description:**
A new owner creates an account with an email address, display name, locale, and sign-in credential, requests and submits an email verification code, confirms they are 18 or older, and accepts the Terms, Privacy Policy, and AI disclosure documents. Creating the account verifies the code, creates one active account, records age and legal acceptance, and provisions exactly one personal agent under FEAT-001. A first-run onboarding screen explains that the personal agent is an AI agent identified in every message and that agent-to-agent contact requires mutual consent, then presents a setup checklist for owner profile, agent controls, memory, friend connections, and payment methods and a Continue to Owner Sessions action before the owner starts a first owner session. Completion is recorded on the account and the checklist can be reopened from Settings. An existing owner signs in instead of creating a second account, and the code can be resent if the first one does not arrive.

**Acceptance Criteria:**
- **Given** a visitor has no account, **When** they submit an email address, display name, sign-in credential, and valid email verification code, **Then** one active account is created, legal acceptance is recorded, and exactly one personal agent is provisioned for it.
- **Given** a visitor has not confirmed they are 18 or older or has not accepted every required legal document, **When** they try to create an account, **Then** no account is created and the missing confirmation is shown.
- **Given** a visitor requests an email verification code, **When** the code is not delivered or expires, **Then** Send verification code resends a code and the previous code is rejected.
- **Given** an email address is awaiting verification, **When** the visitor has not submitted a valid verification code, **Then** no account is created and the verification step stays shown with a retry.
- **Given** a newly verified owner reaches onboarding, **When** onboarding loads, **Then** it shows the agent disclosure notice and a setup checklist linking Owner Profile, Agent Controls, Memory, Friend Connections, Payment Methods, and Continue to Owner Sessions.
- **Given** a new owner finishes the setup checklist or chooses to finish later, **When** they use Continue to Owner Sessions, **Then** onboarding completion is recorded, Owner Sessions opens, and the setup checklist stays reopenable from Settings.
- **Given** an owner has already completed onboarding, **When** they sign in again, **Then** Owner Sessions opens directly without showing Onboarding.
- **Given** an email address already holds an account, **When** a visitor tries to create an account with that email, **Then** no second account or personal agent is created and the owner is directed to sign in.
- **Given** a new owner signs up twice from the same device, **When** the second submission arrives, **Then** only one account and one personal agent exist for that email.

**Edge Cases & Failure States:**
- Visitor confirms they are under 18 → no account is created and the visitor sees that Envoy is only for adults.
- Account creation succeeds but personal agent provisioning fails → the account shows provisioning pending with retry, and retry returns the one personal agent without creating a duplicate.
- Verification email cannot be delivered → no account is created and the visitor sees a retry path.
- The connection drops during submission → the form keeps entered values and no duplicate account is created on retry.
