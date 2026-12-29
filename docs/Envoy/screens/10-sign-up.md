## Screen 10: Sign Up

**Route:** `/sign-up`
**Device Classes:** All
**Purpose:** Let an adult visitor create an account, verify email, confirm age, accept required legal documents, and provision exactly one personal agent.
**Visual Focus:** Sign-up form
**Design note:** The First owner sign-up route illustration owns the welcome moment above the form; composition and spacing remain open.
**Entry Points:** [Sign In](01-sign-in.md)
**Exit Points:** [Onboarding](11-onboarding.md), [Sign In](01-sign-in.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| First owner sign-up route | Show a first-time visitor with no account that one personal agent acts only inside owner-set rules and that an adult verifies email and accepts the terms, and point to the Create account action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Sign-up form (Card) | Container | Collects email, display name, locale, sign-in credential, verification code, and confirmations and shows the First owner sign-up route illustration | All | Secondary | `READ[Screen state]` |
| Create account | Action | Verifies the email code, creates one active account with the owner locale, records age and legal acceptance, and provisions exactly one personal agent | All | Primary | `WRITE[Account(email, displayName, locale, emailVerifiedAt, ageConfirmedAt, status)]; WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Locale field (Text field) | Input | Shows or edits the account locale tag used for formats and regional resources | All | Secondary | `READ[Screen state]` |
| Send verification code | Action | Sends or resends an email verification code to the entered address | All | Secondary | `READ[Screen state]` |
| Verification code (Text field) | Input | Collects the email verification code | All | Secondary | `READ[Screen state]` |
| Age confirmation (Checkbox) | Input | Confirms the visitor is 18 or older | All | Secondary | `READ[Screen state]` |
| Terms acceptance (Checkbox) | Input | Records acceptance of the Terms document version | All | Secondary | `READ[Screen state]` |
| Privacy acceptance (Checkbox) | Input | Records acceptance of the Privacy document version | All | Secondary | `READ[Screen state]` |
| AI disclosure acceptance (Checkbox) | Input | Records acknowledgement of the AI disclosure document version | All | Secondary | `READ[Screen state]` |
| View legal document | Action | Opens a legal document for reading before acceptance | All | Tertiary | `READ[LegalDocument(documentType, version, title)]` |
| Legal document (Modal) | Overlay | Shows the selected legal document title and full text and closes back to the form | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Back to sign in link (Link) | Navigation | Returns an existing owner to Sign In | All | Tertiary | `Static` |
| Provisioning status | Display | Shows whether account creation and personal agent provisioning completed | All | — | `READ[PersonalAgent(status)]` |
| Sign-up feedback (Snackbar) | Feedback | Shows verification, age, legal, provisioning, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Account creation or personal agent provisioning is in progress | Disabled form with a progress indicator |
| Screen | empty | No account exists for this visitor yet | First owner sign-up route illustration with the sign-up form |
| Screen | error | Account creation, verification, or legal acceptance failed | Inline error with retry; no duplicate account or personal agent is created |
| Screen | offline | No connection | Form readable; code, create-account, and legal acceptance actions disabled |
| Sign-up form (Card) | validation | A required field, age confirmation, or legal acceptance is missing | Inline field messages naming the missing confirmation; no account is created |
| Send verification code | error | Verification email could not be sent | Inline error with retry; no account is created |
| Send verification code | offline | No connection when sending or resending the code | Send action disabled until reconnected |
| Verification code (Text field) | error | The code is wrong or expired | Inline error with retry and no account creation |
| Locale field (Text field) | error | The locale tag is empty or malformed | Inline error with retry and no account creation |
| Age confirmation (Checkbox) | underage | The visitor confirms they are under 18 | Message that Envoy is only for adults; create-account action stays disabled |
| Legal document (Modal) | error | The legal document text cannot be loaded | Inline error with retry inside the modal |
