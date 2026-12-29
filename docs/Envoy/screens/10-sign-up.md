## Screen 10: Sign Up

**Route:** `/sign-up`
**Device Classes:** All
**Purpose:** Let an adult visitor create an identity with the Authentication Service, verify email, confirm age, accept required legal documents, and provision exactly one personal agent.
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
| Sign-up form (Card) | Container | Collects email, sign-in credential, display name, locale, age and legal confirmations, and shows the First owner sign-up route illustration | All | Secondary | `READ[Screen state]` |
| Create account | Action | Submits the verified identity assertion with display name, locale, age confirmation, and legal acceptances to the Core Service, creates one active account with the owner locale, records age and legal acceptance, and provisions exactly one personal agent | All | Primary | `WRITE[Account(email, displayName, locale, emailVerifiedAt, ageConfirmedAt, status)]; WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Credential (Text field) | Input | Collects the sign-in credential for creating the visitor's identity with the Authentication Service | All | Secondary | `READ[Screen state]` |
| Locale field (Text field) | Input | Shows or edits the account locale tag used for formats and regional resources | All | Secondary | `READ[Screen state]` |
| Send verification email | Action | Starts the Authentication Service verification email to the entered address | All | Secondary | `READ[Screen state]` |
| Resend verification email | Action | Resends the Authentication Service verification message and invalidates the previous link | All | Secondary | `READ[Screen state]` |
| Verification sent notice (Display) | Display | Confirms that the Authentication Service sent a verification message and that its link must be opened before account creation | All | Secondary | `READ[Screen state]` |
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
| Screen | error | Identity creation, account creation, verification, or legal acceptance failed | Inline error with retry; no duplicate account or personal agent is created |
| Screen | offline | No connection | Form readable; verification, create-account, and legal acceptance actions disabled |
| Sign-up form (Card) | validation | A required field, sign-in credential, age confirmation, or legal acceptance is missing | Inline field messages naming the missing field or confirmation; no account is created |
| Credential (Text field) | error | The sign-in credential is empty or rejected by the Authentication Service | Inline error with retry; the form stays editable and no account is created |
| Sign-up form (Card) | unverified | The visitor email has not been verified through the Authentication Service | Verification sent notice and Resend verification email action; Create account stays disabled until the link is opened |
| Send verification email | sent | The Authentication Service accepted the verification request | Verification sent notice with Resend verification email and guidance to open the email link |
| Send verification email | error | Verification email could not be sent | Inline error with retry; no account is created |
| Send verification email | offline | No connection when sending the verification email | Send action disabled until reconnected |
| Resend verification email | error | Verification email could not be resent | Inline error with retry; the previous link remains invalid and no account is created |
| Resend verification email | throttled | Resend cooldown is still active | Remaining cooldown shown and resend disabled until it expires |
| Locale field (Text field) | error | The locale tag is empty or malformed | Inline error with retry and no account creation |
| Age confirmation (Checkbox) | underage | The visitor confirms they are under 18 | Message that Envoy is only for adults; create-account action stays disabled |
| Legal document (Modal) | error | The legal document text cannot be loaded | Inline error with retry inside the modal |
