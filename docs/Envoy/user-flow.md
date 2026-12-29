## Flow Inventory

All flows are consumer mobile flows.

| # | Flow Name | Persona | Entry Point | Outcome | Related Features |
|---|---|---|---|---|---|
| 1 | Prepare personal agent | Maya | Sign Up | New owner account verified, legal documents accepted, onboarding completed, personal agent provisioned, profile, controls, memory, payment methods, and chosen connected accounts reviewed, and at least one consenting friend eligible | `FEAT-012`, `FEAT-001`, `FEAT-002`, `FEAT-006`, `FEAT-008`, `FEAT-010`, `FEAT-014` |
| 2 | Direct personal agent | Maya | Owner Sessions | Friend-thread proposal sent for each invited owner's joining confirmation | `FEAT-003`, `FEAT-004`, `FEAT-010` |
| 3 | Coordinate confirmed friend thread | Jonas | Friend Connections | Plan confirmed, escalated, or taken over by its owner | `FEAT-004`, `FEAT-005`, `FEAT-011` |
| 4 | Approve and inspect connected action | Elena | Approvals | Connected action completed, denied, failed, or undone, with the outcome in the action log | `FEAT-007`, `FEAT-008`, `FEAT-009` |
| 5 | Review activity notifications | Maya | Notifications | Notification opened, its source screen handled, and the notification marked read | `FEAT-013` |
| 6 | Manage account and safety | Elena | Settings | Owner profile, privacy request, payment method, blocked list, or account lifecycle updated | `FEAT-014`, `FEAT-006`, `FEAT-008`, `FEAT-011` |
| 7 | Recover account access | Maya | Sign In | Owner requests a password reset through the Authentication Service and returns to Sign In after reset completes | `FEAT-014` |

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
    OnboardingDone -- No --> Onboarding
    Provision --> Onboarding[Screen: Onboarding]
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
4. Mobile App submits the verified identity assertion with profile, age, legal acceptances, and device details to the Core Service; the Core Service verifies it, creates the account, records legal acceptances, and provisions exactly one personal agent under FEAT-001.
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

**Alternate path A: Visitor already has an account.** At step 1, `Sign In` signs the existing owner in; `Owner Sessions` opens when onboarding is complete and `Onboarding` opens when it is not, without creating another account or personal agent.

**Alternate path B: Email verification fails.** At step 2, `Sign Up` keeps the form visible and shows verification pending with retry; Resend verification email requests a new message through the Authentication Service and no account is created until the email link is opened.

**Alternate path C: Age or legal confirmation is missing.** At step 3, `Sign Up` shows the missing confirmation and creates no account.

**Alternate path D: Owner continues before finishing setup.** At step 5, `Owner Sessions` opens with onboarding completed and recorded, and the setup checklist stays reopenable from Settings.

**Alternate path E: Controls are incomplete or conflicting.** At step 8, `Agent Controls` shows the missing or conflicting controls inline, and the user returns to step 8.

**Alternate path F: Owner skips payment methods.** At step 11, `Payment Methods` leaves the list empty and the user continues to step 12; purchase actions stay unavailable until a method is connected.

**Alternate path G: The other owner does not consent.** At step 13, `Friend Connections` shows the invitation pending or declined inline, and the user returns to step 12.

**Alternate path H: Maya skips friend-group creation.** At step 14, `Friend Connections` leaves groups unchanged, and the user sees `Owner Sessions` ready.

**Offline and server error:** Authentication Service verification, account creation, legal acceptance, provisioning, profile saves, control saves, account connection changes, memory changes, payment-method changes, consent changes, and friend-group saves require connectivity. Cached screens remain readable, edits are not saved offline, and server errors show an inline retry without creating a duplicate account, personal agent, payment reference, or consent record.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Sign Up | loading, empty, error, offline |
| Sign In | loading, empty, error, offline |
| Onboarding | loading, empty, error, offline |
| Agent Controls | loading, empty, error, offline |
| Owner Profile | loading, empty, error, offline |
| Memory | loading, empty, error, offline |
| Payment Methods | loading, empty, error, offline |
| Friend Connections | loading, empty, error, offline |

## Flow 2: Direct personal agent

