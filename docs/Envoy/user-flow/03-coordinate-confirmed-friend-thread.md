## Flow 3: Coordinate confirmed friend thread

**Persona:** Jonas
**Entry Point:** Friend Connections
**Outcome:** Jonas's personal agent joins only after Jonas confirms it, the confirmed personal agents settle a plan or escalate it, and Jonas can take over, add participants, leave the thread, or use safety controls.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Friend Connections]) --> PendingRow[Inline: Open pending friend thread row]
    PendingRow --> Join[Overlay: Join confirmation]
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
    Thread --> LeaveChoice{Inline: Owner chooses to leave thread?}
    LeaveChoice -- No --> Thread
    LeaveChoice -- Yes --> LeaveConfirm[Overlay: Leave thread confirmation]
    LeaveConfirm --> LeaveDecision{Inline: Confirm or cancel leaving?}
    LeaveDecision -- Cancel --> Thread
    LeaveDecision -- Confirm --> LeaveAPI[API: Mark participant as left and stop agent messages]
    LeaveAPI --> EndLeft([Screen: Friend Connections])
    Thread --> CloseChoice{Inline: Owner chooses to close thread for every participant?}
    CloseChoice -- No --> Thread
    CloseChoice -- Yes --> CloseConfirm[Overlay: Close thread confirmation]
    CloseConfirm --> CloseDecision{Inline: Confirm or cancel closing?}
    CloseDecision -- Cancel --> Thread
    CloseDecision -- Confirm --> CloseAPI[API: Mark thread closed and stop all personal agents]
    CloseAPI --> EndClosed([Screen: Friend Thread])
    Thread --> SafetyTap[Inline: Tap Report or Block]
    SafetyTap --> SafetySheet[Overlay: Report and block]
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
3. `Join confirmation` presents the thread participants and purpose.
4. User confirms only his own personal agent joining.
5. System joins each personal agent whose owner confirmed under FEAT-004; no other owner can confirm for Jonas.
6. `Friend Thread` shows the joined personal agents, the thread purpose, and messages from after Jonas's own joining.
7. User sees the thread with plan status, Report and Block, Leave thread, Close thread, and Add participant available.
8. System exchanges only policy-permitted availability, preferences, and constraints under FEAT-005 and FEAT-006.
9. System marks the plan confirmed only when it fits every participating owner's policy, with every message naming its acting personal agent.
10. User sees the confirmed plan in `Friend Thread`.

**Alternate path A: Jonas declines joining.** At step 4, `Friend Connections` shows his personal agent did not join, and no first message is sent by his personal agent, returning to step 1.

**Alternate path B: The personal agents cannot settle.** At step 8, `Friend Thread` shows the blocking constraint inline as needs approval or blocked with owner options.

**Alternate path C: Jonas takes over.** At step 8, `Friend Thread` pauses his personal agent and shows owner composition inline; his personal agent sends no further messages until he returns control, returning to step 7.

**Alternate path D: Jonas approves escalation or waits.** At step 8, approving Escalation opens `Approvals` for the gated action, while waiting keeps `Friend Thread` showing needs approval or blocked.

**Alternate path E: Jonas opens safety controls.** At step 7, Jonas selects a message or the thread and opens `Report and block`, which lets him cancel back to step 7, or submit a report, block, or withdraw consent; contact then stops under FEAT-011 and the user lands on `Friend Connections`.

**Alternate path F: Jonas adds a participant through his personal agent.** At step 7, Jonas either taps Add participant in `Friend Thread` or states the addition in `Owner Session`. His personal agent presents the add-participant proposal there, with prospective-only access and plan-reopen consequences; Jonas confirms or cancels it, cancelling discards the add-participant proposal, and no invitation is sent before confirmation. On confirmation, the agent adds the consenting mutual friend as invited and notifies existing participants, and the invited owner joins through steps 1 to 5 in `Friend Connections`. The new participant sees only messages after joining, and a confirmed plan reopens to proposed when joining completes.

**Alternate path G: Jonas leaves the thread.** At step 7, Jonas chooses Leave thread and `Leave thread confirmation` opens; confirming marks his participant state as left, stops his personal agent from sending or receiving in the thread, and opens `Friend Connections`; cancelling returns to step 7.

**Alternate path H: Jonas closes the thread.** At step 7, Jonas chooses Close thread and `Close thread confirmation` opens; confirming marks the thread status as closed for every participant, stops all personal agents from messaging in it, and leaves `Friend Thread` showing the closed state; cancelling returns to step 7.

**Offline and server error:** Joining, negotiation, takeover changes, leaving, and safety submissions require connectivity. Cached thread text remains readable, no plan is marked confirmed offline, and server errors show an inline retry without duplicating a joining confirmation or safety submission.
