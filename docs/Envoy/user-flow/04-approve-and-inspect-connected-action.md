## Flow 4: Approve and inspect connected action

**Persona:** Elena
**Entry Point:** Approvals
**Outcome:** Elena records an approval decision, a permitted connected action completes or fails without unauthorized execution, and the outcome is inspectable and undoable where supported in the action log.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Approvals]) --> OpenRequest[Inline: Open an approval request]
    OpenRequest --> Request[Overlay: Approval request]
    Request --> Decision{Inline: Owner approves or denies?}
    Decision -- Deny --> DenyAPI[API: Record denial and stop the action]
    DenyAPI --> LogDenied([Screen: Action Log])
    Decision -- Approve --> ApproveAPI[API: Record approval for the exact action]
    ApproveAPI --> Execute[API: Execute permitted connected action under FEAT-008]
    Execute --> Completed{API: Connected action completed?}
    Completed -- No --> Failed[Inline: Show failure reason and retry or manual path]
    Failed --> LogFailed([Screen: Action Log])
    Completed -- Yes --> Log[Screen: Action Log]
    Log --> UndoChoice{Inline: Owner chooses to undo an eligible logged action?}
    UndoChoice -- No --> EndLog([Screen: Action Log])
    UndoChoice -- Yes --> UndoConfirm[Overlay: Undo confirmation]
    UndoConfirm --> UndoDecision{Inline: Confirm undo or cancel?}
    UndoDecision -- Cancel --> Log
    UndoDecision -- Confirm --> UndoAPI[API: Undo where the connected provider supports undo]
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
3. `Approval request` presents the exact action, counterparty, cost or commitment where applicable, and source session or thread context.
4. User approves the request.
5. System records the approval for that exact action under FEAT-007.
6. System executes the action only when FEAT-006 policy permits it, a default active payment method exists for a purchase, and the recorded approval covers it, under FEAT-008.
7. `Action Log` shows the acting personal agent, where the action happened, what was taken, and the completed result under FEAT-009.
8. User leaves the completed action as is.
9. User sees the completed outcome in `Action Log`.

**Alternate path A: Elena denies the request.** At step 4, `Action Log` records the denial and shows that no action was taken.

**Alternate path B: Execution does not complete.** At step 6, `Action Log` shows the failure reason with a retry or manual path; when no connected account or payment method is available, the manual path opens `Agent Controls` or `Payment Methods`, and an unknown purchase result is not retried automatically.

**Alternate path C: Elena undoes a logged action.** At step 8, the user chooses undo, `Undo confirmation` opens, and the owner confirms; `Action Log` appends the undo outcome when the provider supports it, returning to step 7.

**Alternate path D: Elena cancels undo confirmation.** At step 8, `Undo confirmation` closes without changing the logged action, and `Action Log` returns to step 7.

**Alternate path E: Undo is unavailable or fails.** At step 8, after confirming `Undo confirmation`, `Action Log` states inline that undo is unavailable or failed, returning to step 7.

**Offline and server error:** Approval decisions, execution, and undo require connectivity. Cached approval and log entries remain readable, no approval or connected action is submitted offline, and server errors show an inline retry without executing the action twice.
