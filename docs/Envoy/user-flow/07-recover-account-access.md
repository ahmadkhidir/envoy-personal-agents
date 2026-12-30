## Flow 7: Recover account access

**Persona:** Maya
**Entry Point:** Sign In
**Outcome:** Maya requests a password reset through the Authentication Service and returns to Sign In able to authenticate.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Sign In]) --> Forgot[Inline: Tap Forgot access]
    Forgot --> Recover[Screen: Recover Access]
    Recover --> Email[Inline: Enter account email]
    Email --> Throttle{Inline: Recovery attempts within limit?}
    Throttle -- No --> Throttled[Inline: Show cooldown or lockout with retry-after time]
    Throttled --> Recover
    Throttle -- Yes --> SendReset[API: Request password reset email through Authentication Service]
    SendReset --> Sent{API: Request accepted?}
    Sent -- No --> SendError[Inline: Show send error with retry]
    SendError --> Email
    Sent -- Yes --> AccountMatch{API: Email matches an account?}
    AccountMatch -- No --> SentNotice[Inline: Show same confirmation whether or not account exists]
    AccountMatch -- Yes --> SentNotice
    SentNotice --> ResetLink[Inline: Open reset message and set new credential through Authentication Service]
    ResetLink --> ResetDone{API: Password reset completed?}
    ResetDone -- No --> ResetError[Inline: Show reset error and retry path]
    ResetError --> ResetLink
    ResetDone -- Yes --> Revoke[API: Core Service revokes existing sessions and device registrations]
    Revoke --> Revoked{API: Session and device revocation completed?}
    Revoked -- No --> RevokeRetry[Inline: Show retry on next authentication while keeping reset recorded]
    RevokeRetry --> Done([Screen: Sign In])
    Revoked -- Yes --> Done
```

### Walkthrough

**Happy path:**

1. `Sign In` shows the sign-in form and the Forgot access action.
2. User taps Forgot access; `Recover Access` opens with the recovery email field.
3. User enters the account email and requests a recovery email.
4. System shows the same confirmation whether or not the email matches an account; when an account exists the Authentication Service sends a password reset message.
5. User opens the reset message and completes a password reset with the Authentication Service.
6. Core Service receives reset completion, revokes existing AccountSession and DeviceRegistration records, and emits EVT-021 under FEAT-014.
7. Owner returns to `Sign In` and authenticates with the new credential.

**Alternate path A: Recovery email delivery fails.** At step 3, `Recover Access` keeps the email field shown with an inline error and retry; no reset message is sent, returning to step 3.

**Alternate path B: Email matches no account.** At step 4, the same confirmation is shown and no reset message is sent; the owner is not told the account does not exist, returning to step 4.

**Alternate path C: Reset link is expired or reset fails.** At step 5, the Authentication Service reports the invalid link or reset error and offers retry; the owner can return to `Recover Access` and request a new recovery email, the existing credential stays unchanged, and `Sign In` stays reachable through the Back to sign in link, returning to step 5.

**Alternate path D: Session revocation fails after reset.** At step 6, the Core Service keeps the reset completion recorded, shows an inline retry on next authentication, and revokes existing sessions and device registrations before opening Owner Sessions, returning to step 7.

**Alternate path E: Recovery attempts are throttled or locked.** At step 3, `Recover Access` shows cooldown or lockout with retry-after time and disables the affected action until it expires, returning to step 3.

**Offline and server error:** Sending the recovery email and requesting a new reset message require connectivity. The form remains readable, its actions are disabled offline, and server errors show an inline retry without changing the credential.