**Persona:** Maya
**Entry Point:** Owner Sessions
**Outcome:** Maya's personal agent answers or searches the current session as needed, saves only remembered details Maya confirms, then sends a friend-thread proposal for each invited owner to confirm their own personal agent joining.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Owner Sessions]) --> NewSession[Inline: Start new Owner Session]
    NewSession --> Session[Screen: Owner Session]
    Session --> AskSearch[Inline: Ask what was said in this session]
    AskSearch --> Search[API: Search current Owner Session only]
    Search --> SearchResult[Inline: Show matching current-session messages only]
    SearchResult --> StateGoal[Inline: State a goal that needs a friend]
    StateGoal --> Submit[API: Submit Owner Session turn]
    Submit --> DetailProposed{API: Personal agent proposes a remembered detail?}
    DetailProposed -- No --> Proposal[Sheet: Join Confirmation]
    DetailProposed -- Yes --> MemoryPrompt[Inline: Confirm, correct, or dismiss remembered detail]
    MemoryPrompt --> MemoryChoice{Inline: Owner confirms remembered detail?}
    MemoryChoice -- Confirm --> SaveMemory[API: Save ConfirmedMemory under FEAT-010]
    MemoryChoice -- Dismiss --> Proposal
    SaveMemory --> Proposal
    Proposal --> SendChoice{Inline: Send invitations or cancel?}
    SendChoice -- Cancel --> ProposalDiscarded[Inline: Discard the proposal; no invitation or thread is created]
    ProposalDiscarded --> Session
    SendChoice -- Send invitations --> Present[API: Present joining confirmation to each invited owner]
    Present --> End([Screen: Friend Connections])
