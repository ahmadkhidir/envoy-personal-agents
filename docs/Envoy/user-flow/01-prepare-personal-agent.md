## Flow 1: Prepare personal agent

**Persona:** Maya
**Entry Point:** Sign Up
**Outcome:** Maya has a verified account, accepted legal documents, completed onboarding, exactly one personal agent, reviewed owner profile, controls, and confirmed memory, linked optional payment methods and connected accounts, and at least one consenting mutual friend eligible for agent contact.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Sign Up]) --> Existing{Inline: Already has an account?}
    Existing -- Yes --> SignIn[Screen: Sign In]
    Existing -- No --> SignUpForm[Screen: Sign Up]
    SignUpForm --> Verify{API: Email verified through Authentication Service?}
    Verify -- No --> VerifyRetry[Inline: Show verification pending with retry and resend]
    VerifyRetry --> SignUpForm
    Verify -- Yes --> LegalOkay{Inline: Age confirmed and legal documents accepted?}
    LegalOkay -- No --> LegalMissing[Inline: Show missing age or legal confirmations]
    LegalMissing --> SignUpForm
    LegalOkay -- Yes --> Provision[API: Submit identity assertion, create account, and provision exactly one personal agent]
    SignIn --> OnboardingDone{Inline: Onboarding completed?}
    OnboardingDone -- Yes --> Ready([Screen: Owner Sessions])
    OnboardingDone -- No --> Onboarding[Screen: Onboarding]
    Provision --> Onboarding
    Onboarding --> SetupChoice{Inline: Start setup checklist or continue to Owner Sessions?}
    SetupChoice -- Continue --> Ready
    SetupChoice -- Start setup --> Controls[Screen: Agent Controls]
    Controls --> Profile[Screen: Owner Profile]
    Profile --> SetProfile[Inline: Save availability, preferences, and boundaries]
    SetProfile --> SetControls[Inline: Set policy by category and relationship or group, and response design]
    SetControls --> ControlsComplete{Inline: Controls complete and conflict-free?}
    ControlsComplete -- No --> ControlErrors[Inline: Show missing or conflicting controls]
    ControlErrors --> Controls
    ControlsComplete -- Yes --> Memory[Screen: Memory]
    Memory --> ReviewMemory[Inline: Review, correct, delete, or add confirmed memory]
    ReviewMemory --> Payments[Screen: Payment Methods]
    Payments --> PaymentChoice{Inline: Connect a payment method now?}
    PaymentChoice -- Yes --> ConnectPayment[Inline: Connect payment method through provider authorization]
    PaymentChoice -- No --> Connections[Screen: Friend Connections]
    ConnectPayment --> Connections
    Connections --> Consent[Inline: Invite a mutual friend by exact email or accept an invitation]
    Consent --> ConsentGiven{Inline: Other owner consents to personal agent contact?}
    ConsentGiven -- No --> Pending[Inline: Show invitation pending or declined]
    Pending --> Connections
    ConsentGiven -- Yes --> GroupChoice{Inline: Create a friend group now?}
    GroupChoice -- Yes --> CreateGroup[Inline: Create friend group and add consenting mutual friends]
    CreateGroup --> Ready
    GroupChoice -- No --> Ready
```

### Walkthrough

**Happy path:**

1. `Sign Up` shows the account form for a visitor with no account.
2. User enters email, display name, and locale, creates an identity with the Authentication Service, and opens the verification link sent to the email.
3. User confirms they are 18 or older and accepts Terms, Privacy, and AI disclosure documents.
4. The Mobile App submits the verified identity assertion with profile, age, legal acceptances, and device details to the Core Service; the Core Service verifies it, creates the account, records legal acceptances, and provisions exactly one personal agent under FEAT-001.
5. `Onboarding` shows the agent disclosure notice and a setup checklist.
6. User starts setup and opens `Agent Controls`.
7. `Owner Profile` collects availability, preferences, and boundaries.
8. `Agent Controls` collects policy by action category, scope (including all friends), and effect, response design, and optional connected email or calendar accounts.
9. System applies FEAT-006: missing permission denies the action, the narrower rule wins a conflict, and the owner sees conflict warnings before saving.
10. `Memory` shows confirmed memory or an empty state; owner reviews, corrects, deletes, or adds details under FEAT-010.
11. `Payment Methods` lets the owner connect a payment method through the provider authorization flow or skip it.
12. `Friend Connections` shows mutual-friend invitation, consent, and friend-group states.
13. User invites a mutual friend by exact email or accepts an invitation. The server resolves the email to the holding account under FEAT-002; each owner consents only for themselves.
14. User optionally creates a friend group from consenting mutual friendships.
15. User lands on `Owner Sessions` ready for a first goal.

**Alternate path A: Visitor already has an account.** At step 1, `Sign In` signs the existing owner in without creating another account or personal agent.

**Alternate path B: Returning owner onboarding status differs.** At step 1, after sign-in, `Onboarding` opens when onboarding is incomplete; `Owner Sessions` opens when onboarding is complete.

**Alternate path C: Email verification fails.** At step 2, `Sign Up` keeps the form visible and shows verification pending with retry; Resend verification email requests a new message through the Authentication Service and no account is created until the email link is opened, returning to step 2.

**Alternate path D: Age or legal confirmation is missing.** At step 3, `Sign Up` shows the missing confirmation and creates no account, returning to step 3.

**Alternate path E: Owner continues before finishing setup.** At step 5, `Owner Sessions` opens with onboarding completed and recorded, and the setup checklist stays reopenable from `Settings`.

**Alternate path F: Controls are incomplete or conflicting.** At step 8, `Agent Controls` shows the missing or conflicting controls inline, returning to step 8.

**Alternate path G: Owner skips payment methods.** At step 11, `Payment Methods` leaves the list empty and the user continues to step 12; purchase actions stay unavailable until a method is connected.

**Alternate path H: The other owner does not consent.** At step 13, `Friend Connections` shows the invitation pending or declined inline, returning to step 12.

**Alternate path I: Maya skips friend-group creation.** At step 14, `Friend Connections` leaves groups unchanged, and the user sees `Owner Sessions` ready.

**Offline and server error:** Authentication Service verification, account creation, legal acceptance, provisioning, profile saves, control saves, account connection changes, memory changes, payment-method changes, consent changes, and friend-group saves require connectivity. Cached screens remain readable, edits are not saved offline, and server errors show an inline retry without creating a duplicate account, personal agent, payment reference, or consent record.
