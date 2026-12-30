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
| Recovery form | Form | Collects the account email, shows the Recover access route illustration, requests a password reset email through the Authentication Service with the same confirmation whether or not an account exists, resends a message and invalidates the previous link, and handles offline, delivery error, and throttled outcomes inline | All | Primary | `READ[Screen state]` |
| Sign-in navigation | Navigation | Returns to Sign In without changing the account | All | Tertiary | `Static` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Recovery email request is in progress | Disabled form with a progress indicator |
| Screen | error | Recovery request failed | Inline error with retry; no credential changes |
| Screen | offline | No connection | Form readable; recovery actions disabled |
| Recovery form | sent | Recovery request accepted, whether or not the email matches an account | Message that if an account exists for the email, the Authentication Service sent a password reset message; guidance to return to Sign In after completing the reset |
| Recovery form | sendError | Recovery email could not be sent because of a delivery or server failure | Inline error with retry; no reset message is sent |
| Recovery form | throttled | Too many recovery requests were made in a short period | Cooldown time shown and send action disabled until it expires |
| Recovery form | resendError | Recovery email could not be resent | Inline error with retry; the previous reset link remains invalid |
| Recovery form | resendThrottled | Resend request cooldown is still active | Remaining cooldown shown and resend disabled until it expires |
| Sign-in navigation | offline | No connection when returning to Sign In | Link remains available because Sign In opens from cached navigation |