```

### Walkthrough

**Happy path:**

1. `Owner Sessions` shows existing sessions or an empty state.
2. User starts a new `Owner Session`.
3. User asks what was said earlier in this session.
4. System searches the current session only under FEAT-003 and returns matching messages from that session.
5. User states a goal that needs a friend.
6. System submits the session turn; the personal agent answers from confirmed memory, profile, policy, and response design.
7. System presents a remembered-detail prompt when the personal agent proposes a detail to carry into later sessions.
8. User confirms the remembered detail, after correcting or dismissing it if needed.
9. System saves the confirmed detail as ConfirmedMemory under FEAT-010; unconfirmed detail is not carried.
10. `Join Confirmation` presents the proposed participants and purpose without sending any message.
11. User sends the proposal invitations; this is the initiating owner's joining confirmation and sends notifications under FEAT-013.
12. System presents joining confirmation separately to each invited owner under FEAT-004; no owner can confirm for another owner.
13. User sees `Friend Connections` with each invitation pending that owner's confirmation.

**Alternate path A: Maya cancels the proposal.** At step 11, `Owner Session` discards the cancelled proposal, no invitation, message, or thread is created, and the user returns to step 3.

**Alternate path B: Maya dismisses the remembered detail.** At step 8, `Owner Session` discards the proposed detail without saving it, and the user continues to step 10.

**Alternate path C: No detail is proposed.** At step 7, `Owner Session` shows no remembered-detail prompt, and the user continues directly to step 10.

**Alternate path D: Owner deletes the session.** At step 1, deleting a session removes it from the list and later session search; the user stays on `Owner Sessions`.

**Offline and server error:** Session search, goal submission, title changes, session deletion, memory confirmation saves, and sending invitations require connectivity. Cached session text remains readable, unsent text stays a local draft, and server errors show an inline retry without sending the proposal twice.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Owner Sessions | loading, empty, error, offline |
| Owner Session | loading, empty, error, offline |
| Join Confirmation | loading, error, offline, expired |

## Flow 3: Coordinate confirmed friend thread

**Persona:** Jonas
**Entry Point:** Friend Connections
**Outcome:** Jonas's personal agent joins only after Jonas confirms it, the confirmed personal agents settle a plan or escalate it, and Jonas can take over, add participants, leave the thread, or use safety controls.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Friend Connections]) --> PendingRow[Inline: Open pending friend thread row]
    PendingRow --> Join[Sheet: Join Confirmation]
    Join --> OwnJoin{Inline: Owner confirms own personal agent joining?}
    OwnJoin -- Decline --> Declined[Inline: Show this personal agent does not join]
    Declined --> EndDeclined([Screen: Friend Connections])
    OwnJoin -- Confirm --> JoinAPI[API: Join personal agents whose owners confirmed]
    JoinAPI --> Thread[Screen: Friend Thread]
    Thread --> AddShortcut[Inline: Tap Add participant or state addition in Owner Session]
    AddShortcut --> AgentProposal[Inline: Personal agent presents add-participant proposal in Owner Session]
    AgentProposal --> AddConfirm{Inline: Owner confirms adding participant?}
    AddConfirm -- Cancel --> Thread
    AddConfirm -- Confirm --> InviteAPI[API: Add participant as invited and notify existing participants]
    InviteAPI --> Thread
    Thread --> LeaveChoice{Inline: Owner leaves thread?}
    LeaveChoice -- Cancel --> Thread
    LeaveChoice -- Confirm --> LeaveAPI[API: Mark participant as left and stop agent messages]
    LeaveAPI --> EndLeft([Screen: Friend Connections])
    Thread --> CloseChoice{Inline: Owner closes thread for every participant?}
    CloseChoice -- Cancel --> Thread
    CloseChoice -- Confirm --> CloseAPI[API: Mark thread closed and stop all personal agents]
    CloseAPI --> EndClosed([Screen: Friend Thread])
    Thread --> SafetyTap[Inline: Tap Report or Block]
    SafetyTap --> SafetySheet[Sheet: Report and Block]
    SafetySheet --> SafetyChoice{Inline: Submit report, block, withdraw consent, or cancel?}
    SafetyChoice -- Cancel --> Thread
    SafetyChoice -- Submit, block, or withdraw --> SafetyAPI[API: Apply safety control under FEAT-011]
    SafetyAPI --> Stopped[Inline: Show personal agent contact stopped]
    Stopped --> EndStopped([Screen: Friend Connections])
    Thread --> Negotiate[API: Exchange permitted availability, preferences, and constraints]
    Negotiate --> Settled{API: Personal agents settle within every owner policy?}
    Settled -- Yes --> Confirmed[Inline: Show confirmed plan with acting personal agents named]
    Confirmed --> EndConfirmed([Screen: Friend Thread])
    Settled -- No --> Escalation[Inline: Show blocking constraint and owner options]
    Escalation --> OwnerChoice{Inline: Approve escalation, take over, or wait?}
    OwnerChoice -- Approve escalation --> Approvals([Screen: Approvals])
    OwnerChoice -- Take over --> Takeover[Inline: Pause personal agent and show owner composition]
    Takeover --> Thread
    OwnerChoice -- Wait --> EndWaiting([Screen: Friend Thread])
```

### Walkthrough

**Happy path:**

1. `Friend Connections` shows Jonas's pending friend thread row with its purpose and participants.
2. User taps Review joining for that pending thread.
3. `Join Confirmation` presents the thread participants and purpose.
4. User confirms only his own personal agent joining.
5. System joins each personal agent whose owner confirmed under FEAT-004; no other owner can confirm for Jonas.
6. `Friend Thread` shows the joined personal agents, the thread purpose, and messages from after Jonas's own joining.
7. User sees the thread with plan status, Report and Block, Leave thread, Close thread, and Add participant available.
8. System exchanges only policy-permitted availability, preferences, and constraints under FEAT-005 and FEAT-006.
9. System marks the plan confirmed only when it fits every participating owner's policy, with every message naming its acting personal agent.
10. User sees the confirmed plan in `Friend Thread`.

**Alternate path A: Jonas declines joining.** At step 4, `Friend Connections` shows his personal agent did not join, and no first message is sent by his personal agent.

**Alternate path B: The personal agents cannot settle.** At step 8, `Friend Thread` shows the blocking constraint inline as needs approval or blocked; approving continues to Flow 4 at `Approvals`, and waiting ends in `Friend Thread` still needing approval.

**Alternate path C: Jonas takes over.** At step 9, `Friend Thread` pauses his personal agent and shows owner composition inline; his personal agent sends no further messages until he returns control.

**Alternate path D: Jonas opens safety controls.** At step 7, Jonas selects a message or the thread and opens `Report and Block`, which lets him cancel back to step 7, or submit a report, block, or withdraw consent; contact then stops under FEAT-011 and the user lands on `Friend Connections`.

