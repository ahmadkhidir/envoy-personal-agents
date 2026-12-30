## Screen 8: Approvals

**Route:** `/approvals`
**Device Classes:** All
**Purpose:** Let the owner review exact gated actions, see their source context, and record approval or denial before any high-risk action proceeds.
**Visual Focus:** Pending approval request list
**Design note:** The request list owns the screen; the Approval request overlay blocks only while one request is open.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Friend Thread](05-friend-thread.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md), [Settings](13-settings.md)
**Exit Points:** [Owner Session](03-owner-session.md), [Friend Thread](05-friend-thread.md), [Action Log](09-action-log.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No approval requests route | Show an owner with no pending approval request that high-risk actions will appear here before proceeding, and point to the action log. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Approval request list | Collection | Shows pending or decided requests in tabs with action, counterparty, amount where applicable, requester as {name}'s personal agent (AI), gate reason, and decision time, and opens the selected exact request; empty state shows the No approval requests route illustration | All | Secondary | `READ[ApprovalRequest(actionType, actionSummary, counterpartyLabel, amountMinor, amountCurrency, status, createdAt, decidedAt, approvalReason), Account(displayName)]` |
| Approval request | Overlay | Opens from Approval request list; blocks until the owner approves, denies, or cancels this exact action; shows the exact action, counterparty, requester as {name}'s personal agent (AI), gate reason, amount context, source context from an owner session or friend thread with the originating screen, and whether execution after approval completed, failed, or is unknown | All | Primary | `READ[ApprovalRequest(actionSummary, counterpartyLabel, amountMinor, amountCurrency, approvalReason, ownerSessionId, friendThreadId, createdAt), Account(displayName), ConnectedAction(status, resultSummary)]; WRITE[ApprovalRequest(status, decidedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Approval requests are being fetched | Progress indicator over the list region |
| Screen | empty | No pending approval request exists | No approval requests route illustration with the action to open the action log |
| Screen | error | Approval requests failed to load | Inline error with retry; no action proceeds without a saved decision |
| Screen | offline | No connection | Cached requests readable; approval decisions disabled |
| Approval request list | empty | The selected pending or decided tab has no requests | Empty tab message with a switch to the other tab |
| Approval request | loading | Approval request detail is being prepared | Progress indicator inside the overlay; approve and deny stay disabled |
| Approval request | error | Decision submission failed | Inline error with retry inside the overlay; the request stays pending |
| Approval request | offline | No connection when approving or denying | Approve and deny actions disabled until reconnected |
| Approval request | unavailable | Originating session or thread was deleted | Message that the source is no longer available and no source link |
