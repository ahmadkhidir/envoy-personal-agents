## Flow 6: Manage account and safety

**Persona:** Elena
**Entry Point:** Settings
**Outcome:** Elena updates account details, submits a privacy request, manages a payment method, unblocks an owner, or changes account lifecycle from self-service screens.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Settings]) --> Choose{Inline: Choose account task?}
    Choose -- Profile --> ProfileChoice{Inline: Change email or save profile details?}
    ProfileChoice -- Save details --> SaveProfile[API: Save display name or locale under FEAT-014]
    SaveProfile --> Settings[Screen: Settings]
    ProfileChoice -- Change email --> EmailChange[API: Send verification code to pending email]
    EmailChange --> EmailVerified{API: Verification completed?}
    EmailVerified -- Yes --> SaveProfile
    EmailVerified -- No --> EmailRetry[Inline: Keep old email and show verification retry]
    EmailRetry --> Settings
    Choose -- Privacy --> PrivacyChoice{Inline: Submit privacy request, download export, or view legal documents?}
    PrivacyChoice -- Request --> RequestExists{API: Open request of same type exists?}
    RequestExists -- Yes --> ShowExisting[Inline: Show existing open request and create no duplicate]
    ShowExisting --> Settings
    RequestExists -- No --> PrivacyAPI[API: Create PrivacyRequest with status open]
    PrivacyAPI --> Settings
    PrivacyChoice -- Correction --> PrivacyAPI
    PrivacyChoice -- Download export --> ExportCheck{API: Completed export available?}
    ExportCheck -- Yes --> DownloadAPI[API: Deliver completed export]
    DownloadAPI --> Settings
    ExportCheck -- No --> ExportUnavailable[Inline: Show download unavailable with retry]
    ExportUnavailable --> Settings
    PrivacyChoice -- Legal --> LegalDoc[Overlay: Legal document]
    LegalDoc --> Settings
    Choose -- Security --> SecurityChoice{Inline: Update MFA, change credential, or revoke session?}
    SecurityChoice -- MFA --> MfaAPI[API: Save Core Service MFA setting]
    MfaAPI --> Settings
    SecurityChoice -- Credential --> CredentialAPI[API: Update credential through Authentication Service and revoke other sessions]
    CredentialAPI --> Settings
    SecurityChoice -- Session --> SessionAPI[API: Revoke selected session]
    SessionAPI --> Settings
    Choose -- Safety --> Safety[Screen: Safety & Help]
    Safety --> SafetyChoice{Inline: Unblock owner or review report history?}
    SafetyChoice -- Unblock --> UnblockAPI[API: Clear block under FEAT-011]
    UnblockAPI --> Safety
    SafetyChoice -- Review --> Safety
    Choose -- Payments --> Payments[Screen: Payment Methods]
    Payments --> PaymentAction{Inline: Add, set default, remove, or view purchase history?}
    PaymentAction -- Add --> ConnectPayment[API: Authorize payment method and save provider reference]
    ConnectPayment --> Payments
    PaymentAction -- Set default --> DefaultPayment[API: Set default active payment method]
    DefaultPayment --> Payments
    PaymentAction -- Remove --> RemoveConfirm[Overlay: Remove payment method confirmation]
    RemoveConfirm --> RemoveDecision{Inline: Confirm or cancel removal?}
    RemoveDecision -- Cancel --> Payments
    RemoveDecision -- Confirm --> RemoveCheck{API: Was the removed method default with another active method?}
    RemoveCheck -- Yes --> NewDefault[Inline: Prompt owner to choose a replacement default before another purchase]
    NewDefault --> Payments
    RemoveCheck -- No --> RemovePayment[API: Revoke payment method reference]
    RemovePayment --> Payments
    PaymentAction -- View history --> ViewHistory[API: Open Action Log with the purchase preset]
    ViewHistory --> LogView([Screen: Action Log])
    Choose -- Account lifecycle --> LifecycleChoice{Inline: Deactivate, delete, or sign out?}
    LifecycleChoice -- Deactivate --> DeactivateConfirm[Overlay: Deactivate account confirmation]
    DeactivateConfirm --> DeactivateDecision{Inline: Confirm or cancel deactivation?}
    DeactivateDecision -- Cancel --> Settings
    DeactivateDecision -- Confirm --> DeactivateAPI[API: Deactivate account, stop agent actions, and sign out]
    LifecycleChoice -- Delete --> DeleteConfirm[Overlay: Delete account confirmation]
    DeleteConfirm --> DeleteDecision{Inline: Confirm or cancel deletion?}
    DeleteDecision -- Cancel --> Settings
    DeleteDecision -- Confirm --> DeleteAPI[API: Delete account and sign out under NFR retention]
    LifecycleChoice -- Sign out --> SignOutAPI[API: Revoke session and device push registration]
    DeactivateAPI --> SignIn([Screen: Sign In])
    DeleteAPI --> SignIn
    SignOutAPI --> SignIn
    SignIn --> SignInChoice{Inline: Account deactivated?}
    SignInChoice -- Yes --> ReactivateNotice[Inline: Show Reactivation notice and Reactivate account]
    ReactivateNotice --> ReactivateAPI[API: Reactivate account and open Owner Sessions]
    ReactivateAPI --> OwnerSessions([Screen: Owner Sessions])
    SignInChoice -- No --> OwnerSessions
    Settings --> Done([Screen: Settings])
