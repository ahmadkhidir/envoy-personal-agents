## Flow 2: Direct personal agent

**Persona:** Maya
**Entry Point:** Owner Sessions
**Outcome:** Maya's personal agent answers or searches the current session as needed, saves only remembered details Maya confirms, then sends a friend-thread proposal for each invited owner to confirm their own personal agent joining.

### Diagram

```mermaid
flowchart TD
    Start([Screen: Owner Sessions]) --> DeleteSession{Inline: Delete an existing session?}
    DeleteSession -- Yes --> DeleteConfirm[Overlay: Delete session confirmation]
    DeleteConfirm -- Cancel --> Start
    DeleteConfirm -- Confirm --> DeleteAPI[API: Delete the selected Owner Session]
    DeleteAPI --> Start
    DeleteSession -- No --> NewSession[Inline: Start new Owner Session]
    NewSession --> Session[Screen: Owner Session]
    Session --> AskSearch[Inline: Ask what was said in this session]
    AskSearch --> Search[API: Search current Owner Session only]
    Search --> SearchResult[Inline: Show matching current-session messages only]
    SearchResult --> StateGoal[Inline: State a goal that needs a friend]
    StateGoal --> Submit[API: Submit Owner Session turn]
    Submit --> DetailProposed{API: Personal agent proposes a remembered detail?}
    DetailProposed -- No --> Proposal[Overlay: Join confirmation]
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
10. `Join confirmation` presents the proposed participants and purpose without sending any message.
11. User sends the proposal invitations; this is the initiating owner's joining confirmation and sends notifications under FEAT-013.
12. System presents joining confirmation separately to each invited owner under FEAT-004; no owner can confirm for another owner.
13. User sees `Friend Connections` with each invitation pending that owner's confirmation.

**Alternate path A: Maya cancels the proposal.** At step 11, `Owner Session` discards the cancelled proposal, no invitation, message, or thread is created, returning to step 3.

**Alternate path B: Maya dismisses the remembered detail.** At step 8, `Owner Session` discards the proposed detail without saving it, returning to step 10.

**Alternate path C: No detail is proposed.** At step 7, `Owner Session` shows no remembered-detail prompt, returning to step 10.

**Alternate path D: Owner deletes the session.** At step 1, `Owner Sessions` opens `Delete session confirmation` for the selected session; confirming removes it from the list and later session search under FEAT-003, cancelling keeps it, and the user stays on `Owner Sessions`.

**Offline and server error:** Session search, goal submission, title changes, session deletion, memory confirmation saves, and sending invitations require connectivity. Cached session text remains readable, unsent text stays a local draft, and server errors show an inline retry without sending the proposal twice.