**Alternate path E: Jonas adds a participant through his personal agent.** At step 7, Jonas either taps Add participant in `Friend Thread` or states the addition in `Owner Session`. His personal agent presents the add-participant proposal there, with prospective-only access and plan-reopen consequences; Jonas confirms or cancels it, cancelling discards the add-participant proposal, and no invitation is sent before confirmation. On confirmation, the agent adds the consenting mutual friend as invited and notifies existing participants, and the invited owner joins through steps 1 to 5 in `Friend Connections`. The new participant sees only messages after joining, and a confirmed plan reopens to proposed when joining completes.

**Alternate path F: Jonas leaves the thread.** At step 7, Jonas confirms leaving; his participant state becomes left, his personal agent sends and receives no further messages, and `Friend Connections` opens.

**Alternate path G: Jonas closes the thread.** At step 7, Jonas confirms closing the thread for every participant; the thread status becomes closed, all personal agents stop messaging in it, and `Friend Thread` shows the closed state.

**Offline and server error:** Joining, negotiation, takeover changes, leaving, and safety submissions require connectivity. Cached thread text remains readable, no plan is marked confirmed offline, and server errors show an inline retry without duplicating a joining confirmation or safety submission.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Friend Connections | loading, empty, error, offline |
| Join Confirmation | loading, error, offline |
| Friend Thread | loading, empty, error, offline |
| Report and Block | loading, error, offline |

## Flow 4: Approve and inspect connected action

**Persona:** Elena
**Entry Point:** Approvals
**Outcome:** Elena records an approval decision, a permitted connected action completes or fails without unauthorized execution, and the outcome is inspectable and undoable where supported in the action log.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Approvals]) --> OpenRequest[Inline: Open an approval request]
    OpenRequest --> Request[Sheet: Approval Request]
    Request --> Decision{Inline: Owner approves or denies?}
    Decision -- Deny --> DenyAPI[API: Record denial and stop the action]
    DenyAPI --> LogDenied([Screen: Action Log])
    Decision -- Approve --> ApproveAPI[API: Record approval for the exact action]
    ApproveAPI --> Execute[API: Execute permitted connected action under FEAT-008]
    Execute --> Completed{API: Connected action completed?}
    Completed -- No --> Failed[Inline: Show failure reason and retry or manual path]
    Failed --> LogFailed([Screen: Action Log])
    Completed -- Yes --> Log[Screen: Action Log]
    Log --> UndoChoice{Inline: Owner undoes an eligible logged action?}
    UndoChoice -- No --> EndLog([Screen: Action Log])
    UndoChoice -- Yes --> UndoConfirm[Inline: Confirm undo or cancel]
    UndoConfirm -- Cancel --> Log
    UndoConfirm -- Confirm --> UndoAPI[API: Undo where the connected provider supports undo]
    UndoAPI --> UndoOK{API: Undo succeeds?}
    UndoOK -- Yes --> UndoDone[Inline: Append undo outcome to log]
    UndoDone --> EndUndone([Screen: Action Log])
    UndoOK -- No --> UndoUnavailable[Inline: State undo unavailable or failed]
    UndoUnavailable --> Log
