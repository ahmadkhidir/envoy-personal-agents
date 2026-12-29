## Screen 8: Approvals

**Route:** `/approvals`
**Device Classes:** All
**Purpose:** Let the owner review exact gated actions, see their source context, and record approval or denial before any high-risk action proceeds.
**Visual Focus:** Pending approval request list
**Design note:** The request list owns the screen; the decision sheet blocks only while one request is open.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Friend Thread](05-friend-thread.md), [Notifications](12-notifications.md)
**Exit Points:** [Action Log](09-action-log.md), [Friend Thread](05-friend-thread.md), [Owner Session](03-owner-session.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No approval requests route | Show an owner with no pending approval request that high-risk actions will appear here before proceeding, and point to the action log. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Request tabs (Tabs) | Input | Switches between pending and decided approval requests | All | Secondary | `READ[ApprovalRequest(status, decidedAt)]` |
| Approval request list (List) | Data | Shows pending or decided requests with action, counterparty, amount where applicable, requester as {name}'s personal agent (AI), gate reason, and decision time; empty state shows the No approval requests route illustration | All | — | `READ[ApprovalRequest(actionType, actionSummary, counterpartyLabel, amountMinor, amountCurrency, status, createdAt, decidedAt, approvalReason)]; READ[Account(displayName)]` |
| Open approval request | Action | Opens the selected exact approval request | All | Primary | `READ[ApprovalRequest]` |
| Approval request (Bottom sheet) | Overlay | Opens from the list; blocks until the owner approves, denies, or cancels this exact action; shows the requester as {name}'s personal agent (AI), the gate reason, and the amount context | All | Secondary | `READ[ApprovalRequest(actionSummary, counterpartyLabel, amountMinor, amountCurrency, approvalReason)]; READ[Account(displayName)]; WRITE[ApprovalRequest(status, decidedAt)]` |
| Source context (Card) | Display | Shows whether the request came from an owner session or friend thread and opens that source | All | — | `READ[ApprovalRequest(ownerSessionId, friendThreadId, createdAt)]` |
| Open source | Action | Opens the originating Owner Session or Friend Thread | All | Secondary | `READ[ApprovalRequest(ownerSessionId, friendThreadId)]` |
| Execution result notice | Feedback | Shows whether execution after approval completed, failed, or is unknown | All | — | `READ[ConnectedAction(status, resultSummary)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Approval requests are being fetched | Progress indicator over the list region |
| Screen | empty | No pending approval request exists | No approval requests route illustration with the action to open the action log |
| Approval request list (List) | empty | The selected pending or decided tab has no requests | Empty tab message with a switch to the other tab |
| Screen | error | Requests failed to load or a decision failed to save | Inline error with retry; no action proceeds without a saved decision |
| Screen | offline | No connection | Cached requests readable; approval decisions disabled |
| Approval request (Bottom sheet) | error | Decision submission failed | Inline error with retry inside the sheet; the request stays pending |
| Source context (Card) | unavailable | Originating session or thread was deleted | Message that the source is no longer available and no source link |