```

### Walkthrough

**Happy path:**

1. `Settings` shows profile fields, email, legal documents, privacy requests, account lifecycle actions, and links to Safety & Help and Payment Methods.
2. User edits display name or locale and saves.
3. System saves the change under FEAT-014 and keeps it visible in Settings.
4. User requests a data export.
5. System creates a PrivacyRequest with status open and shows it in the request list.
6. User opens `Safety & Help` and unblocks a previously blocked owner.
7. System clears the block under FEAT-011; consent is still required before agent contact resumes.
8. User sees the updated account and safety state.

**Alternate path A: New email verification fails.** At step 2, when the owner changes email instead of saving profile details, `Settings` keeps the old email and shows verification retry until verification completes, returning to step 1.

**Alternate path B: Privacy request is duplicated.** At step 4, the existing open request is shown and no duplicate is created, returning to step 1.

**Alternate path C: Owner opens a legal document.** At step 4, choosing a legal document opens `Legal document` showing the accepted version and closes back to `Settings`, returning to step 1.

**Alternate path D: Owner cancels account deletion.** At step 1, `Delete account confirmation` closes without changing the account and `Settings` stays shown.

**Alternate path E: Owner removes a payment method.** At step 1, `Payment Methods` opens `Remove payment method confirmation`; cancelling keeps the method unchanged, and confirming removes it, leaving the empty state and keeping purchases unavailable until Add payment method when it was the only active method, returning to step 1.

**Alternate path F: Owner deactivates and reactivates the account.** At step 1, confirming `Deactivate account confirmation` deactivates the account and signs the owner out; signing in again shows the Reactivation notice and Reactivate account restores the account and opens `Owner Sessions`.

**Alternate path G: Owner signs out.** At step 1, sign-out revokes the active session and device push registration, opens `Sign In`, and an active account continues to `Owner Sessions`.

**Alternate path H: Owner downloads a completed export.** At step 4, a completed export request shows Download data export and delivers the export, returning to step 1.

**Alternate path I: Owner cancels deactivation confirmation.** At step 1, `Deactivate account confirmation` closes without changing the account and the account stays active in `Settings`.

**Alternate path J: Owner opens purchase history.** At step 1, `Payment Methods` opens `Action Log` with the purchase preset active; purchase results appear filtered and clearing the preset restores all entries.

**Alternate path K: Export download is unavailable.** At step 4, `Settings` shows an inline download error with retry, the request status remains completed, and no export is delivered, returning to step 1.

**Alternate path L: Owner adds or defaults a payment method.** At step 1, `Payment Methods` saves the provider-authorized method or new default and purchases use the new state under FEAT-008; the list updates in place, returning to step 1.

**Alternate path M: Removed default payment method requires a replacement.** At step 1, removing the default method when another active method exists through `Remove payment method confirmation` asks the owner to choose a new default from remaining active methods before another purchase runs, returning to step 1.

**Alternate path N: Owner changes account security.** At step 1, `Settings` saves the Core Service MFA setting, changes the sign-in credential through the Authentication Service while revoking other active sessions, or revokes a selected active session; each result stays visible in `Settings`, returning to step 1.

**Alternate path O: Owner reviews report history.** At step 6, choosing report history in `Safety & Help` keeps the safety screen showing report status and blocked owners, returning to step 1.

**Alternate path P: Owner deletes the account.** At step 1, confirming `Delete account confirmation` deletes the account and signs the owner out to `Sign In` under NFR retention.

**Alternate path Q: Owner submits a correction privacy request.** At step 4, choosing correction submits a correction PrivacyRequest with status open and shows it in the request list, returning to step 1.

**Offline and server error:** Profile saves, email changes, privacy requests, account lifecycle changes, payment-method changes, and unblocking require connectivity. Cached settings remain readable, edits are not saved offline, and server errors show an inline retry without creating duplicate requests or repeated account changes.
