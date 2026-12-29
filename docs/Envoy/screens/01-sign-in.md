## Screen 1: Sign In

**Route:** `/sign-in`
**Device Classes:** All
**Purpose:** Authenticate an existing owner through the Authentication Service, including second-factor, recovery, legal re-acceptance, and reactivation paths, and direct a visitor with no account to Sign Up.
**Visual Focus:** Sign-in form
**Design note:** The first personal agent route illustration owns the welcome moment above the form; composition and spacing remain open.
**Entry Points:** [Sign Up](10-sign-up.md), [Settings](13-settings.md), [Recover Access](17-recover-access.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Sign Up](10-sign-up.md), [Recover Access](17-recover-access.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| First personal agent route | Show an existing owner who has not signed in that one personal agent acts only inside owner-set rules, and point to the Continue action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Sign-in form (Card) | Container | Collects existing owner sign-in details and shows the First personal agent route illustration | All | Secondary | `WRITE[Account(email)]` |
| Continue | Action | Authenticates the owner through the Authentication Service, exchanges the identity assertion with the Core Service, and opens their provisioned personal agent | All | Primary | `WRITE[Account(email)]` |
| Create account link (Link) | Navigation | Opens Sign Up for a visitor with no account | All | Secondary | `Static` |
| Forgot access action (Link) | Navigation | Opens Recover Access for an owner who cannot sign in | All | Tertiary | `Static` |
| MFA challenge (Card) | Input | Collects the second-factor email code when the Core Service requires it | All | Secondary | `READ[Screen state]` |
| Verify MFA | Action | Submits the second-factor code to the Core Service to finish authentication | All | Secondary | `READ[Screen state]` |
| Legal re-acceptance notice (Card) | Display | Shows when an accepted legal document version is no longer current and must be read and accepted before continuing | All | Secondary | `READ[LegalAcceptance(documentType, documentVersion, acceptedAt), LegalDocument(documentType, version, title)]` |
| View updated legal document | Action | Opens the updated legal document for reading before acceptance | All | Secondary | `READ[LegalDocument(documentType, version, title)]` |
| Legal document (Modal) | Overlay | Shows the updated legal document title and full text and closes back to Sign In | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Accept updated legal document | Action | Records acceptance of the current legal document version and continues sign-in | All | Secondary | `WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Reactivation notice (Card) | Display | Explains a deactivated account and offers reactivation after sign-in | All | Secondary | `READ[Account(status)]` |
| Reactivate account | Action | Restores the deactivated account to active and opens Owner Sessions | All | Secondary | `WRITE[Account(status, updatedAt)]` |
| Provisioning status | Display | Shows whether authentication and provisioning completed | All | — | `READ[PersonalAgent(status)]` |
| Sign-in feedback (Snackbar) | Feedback | Shows authentication, MFA, recovery, legal, reactivation, provisioning, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Authentication, MFA, or provisioning is in progress | Disabled form with a progress indicator |
| Screen | empty | No authenticated owner yet | First personal agent route illustration with the sign-in form |
| Screen | error | Authentication, MFA, recovery, or provisioning failed | Inline error with retry; no duplicate personal agent is created |
| Screen | offline | No connection | Sign-in and recovery actions disabled with an offline message |
| Screen | reauth | A deep link or expired session requires sign-in | Sign-in form with a notice naming the destination that opens after authentication |
| MFA challenge (Card) | error | The second-factor code is rejected | Inline error with retry inside the challenge |
| Legal re-acceptance notice (Card) | pending | An accepted legal document version is no longer current | Notice naming the document, the View updated legal document action, and the Accept updated legal document action; sign-in does not continue until accepted |
| Legal document (Modal) | error | The updated legal document text failed to load | Inline error with retry inside the modal; acceptance stays paused |
| Accept updated legal document | error | Legal acceptance failed to save | Inline error with retry; sign-in stays paused |
| Reactivation notice (Card) | deactivated | Identity assertion matches a deactivated account | Notice explaining the account is deactivated and the Reactivate account action |
| Reactivate account | error | Reactivation failed | Inline error with retry; the account stays deactivated |
| Sign-in feedback (Snackbar) | error | Recovery email cannot be sent | Inline error naming the recovery failure and retry |
