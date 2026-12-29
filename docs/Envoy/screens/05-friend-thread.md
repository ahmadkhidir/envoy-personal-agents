## Screen 5: Friend Thread

**Route:** `/threads/:id`
**Device Classes:** All
**Purpose:** Let confirmed personal agents negotiate a plan in one thread, with plan status, owner takeover, leaving, closing, escalation, and safety controls available.
**Visual Focus:** Thread messages with the acting personal agent named on every agent message
**Design note:** The message stream owns the screen; joining, leaving, and safety sheets block only while open.
**Entry Points:** [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Notifications](12-notifications.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Approvals](08-approvals.md), [Friend Connections](04-friend-connections.md), [Owner Sessions](02-owner-sessions.md), [Action Log](09-action-log.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Thread purpose | Display | Shows the thread purpose each owner joined for | All | — | `READ[FriendThread(purpose)]` |
| Plan status (Card) | Display | Shows whether the thread plan is proposed, confirmed, needs owner approval, or blocked, and names the blocking constraint when present | All | — | `READ[FriendThread(status, negotiationStatus)]` |
| Closed thread notice (Banner) | Display | Shows when the thread is closed and states that its messages and actions are read-only | All | — | `READ[FriendThread(status, closedAt)]` |
| Blocked thread notice (Banner) | Display | Shows when a block or consent withdrawal has stopped contact in this thread | All | — | `READ[Friendship(blockedByAccountId, status), ThreadParticipant(joiningStatus)]` |
| Open approvals | Action | Opens Approvals when the plan needs owner approval | All | Secondary | `READ[ApprovalRequest(status)]` |
| Thread message list (List) | Display | Shows personal agent and takeover owner messages from after the acting owner's joining, naming the acting personal agent on every agent message | All | — | `READ[ThreadMessage(senderKind, senderAccountId, senderPersonalAgentId, body, createdAt)]` |
| Message selection (Gesture) | Gesture | Long-press or overflow on a message selects it for reporting | All | Tertiary | `READ[ThreadMessage(senderPersonalAgentId, createdAt)]` |
| Report selected message | Action | Opens Report and block for the selected message | All | Tertiary | `READ[ThreadMessage(senderPersonalAgentId, body)]` |
| Participant strip | Display | Shows each joined or invited personal agent, joining state, and whether its owner has taken over | All | — | `READ[ThreadParticipant(personalAgentId, joiningStatus, controlMode)]` |
| Takeover notice (Banner) | Display | States when the owner's personal agent is paused in this thread and the owner is composing | All | — | `READ[ThreadParticipant(controlMode)]` |
| Agent activity motion panel | Display | Shows the Agent activity motion while a personal agent is negotiating | All | — | `READ[Screen state]` |
| Message composer (Text field) | Input | Lets the owner compose after takeover, or draft while their personal agent is active | All | Secondary | `WRITE[ThreadMessage(friendThreadId, senderKind, senderAccountId, body)]` |
| Send message | Action | Sends the owner's takeover message in this thread | All | Primary | `WRITE[ThreadMessage(friendThreadId, senderKind, senderAccountId, body)]` |
| Take over conversation | Action | Pauses the owner's personal agent in this thread until the owner returns control | All | Secondary | `WRITE[ThreadParticipant(controlMode)]` |
| Return control to personal agent | Action | Resumes the owner's personal agent in this thread under its policy | All | Tertiary | `WRITE[ThreadParticipant(controlMode)]` |
| Add participant | Action | Opens the owner's personal agent add-participant proposal for this thread in Owner Session; sends no invitation until the owner confirms that proposal | All | Tertiary | `READ[FriendThread]` |
| Leave thread | Action | Opens Destructive confirmation to leave this thread | All | Tertiary | `READ[ThreadParticipant(joiningStatus)]` |
| Leave thread confirmation (Modal) | Library: Destructive confirmation | Confirms leaving the thread and stops the owner's personal agent from sending or receiving in it | All | Tertiary | `READ[FriendThread(purpose -> Slot.title)]; WRITE[ThreadParticipant(joiningStatus, updatedAt)]` |
| Close thread | Action | Opens Destructive confirmation to close this thread for every participant | All | Tertiary | `READ[FriendThread(purpose)]` |
| Close thread confirmation (Modal) | Library: Destructive confirmation | Confirms closing the thread for every participant and stops all personal agent messages in it | All | Tertiary | `READ[FriendThread(purpose -> Slot.title)]; WRITE[FriendThread(status, closedAt, updatedAt)]` |
| Join confirmation (Bottom sheet) | Library: Join confirmation | Opens before the acting owner's personal agent joins; blocks until that owner confirms or declines | All | Secondary | `READ[FriendThread(purpose -> Slot.purpose), ThreadParticipant(personalAgentId -> Slot.participants)]` |
| Report and block (Bottom sheet) | Overlay | Opens from the thread header or Report selected message; blocks until the owner submits a report, blocks, withdraws, or cancels | All | Tertiary | `WRITE[SafetyReport(reporterAccountId, reportedFriendThreadId, reportedThreadMessageId, reasonCode, descriptionText, status)]; WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]` |
| Thread feedback (Snackbar) | Feedback | Shows leave, safety, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Thread and participants are being fetched | Progress indicator in the message region |
| Screen | empty | Joined personal agents have sent no message yet | Prompt naming the participants who can start negotiating |
| Screen | error | Thread load or a submission failed | Inline error with retry; no plan is marked confirmed |
| Screen | offline | No connection | Cached messages readable; joining, sending, takeover, leave, close, and safety submissions disabled |
| Screen | closed | FriendThread status is closed | Closed thread notice shows, messages stay readable, plan status stays as last saved, and composer, takeover, leave, close, add participant, and report actions are disabled |
| Screen | blocked | A block or consent withdrawal stopped contact in this thread | Blocked thread notice shows, messages read-only, and composer, takeover, add participant, and report message actions are disabled |
| Agent activity motion panel | working | Personal agent is working | Agent activity motion with a text status naming the negotiating personal agent |
| Join confirmation (Bottom sheet) | error | Joining confirmation failed to save | Inline error with retry; the personal agent has not joined |
| Leave thread confirmation (Modal) | error | Leaving the thread failed | Inline error with retry; the participant state stays unchanged |
| Leave thread confirmation (Modal) | offline | No connection when confirming leave | Confirm action disabled until reconnected |
| Close thread confirmation (Modal) | error | Closing the thread failed | Inline error with retry; the thread stays active |
| Close thread confirmation (Modal) | offline | No connection when confirming close | Confirm action disabled until reconnected |
| Report and block (Bottom sheet) | error | Report, block, or withdrawal failed to save | Inline error with retry inside the sheet |