```

### Walkthrough

**Happy path:**

1. `Approvals` shows pending approval requests or an empty state.
2. User opens one request.
3. `Approval Request` presents the exact action, counterparty, cost or commitment where applicable, and source session or thread context.
4. User approves the request.
5. System records the approval for that exact action under FEAT-007.
6. System executes the action only when FEAT-006 policy permits it, a default active payment method exists for a purchase, and the recorded approval covers it, under FEAT-008.
7. `Action Log` shows the acting personal agent, where the action happened, what was taken, and the completed result under FEAT-009.
8. User leaves the completed action as is.
9. User sees the completed outcome in `Action Log`.

**Alternate path A: Elena denies the request.** At step 4, `Action Log` records the denial and shows that no action was taken.

**Alternate path B: Execution does not complete.** At step 6, `Action Log` shows the failure reason with a retry or manual path; when no connected account or payment method is available, the manual path opens `Agent Controls` or `Payment Methods`, and an unknown purchase result is not retried automatically.

**Alternate path C: Elena undoes a logged action.** At step 8, the user chooses undo and confirms; `Action Log` appends the undo outcome when the provider supports it, or states inline that undo is unavailable or failed and returns to step 7.

**Alternate path D: Elena cancels undo confirmation.** At step 8, `Action Log` stays unchanged and the user returns to step 7.

**Offline and server error:** Approval decisions, execution, and undo require connectivity. Cached approval and log entries remain readable, no approval or connected action is submitted offline, and server errors show an inline retry without executing the action twice.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Approvals | loading, empty, error, offline |
| Approval Request | loading, error, offline |
| Action Log | loading, empty, error, offline |

## Flow 5: Review activity notifications

**Persona:** Maya
**Entry Point:** Notifications
**Outcome:** Maya opens a notification, lands on the source screen, handles the pending item or outcome, and the notification is marked read.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Notifications]) --> List[Inline: Open the notification list]
    List --> HasUnread{Inline: Unread notification exists?}
    HasUnread -- No --> Empty[Inline: Show empty notification state and mark-all-read unchanged]
    Empty --> DoneEmpty([Screen: Notifications])
    HasUnread -- Yes --> Open[Inline: Open a notification]
    Open --> Mark[API: Mark notification read and resolve source destination]
    Mark --> SourceExists{API: Source record still available?}
    SourceExists -- No --> Missing[Inline: Show source unavailable message]
    Missing --> DoneMissing([Screen: Notifications])
    SourceExists -- Yes --> Kind{Inline: Notification kind?}
    Kind -- Approval request --> Approvals[Screen: Approvals]
    Kind -- Friend invitation or join request --> Friends[Screen: Friend Connections]
    Kind -- Negotiation outcome --> Thread[Screen: Friend Thread]
    Kind -- Action result --> Log[Screen: Action Log]
    Kind -- Safety update --> Safety[Screen: Safety & Help]
    Approvals --> Resolved{Inline: Owner resolves the source item?}
    Resolved -- No --> Defer[Inline: Leave item pending and return to notifications]
    Defer --> List
    Resolved -- Yes --> DoneApproval([Screen: Approvals])
    Friends --> DoneFriends([Screen: Friend Connections])
    Thread --> DoneThread([Screen: Friend Thread])
    Log --> DoneLog([Screen: Action Log])
    Safety --> DoneSafety([Screen: Safety & Help])
```

### Walkthrough

**Happy path:**

1. `Notifications` shows push permission state and notification rows with unread indicator, kind, summary, and time.
2. User opens an unread approval notification.
3. System marks it read, updates the unread badge, and opens `Approvals`.
4. User approves or denies the request under FEAT-007.
5. User sees the decision recorded and the notification stays read.

**Alternate path A: No unread notification exists.** At step 1, `Notifications` shows the empty state and marking all read leaves the list unchanged.

**Alternate path B: Source record was deleted.** At step 3, the notification is marked read and a message states the source is no longer available; the list stays shown.

**Alternate path C: Owner does not resolve the source item.** At step 4, the item stays pending and the owner returns to `Notifications`; the notification remains read while the source screen still shows the pending item.

**Alternate path D: Push permission is denied or push fails.** At step 1, the in-app list still contains every notification and the push permission action opens the device setting path.

**Alternate path E: Safety update notification opens Safety & Help.** At step 2, the owner opens an unread safety update notification; the notification is marked read and `Safety & Help` opens for the related SafetyReport using Notification.safetyReportId, where the owner reviews report status and blocked owners.

**Offline and server error:** Opening and marking a notification read requires connectivity. Cached notifications remain readable, the source screen does not open offline, and server errors show an inline retry without opening the source twice.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Notifications | loading, empty, error, offline |
| Approvals | loading, empty, error, offline |
| Friend Connections | loading, empty, error, offline |
| Friend Thread | loading, empty, error, offline |
| Action Log | loading, empty, error, offline |
| Safety & Help | loading, empty, error, offline |

## Flow 6: Manage account and safety

