## Screen 3: Owner Session

**Route:** `/sessions/:id`
**Device Classes:** All
**Purpose:** Let the owner direct their personal agent, search only this session, confirm or correct remembered details, and send a friend-thread proposal for joining confirmation.
**Visual Focus:** Message conversation with the personal agent
**Design note:** The conversation owns the screen; the proposal sheet appears only when a stated goal needs a friend.
**Entry Points:** [Owner Sessions](02-owner-sessions.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Session title (Heading) | Display | Shows the session title at the top of the conversation | All | — | `READ[OwnerSession(title)]` |
| Session name (Text field) | Input | Lets the owner rename this session from the header | All | Secondary | `WRITE[OwnerSession(title)]` |
| Rename session | Action | Saves the displayed session title | All | Secondary | `WRITE[OwnerSession(title, updatedAt)]` |
| Message list (List) | Display | Shows owner and personal agent messages in this session only | All | — | `READ[SessionMessage(senderKind, senderAccountId, senderPersonalAgentId, body, createdAt)]` |
| Agent activity motion panel | Display | Shows the Agent activity motion while the personal agent is working on the owner's turn | All | — | `READ[Screen state]` |
| Message composer (Text field) | Input | Lets the owner state a goal or ask to search this session | All | Secondary | `WRITE[SessionMessage(ownerSessionId, senderKind, senderAccountId, body)]` |
| Send message | Action | Sends the owner turn and receives an answer, search result, or friend-thread proposal | All | Primary | `WRITE[SessionMessage(ownerSessionId, senderKind, senderAccountId, body)]` |
| Remembered detail prompt (Card) | Display | Presents a detail the personal agent proposes to remember from this session for owner confirmation | All | Tertiary | `READ[SessionMessage(body)]` |
| Remembered detail label (Text field) | Input | Shows or edits the short label for the proposed remembered detail as a local draft | All | Secondary | `READ[Screen state]` |
| Edit remembered detail (Text field) | Input | Lets the owner correct the proposed detail text as a local draft before confirmation | All | Secondary | `READ[Screen state]` |
| Confirm remembered detail | Action | Saves the prompted or corrected detail as ConfirmedMemory only after the owner confirms it | All | Secondary | `WRITE[ConfirmedMemory(accountId, personalAgentId, label, detailText, status, confirmedAt)]` |
| Dismiss remembered detail | Action | Discards the proposed detail without saving it | All | Tertiary | `—` |
| Add participant proposal (Card) | Display | Presents the personal agent's proposal to add a consenting mutual friend to an existing thread, with prospective-only access and plan-reopen consequences | All | Tertiary | `READ[FriendThread(purpose)]; READ[Friendship(status)]` |
| Confirm add participant | Action | Sends the invited participant after the owner confirms the personal agent's add-participant proposal | All | Secondary | `WRITE[ThreadParticipant(friendThreadId, accountId, personalAgentId, joiningStatus)]` |
| Friend thread proposal (Bottom sheet) | Library: Join confirmation | Opens when the goal needs a friend; its primary action sends invitations and confirms the initiating owner's personal agent joining; blocks until the owner confirms or cancels, and cancelling discards the ephemeral proposal without creating an invitation or thread | All | Secondary | `READ[FriendThread(purpose -> Slot.purpose), ThreadParticipant(personalAgentId -> Slot.participants)]` |
| Session feedback (Snackbar) | Feedback | Shows search scope, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Session messages are being fetched | Progress indicator in the message region |
| Screen | empty | No message exists in this session yet | Prompt to state a goal to the personal agent |
| Screen | error | Session load or turn submission failed | Inline error with retry; no proposal is sent |
| Screen | offline | No connection | Cached messages readable; composer submission disabled and text kept as a local draft |
| Session name (Text field) | error | The session title is empty or the rename save failed | Inline error with retry; the previous title stays |
| Agent activity motion panel | working | Personal agent is working | Agent activity motion with a text status naming the personal agent |
| Friend thread proposal (Bottom sheet) | error | Proposal invitations failed to send | Inline error with retry; the proposal remains unconfirmed |
| Friend thread proposal (Bottom sheet) | offline | No connection when sending invitations | Send action disabled until reconnected |
| Friend thread proposal (Bottom sheet) | expired | The proposal expired, was cancelled, or its source session closed or was deleted before confirmation | Proposal is no longer available; no invitation, message, or thread is created |
| Add participant proposal (Card) | expired | The proposal expired, was cancelled, or its source session closed or was deleted before confirmation | Proposal is no longer available; no invitation, message, or added participant is created |
| Remembered detail prompt (Card) | error | Memory confirmation save failed | Inline error with retry; the proposed detail stays unconfirmed |
| Remembered detail prompt (Card) | offline | No connection when confirming a remembered detail | Prompt readable; edit and confirm actions disabled until reconnected |
| Remembered detail label (Text field) | error | Remembered detail label is empty or save failed | Inline error with retry; the proposed label stays editable |
| Edit remembered detail (Text field) | error | Corrected remembered detail is empty | Inline error with retry; the proposed text stays editable |
| Add participant proposal (Card) | error | Add-participant confirmation failed to save | Inline error with retry; no invitation is sent |
| Add participant proposal (Card) | offline | No connection when confirming an added participant | Proposal readable; confirm action disabled until reconnected |
