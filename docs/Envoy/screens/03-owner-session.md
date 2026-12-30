## Screen 3: Owner Session

**Route:** `/sessions/:id`
**Device Classes:** All
**Purpose:** Let the owner direct their personal agent, search only this session, confirm or correct remembered details, and send a friend-thread proposal for joining confirmation.
**Visual Focus:** Message conversation with the personal agent
**Design note:** The conversation owns the screen; the Join confirmation overlay appears only when a stated goal needs a friend.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Session title | Content | Shows the session title at the top of the conversation and lets the owner rename it | All | Secondary | `READ[OwnerSession(title)]; WRITE[OwnerSession(title, updatedAt)]` |
| Message conversation | Collection | Shows owner and personal agent messages in this session only, hosts session search and the message composer, sends the owner turn for an answer, search result, or proposal, and shows the Agent activity motion while the personal agent works | All | Primary | `READ[SessionMessage(senderKind, senderAccountId, senderPersonalAgentId, body, createdAt)]; WRITE[SessionMessage(ownerSessionId, senderKind, senderAccountId, body)]; READ[Screen state]` |
| Remembered detail prompt | Form | Presents a detail the personal agent proposes to remember, lets the owner edit its label and text as a local draft, and saves it as ConfirmedMemory only after confirmation | All | Secondary | `READ[SessionMessage(body)]; WRITE[ConfirmedMemory(accountId, personalAgentId, label, detailText, status, confirmedAt)]; READ[Screen state]` |
| Add participant proposal | Form | Presents the personal agent's proposal to add a consenting mutual friend to an existing thread with prospective-only access and plan-reopen consequences, and sends the invited participant only after owner confirmation | All | Secondary | `READ[FriendThread(purpose)]; READ[Friendship(status)]; WRITE[ThreadParticipant(friendThreadId, accountId, personalAgentId, joiningStatus)]` |
| Join confirmation | Overlay | Opens when the goal needs a friend; blocks until the owner confirms or cancels; shows the proposed FriendThread purpose and invited personal agents, sends invitations and confirms the initiating owner's personal agent joining on confirm, and discards the ephemeral proposal without creating an invitation or thread on cancel | All | Secondary | `READ[FriendThread(purpose)]; READ[ThreadParticipant(personalAgentId)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Session messages are being fetched | Progress indicator in the message region |
| Screen | empty | No message exists in this session yet | Prompt to state a goal to the personal agent |
| Screen | error | Session messages failed to load | Inline error with retry |
| Screen | offline | No connection | Cached messages readable; composer submission disabled and text kept as a local draft |
| Session title | error | The rename save failed | Inline error with retry; the previous title stays |
| Message conversation | error | Turn submission failed | Inline error with retry; no proposal is sent and the draft stays in the composer |
| Message conversation | working | Personal agent is working | Agent activity motion with a text status naming the personal agent |
| Remembered detail prompt | error | Memory confirmation save failed | Inline error with retry; the proposed detail stays unconfirmed |
| Remembered detail prompt | offline | No connection when confirming a remembered detail | Prompt readable; edit and confirm actions disabled until reconnected |
| Add participant proposal | expired | The proposal expired, was cancelled, or its source session closed or was deleted before confirmation | Proposal is no longer available; no invitation, message, or added participant is created |
| Add participant proposal | error | Add-participant confirmation failed to save | Inline error with retry; no invitation is sent |
| Add participant proposal | offline | No connection when confirming an added participant | Proposal readable; confirm action disabled until reconnected |
| Join confirmation | loading | Joining confirmation is being prepared | Progress indicator inside the overlay; confirm and cancel stay disabled |
| Join confirmation | error | Proposal invitations failed to send | Inline error with retry; the proposal remains unconfirmed |
| Join confirmation | offline | No connection when sending invitations | Send action disabled until reconnected |
| Join confirmation | expired | The proposal expired, was cancelled, or its source session closed or was deleted before confirmation | Proposal is no longer available; no invitation, message, or thread is created |