**Persona:** Elena
**Entry Point:** Settings
**Outcome:** Elena updates account details, submits a privacy request, manages a payment method, unblocks an owner, or changes account lifecycle from self-service screens.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Settings]) --> Choose{Inline: Choose account task?}
    Choose -- Profile --> EditProfile[Inline: Edit display name, email, or locale]
    EditProfile --> SaveProfile[API: Save account change under FEAT-014]
    SaveProfile --> Settings[Screen: Settings]
    Choose -- Privacy --> PrivacyChoice{Inline: Submit privacy request, download export, or view legal documents?}
    PrivacyChoice -- Request --> PrivacyAPI[API: Create PrivacyRequest with status open]
    PrivacyAPI --> Settings
    PrivacyChoice -- Correction --> CorrectionAPI[API: Create correction PrivacyRequest with status open]
    CorrectionAPI --> Settings
    PrivacyChoice -- Download export --> ExportCheck{API: Completed export available?}
    ExportCheck -- Yes --> DownloadAPI[API: Deliver completed export]
    DownloadAPI --> Settings
    ExportCheck -- No --> ExportUnavailable[Inline: Show download unavailable with retry]
    ExportUnavailable --> Settings
    PrivacyChoice -- Legal --> LegalSheet[Sheet: Legal document]
    LegalSheet --> Settings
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
    Payments --> PaymentAction{Inline: Add, set default, or remove payment method?}
    PaymentAction -- Add --> ConnectPayment[API: Authorize payment method and save provider reference]
    ConnectPayment --> Payments
    PaymentAction -- Set default --> DefaultPayment[API: Set default active payment method]
    DefaultPayment --> Payments
    PaymentAction -- Remove --> RemovePayment[API: Revoke payment method reference]
    RemovePayment --> Payments
    PaymentAction -- View history --> ViewHistory[API: Open Action Log with the purchase preset]
    ViewHistory --> LogView([Screen: Action Log])
    Choose -- Account lifecycle --> LifecycleChoice{Inline: Deactivate, delete, or sign out?}
    LifecycleChoice -- Deactivate --> DeactivateConfirm[Sheet: Destructive confirmation]
    DeactivateConfirm -- Confirm --> DeactivateAPI[API: Deactivate account, stop agent actions, and sign out]
    DeactivateConfirm -- Cancel --> Settings
    LifecycleChoice -- Delete --> DeleteConfirm[Sheet: Destructive confirmation]
    DeleteConfirm -- Confirm --> DeleteAPI[API: Delete account and sign out under NFR retention]
    DeleteConfirm -- Cancel --> Settings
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

**Alternate path A: New email verification fails.** At step 2, the old email stays shown and the verification step offers retry.

**Alternate path B: Privacy request is duplicated.** At step 4, the existing open request is shown and no duplicate is created.

**Alternate path C: Owner opens a legal document.** At step 2, `Legal document` modal shows the accepted version and closes back to `Settings`.

**Alternate path D: Owner cancels account deletion.** At step 8, `Destructive confirmation` closes without changing the account and `Settings` stays shown.

**Alternate path E: Owner removes the only payment method.** At step 8, `Payment Methods` shows the empty state and purchases stay unavailable until a method is added.

**Alternate path F: Owner deactivates and reactivates the account.** At step 8, `Destructive confirmation` confirms deactivation and signs the owner out; signing in again shows the Reactivation notice and Reactivate account restores the account and opens `Owner Sessions`.

**Alternate path G: Owner signs out.** At step 8, sign-out revokes the active session and device push registration and opens `Sign In`.

**Alternate path H: Owner downloads a completed export.** At step 4, a completed export request shows the Download data export action and delivers the export.

**Alternate path I: Owner cancels deactivation confirmation.** At step 8, `Destructive confirmation` closes without changing the account and the account stays active in `Settings`.

**Alternate path J: Owner opens purchase history.** At step 8, `Payment Methods` opens `Action Log` with the purchase preset active; purchase results appear filtered and clearing the preset restores all entries.

**Alternate path K: Export download is unavailable.** At step 4, `Settings` shows an inline download error with retry, the request status remains completed, and no export is delivered.

**Alternate path L: Owner adds or defaults a payment method.** At step 8, `Payment Methods` saves the provider-authorized method or new default and purchases use the new state under FEAT-008; the list updates in place.

