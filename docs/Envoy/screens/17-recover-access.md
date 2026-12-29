## Screen 17: Recover Access

**Route:** `/recover-access`
**Device Classes:** All
**Purpose:** Let an owner who cannot sign in recover access by email code and set a new sign-in credential.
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
| Recovery form (Card) | Container | Collects the account email, recovery code, and new credential and shows the Recover access route illustration | All | Secondary | `READ[Screen state]` |
| Recovery email (Text field) | Input | Collects the account email address | All | Secondary | `READ[Account(email)]` |
| Send recovery email | Action | Requests a recovery code for the entered email and confirms generically without revealing whether an account exists | All | Primary | `READ[Account(email)]` |
| Resend recovery code | Action | Resends a recovery code to the same email and invalidates the previous code | All | Secondary | `READ[Screen state]` |
| Back to sign in link (Link) | Navigation | Returns to Sign In without changing the credential | All | Tertiary | `Static` |
| Recovery code (Text field) | Input | Collects the recovery code sent to the account email | All | Secondary | `READ[Screen state]` |
| Verify code | Action | Verifies the recovery code and reveals the new-credential field | All | Secondary | `READ[Screen state]` |
| New credential (Text field) | Input | Collects the new sign-in credential | All | Secondary | `READ[Screen state]` |
| Save new credential | Action | Saves the new credential through the account authentication method and revokes existing sessions and device registrations under NFR-017 | All | Secondary | `WRITE[DeviceRegistration(status)]` |
| Recover feedback (Snackbar) | Feedback | Shows send, verification, save, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Recovery request, code verification, or credential save is in progress | Disabled form with a progress indicator |
| Screen | empty | No recovery has started yet | Recover access route illustration with the recovery email field |
| Screen | error | Recovery send, verification, or save failed | Inline error with retry; no credential changes |
| Screen | offline | No connection | Form readable; recovery actions disabled |
| Send recovery email | sent | Recovery request accepted, whether or not the email matches an account | Message that if an account exists for the email, a recovery code was sent; recovery-code field shown |
| Send recovery email | error | Recovery email could not be sent because of a delivery or server failure | Inline error with retry; no code is accepted |
| Send recovery email | throttled | Too many recovery requests were made in a short period | Cooldown time shown and send action disabled until it expires |
| Resend recovery code | error | Recovery email could not be resent | Inline error with retry; the previous code remains invalid and no new code is accepted |
| Resend recovery code | throttled | Resend request cooldown is still active | Remaining cooldown shown and resend disabled until it expires |
| Recovery code (Text field) | error | The recovery code is wrong or expired | Inline error with retry; new-credential field stays hidden |
| Recovery code (Text field) | locked | Too many wrong recovery codes were submitted | Lockout message with retry-after time and contact support path; verify disabled until it expires |
| New credential (Text field) | error | The new credential is empty or rejected | Inline error with retry; existing credential stays |
| Save new credential | error | Credential update failed | Inline error with retry; Sign In stays reachable |
