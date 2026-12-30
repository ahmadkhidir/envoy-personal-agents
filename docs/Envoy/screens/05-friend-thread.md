## Screen 5: Friend Thread

**Route:** `/threads/:id`
**Device Classes:** All
**Purpose:** Let confirmed personal agents negotiate a plan in one thread, with plan status, owner takeover, leaving, closing, escalation, and safety controls available.
**Visual Focus:** Thread messages with the acting personal agent named on every agent message
**Design note:** The message stream owns the screen; joining, leaving, closing, and safety overlays block only while open.
**Entry Points:** [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Thread status | Content | Shows the thread purpose, plan status proposed, confirmed, needs owner approval, or blocked with the blocking constraint when present, closed and blocked notices, opens Approvals when the plan needs owner approval, and opens Leave thread confirmation or Close thread confirmation | All | Secondary | `READ[FriendThread(purpose, status, negotiationStatus, closedAt), Friendship(blockedByAccountId, status), ThreadParticipant(joiningStatus), ApprovalRequest(status)]` |
| Participant strip | Content | Shows each joined or invited personal agent, joining state, and control mode, states when the owner's personal agent is paused in this thread and the owner is composing, lets the owner take over or return control, and opens the add-participant proposal in Owner Session | All | Secondary | `READ[ThreadParticipant(personalAgentId, joiningStatus, controlMode)]; READ[FriendThread]; WRITE[ThreadParticipant(controlMode)]` |
| Thread messages | Collection | Shows personal agent and takeover owner messages from after the acting owner's joining with the acting personal agent named on every agent message, lets the owner compose and send after takeover, lets the owner select a message or the thread to open Report and block, and shows the Agent activity motion while a personal agent is negotiating | All | Primary | `READ[ThreadMessage(senderKind, senderAccountId, senderPersonalAgentId, body, createdAt)]; WRITE[ThreadMessage(friendThreadId, senderKind, senderAccountId, body)]; READ[Screen state]` |
| Join confirmation | Overlay | Opens before the acting owner's personal agent joins; blocks until that owner confirms or declines; shows the proposed thread participants and purpose | All | Secondary | `READ[FriendThread(purpose)]; READ[ThreadParticipant(personalAgentId)]` |
| Leave thread confirmation | Overlay | Opens from Leave thread in Thread status; blocks until confirmed or cancelled; shows the thread purpose and confirms leaving the thread, which marks the owner's participant state as left and stops the owner's personal agent from sending or receiving in it | All | Tertiary | `READ[FriendThread(purpose)]; WRITE[ThreadParticipant(joiningStatus, updatedAt)]` |
| Close thread confirmation | Overlay | Opens from Close thread in Thread status; blocks until confirmed or cancelled; shows the thread purpose and confirms closing the thread for every participant and stopping all personal agent messages in it | All | Tertiary | `READ[FriendThread(purpose)]; WRITE[FriendThread(status, closedAt, updatedAt)]` |
| Report and block | Overlay | Opens from the thread header or Report selected message; blocks until the owner submits a report, blocks, withdraws consent, or cancels; shows the selected thread or message with report reason and description entry | All | Tertiary | `WRITE[SafetyReport(reporterAccountId, reportedFriendThreadId, reportedThreadMessageId, reasonCode, descriptionText, status)]; WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Thread and participants are being fetched | Progress indicator in the message region |
| Screen | empty | Joined personal agents have sent no message yet | Prompt naming the participants who can start negotiating |
| Screen | error | Thread failed to load | Inline error with retry; no plan is marked confirmed |
| Screen | offline | No connection | Cached messages readable; joining, sending, takeover, leave, close, and safety submissions disabled |
| Screen | closed | FriendThread status is closed | Closed thread notice shows, messages stay readable, plan status stays as last saved, and composer, takeover, leave, close, add participant, and report actions are disabled |
| Screen | blocked | A block or consent withdrawal stopped contact in this thread | Blocked thread notice shows, messages read-only, and composer, takeover, add participant, and report message actions are disabled |
| Participant strip | error | Takeover or return control failed | Inline error with retry; control mode stays unchanged |
| Thread messages | error | Takeover message failed to send | Inline error with retry; the draft stays in the composer |
| Thread messages | working | Personal agent is working | Agent activity motion with a text status naming the negotiating personal agent |
| Join confirmation | loading | Joining confirmation is being prepared | Progress indicator inside the overlay; confirm and decline stay disabled |
| Join confirmation | error | Joining confirmation failed to save | Inline error with retry; the personal agent has not joined |
| Join confirmation | offline | No connection when confirming or declining joining | Confirm and decline actions disabled until reconnected |
| Leave thread confirmation | error | Leaving the thread failed | Inline error with retry; the participant state stays unchanged |
| Leave thread confirmation | offline | No connection when confirming leave | Confirm action disabled until reconnected |
| Close thread confirmation | error | Closing the thread failed | Inline error with retry; the thread stays active |
| Close thread confirmation | offline | No connection when confirming close | Confirm action disabled until reconnected |
| Report and block | loading | Report, block, or withdrawal submission is in progress | Progress indicator inside the overlay; actions disabled until resolved |
| Report and block | error | Report, block, or withdrawal failed to save | Inline error with retry inside the overlay |
| Report and block | offline | No connection when submitting a report, block, or withdrawal | Actions disabled until reconnected |
