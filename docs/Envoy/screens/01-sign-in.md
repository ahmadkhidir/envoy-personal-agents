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
| Sign-in form | Form | Collects existing owner sign-in details, shows the First personal agent route illustration, authenticates through the Authentication Service, handles the second-factor email code challenge when required, and shows inline retry and offline outcomes | All | Primary | `READ[Account(email, mfaEnabled, status)]; WRITE[Account(email)]; READ[Screen state]` |
| Account access navigation | Navigation | Opens Sign Up for a visitor with no account and Recover Access for an owner who cannot sign in | All | Secondary | `Static` |
| Legal re-acceptance | Content | Shows when an accepted legal document version is no longer current, offers reading the updated document and accepting the current version, and pauses sign-in until acceptance | All | Secondary | `READ[LegalAcceptance(documentType, documentVersion, acceptedAt), LegalDocument(documentType, version, title)]; WRITE[LegalAcceptance(accountId, documentType, documentVersion, acceptedAt)]` |
| Legal document | Overlay | Shows the updated legal document title and full text when opened from Legal re-acceptance; blocks until closed or dismissed and closes back to Sign In | All | Secondary | `READ[LegalDocument(title, bodyText)]` |
| Reactivation notice | Content | Explains a deactivated account after identity verification and offers reactivation, opening Owner Sessions when it succeeds | All | Secondary | `READ[Account(status)]; WRITE[Account(status, updatedAt)]` |
| Provisioning status | Content | Shows whether authentication and personal agent provisioning completed | All | — | `READ[PersonalAgent(status)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Sign-in request is in progress | Disabled form with a progress indicator |
| Screen | error | Sign-in request failed | Inline error with retry and no duplicate personal agent is created |
| Screen | offline | No connection | Sign-in and recovery actions disabled with an offline message |
| Screen | reauth | A deep link or expired session requires sign-in | Sign-in form with a notice naming the destination that opens after authentication |
| Sign-in form | mfaError | The second-factor code is rejected | Inline error with retry inside the challenge |
| Legal re-acceptance | empty | No accepted legal document version is out of date | Notice is not shown and sign-in continues normally |
| Legal re-acceptance | pending | An accepted legal document version is no longer current | Notice naming the document with actions to view and accept it; sign-in does not continue until accepted |
| Legal re-acceptance | error | Legal acceptance failed to save | Inline error with retry; sign-in stays paused |
| Legal document | loading | The updated legal document text is being fetched | Progress indicator inside the overlay; acceptance stays paused |
| Legal document | error | The updated legal document text failed to load | Inline error with retry inside the overlay; acceptance stays paused |
| Legal document | offline | No connection when loading the updated legal document | Cached title appears when available and retry waits for reconnection; acceptance stays paused |
| Reactivation notice | deactivated | Identity assertion matches a deactivated account | Notice explaining the account is deactivated with a reactivation action |
| Reactivation notice | error | Reactivation failed | Inline error with retry; the account stays deactivated |
