## Screen 10: Sign Up

**Route:** `/sign-up`
**Device Classes:** All
**Purpose:** Let an adult visitor create an identity with the Authentication Service, verify email, confirm age, accept required legal documents, and provision exactly one personal agent.
**Visual Focus:** Sign-up form
**Design note:** The First owner sign-up route illustration owns the welcome moment above the form; composition and spacing remain open.
**Entry Points:** [Sign In](01-sign-in.md)
**Exit Points:** [Sign In](01-sign-in.md), [Onboarding](11-onboarding.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| First owner sign-up route | Show a first-time visitor with no account that one personal agent acts only inside owner-set rules and that an adult verifies email and accepts the terms, and point to the Create account action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Sign-up form | Form | Collects email, sign-in credential, display name, locale, age confirmation, and Terms, Privacy, and AI disclosure acceptances, shows the First owner sign-up route illustration, sends and resends the Authentication Service verification email with a verification sent notice, opens Legal document for reading before acceptance, and submits the verified identity assertion to create one active account with the owner locale, record age and legal acceptance, and provision exactly one personal agent | All | Primary | `READ[Screen state]; WRITE[Account(email, displayName, locale, emailVerifiedAt, ageConfirmedAt, status)]; WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Legal document | Overlay | Opens from the Sign-up form; blocks until closed or dismissed; shows the selected legal document title and full text and closes back to the form | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Sign-in navigation | Navigation | Returns an existing owner to Sign In | All | Tertiary | `Static` |
| Provisioning status | Content | Shows whether account creation and personal agent provisioning completed | All | — | `READ[PersonalAgent(status)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Account creation is in progress | Disabled form with a progress indicator |
| Screen | error | Account creation failed | Inline error with retry; no duplicate account or personal agent is created |
| Screen | offline | No connection | Form readable; verification, create-account, and legal acceptance actions disabled |
| Sign-up form | validation | Age confirmation or legal acceptance is missing | Inline messages naming the missing confirmation; no account is created |
| Sign-up form | underage | The visitor confirms they are under 18 | Message that Envoy is only for adults; create-account action stays disabled |
| Sign-up form | credentialError | The sign-in credential is rejected by the Authentication Service | Inline error with retry; the form stays editable and no account is created |
| Sign-up form | localeError | The locale tag is malformed | Inline error with retry and no account creation |
| Sign-up form | unverified | The visitor email has not been verified through the Authentication Service | Verification sent notice and resend action; account creation stays disabled until the link is opened |
| Sign-up form | verificationSent | The Authentication Service accepted the verification request | Verification sent notice with resend action and guidance to open the email link |
| Sign-up form | verificationError | Verification email could not be sent | Inline error with retry; no account is created |
| Sign-up form | verificationOffline | No connection when sending the verification email | Send action disabled until reconnected |
| Sign-up form | resendError | Verification email could not be resent | Inline error with retry; the previous link remains invalid and no account is created |
| Sign-up form | resendThrottled | Resend cooldown is still active | Remaining cooldown shown and resend disabled until it expires |
| Legal document | loading | The legal document text is being fetched | Progress indicator inside the overlay; acceptance stays unavailable |
| Legal document | error | The legal document text cannot be loaded | Inline error with retry inside the overlay |
| Legal document | offline | No connection when loading the legal document | Cached title appears when available and retry waits for reconnection; acceptance stays unavailable |
| Provisioning status | empty | No provisioning result exists yet | Provisioning status stays hidden until account creation starts |
