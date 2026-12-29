## Screen 17: Recover Access

**Route:** `/recover-access`
**Device Classes:** All
**Purpose:** Let an owner who cannot sign in request a password reset through the Authentication Service and return to Sign In after access is restored.
**Visual Focus:** Recovery form
**Design note:** The recovery form owns the screen; a short note points back to Sign In.
**Entry Points:** [Sign In](01-sign-in.md)
**Exit Points:** [Sign In](01-sign-in.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| Recover access route | Show an owner who cannot sign in that recovery restores access to their personal agent, and point to the Send recovery email action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| Recovery form (Card) | Container | Collects the account email and shows the Recover access route illustration | All | Secondary | `READ[Screen state]` |
| Recovery email (Text field) | Input | Collects the account email address | All | Secondary | `READ[Account(email)]` |
| Send recovery email | Action | Requests a password reset email through the Authentication Service and confirms generically without revealing whether an account exists | All | Primary | `READ[Account(email)]` |
| Resend recovery email | Action | Resends the Authentication Service password reset message and invalidates the previous link | All | Secondary | `READ[Screen state]` |
| Back to sign in link (Link) | Navigation | Returns to Sign In without changing the account | All | Tertiary | `Static` |
| Recover feedback (Snackbar) | Feedback | Shows send, resend, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Recovery email request is in progress | Disabled form with a progress indicator |
| Screen | empty | No recovery has started yet | Recover access route illustration with the recovery email field |
| Screen | error | Recovery send or resend failed | Inline error with retry; no credential changes |
| Screen | offline | No connection | Form readable; recovery actions disabled |
| Send recovery email | sent | Recovery request accepted, whether or not the email matches an account | Message that if an account exists for the email, the Authentication Service sent a password reset message; guidance to return to Sign In after completing the reset |
| Send recovery email | error | Recovery email could not be sent because of a delivery or server failure | Inline error with retry; no reset message is sent |
| Send recovery email | throttled | Too many recovery requests were made in a short period | Cooldown time shown and send action disabled until it expires |
| Resend recovery email | error | Recovery email could not be resent | Inline error with retry; the previous reset link remains invalid |
| Resend recovery email | throttled | Resend request cooldown is still active | Remaining cooldown shown and resend disabled until it expires |
| Back to sign in link (Link) | offline | No connection when returning to Sign In | Link remains available because Sign In opens from cached navigation |