**Alternate path M: Removed default payment method requires a replacement.** At step 8, `Payment Methods` asks the owner to choose a new default from remaining active methods before another purchase runs; removing the only method shows the empty state.

**Alternate path N: Owner changes account security.** At step 8, `Settings` saves the Core Service MFA setting, changes the sign-in credential through the Authentication Service while revoking other active sessions, or revokes a selected active session; each result stays visible in `Settings`.

**Offline and server error:** Profile saves, email changes, privacy requests, account lifecycle changes, payment-method changes, and unblocking require connectivity. Cached settings remain readable, edits are not saved offline, and server errors show an inline retry without creating duplicate requests or repeated account changes.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Settings | loading, empty, error, offline |
| Safety & Help | loading, empty, error, offline |
| Payment Methods | loading, empty, error, offline |
| Owner Sessions | loading, empty, error, offline |
| Action Log | loading, empty, error, offline |
| Sign In | loading, empty, error, offline |
| Legal document | loading, error, offline |
| Destructive confirmation | error, offline |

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
    Email --> SendReset[API: Request password reset email through Authentication Service]
    SendReset --> Sent{API: Request accepted?}
    Sent -- No --> SendError[Inline: Show send error with retry]
    SendError --> Email
    Sent -- Yes --> SentNotice[Inline: Show same confirmation whether or not account exists]
    SentNotice --> ResetLink[External: Open reset link and set new credential through Authentication Service]
    ResetLink --> ResetDone{API: Password reset completed?}
    ResetDone -- No --> ResetError[Inline: Show reset error and retry path]
    ResetError --> ResetLink
    ResetDone -- Yes --> Revoke[API: Core Service revokes existing sessions and device registrations]
    Revoke --> Done([Screen: Sign In])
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

**Alternate path A: Recovery email delivery fails.** At step 3, `Recover Access` keeps the email field shown with an inline error and retry; no reset message is sent.

**Alternate path B: Email matches no account.** At step 4, the same confirmation is shown and no reset message is sent; the owner is not told the account does not exist.

**Alternate path C: Reset link is expired or reset fails.** At step 5, the Authentication Service reports the invalid link or reset error and offers retry; the owner can return to `Recover Access` and request a new recovery email, the existing credential stays unchanged, and `Sign In` stays reachable through the Back to sign in link.

**Alternate path D: Session revocation fails after reset.** At step 6, the Core Service keeps the reset completion recorded, shows an inline retry on next authentication, and revokes existing sessions and device registrations before opening Owner Sessions.

**Alternate path E: Recovery attempts are throttled or locked.** After too many recovery emails or reset attempts in a short period, `Recover Access` shows cooldown or lockout with retry-after time and disables the affected action until it expires.

**Offline and server error:** Sending the recovery email and requesting a new reset message require connectivity. The form remains readable, its actions are disabled offline, and server errors show an inline retry without changing the credential.

### States & Overlays Referenced

| Screen or Overlay | States |
|---|---|
| Recover Access | loading, empty, error, offline |

## Global Flows

- **Authentication gate.** A deep link while unauthenticated routes to `Sign In`, then back to the requested screen; a first-time visitor can open `Sign Up`. An expired session routes to `Sign In` and, after re-authentication, returns the owner to the same mobile screen and unsent draft without losing screen state. A push notification deep link while unauthenticated routes to `Sign In` first and opens the notification source after authentication.
- **Legal re-acceptance gate.** When a current Terms, Privacy, or AI disclosure version differs from the owner's latest acceptance, authentication pauses at `Sign In` with the legal re-acceptance notice until the owner views and accepts the current version, then continues to the requested destination. A signed-in owner sees the pending legal notice on authenticated screens and in `Settings` until the updated document is viewed and accepted.
- **Account recovery.** From `Sign In`, Recover Access requests a password reset email through the Authentication Service with the same confirmation whether or not an account exists; after reset completes, the Core Service revokes existing sessions and device registrations and the owner returns to `Sign In`.
- **Error recovery.** A 5xx shows an inline error with retry, a 401 starts re-authentication, and a 403 shows an inline permission message. On a lost connection, cached screens remain readable and unsent owner text stays a local draft; no confirmation, approval, agent message, notification state change, payment-method change, or connected action executes until reconnected and reconciled.
