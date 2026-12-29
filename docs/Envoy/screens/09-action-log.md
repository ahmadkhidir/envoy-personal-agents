## Screen 9: Action Log

**Route:** `/action-log`
**Device Classes:** All
**Purpose:** Let the owner inspect, filter, report, retry failed actions, and undo eligible personal agent exchanges and actions from one log.
**Visual Focus:** Action log entries with outcome and undo state
**Design note:** The log list owns the screen; selecting an entry opens its detail without leaving the log.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Approvals](08-approvals.md), [Friend Thread](05-friend-thread.md), [Notifications](12-notifications.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Approvals](08-approvals.md), [Friend Thread](05-friend-thread.md), [Owner Session](03-owner-session.md), [Agent Controls](06-agent-controls.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No action log route | Show an owner with no logged personal agent activity yet that agent exchanges and actions will appear here, and point to starting an owner session. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Action log filters (Dropdown) | Input | Filters entries by outcome, acting kind, date range, or purchase preset | All | Secondary | `READ[ActionLogEntry(outcome, actorKind, createdAt)]` |
| Action log list (List) | Data | Shows logged exchanges, actions, outcomes, and undo states newest first; personal agent entries show {name}'s personal agent (AI), while system and support entries without a personal agent show no agent name; empty state shows the No action log route illustration | All | — | `READ[ActionLogEntry(actorKind, summary, outcome, undoStatus, createdAt)]; READ[Account(displayName)]` |
| Load more entries | Action | Loads older log entries below the current list | All | Secondary | `READ[ActionLogEntry(createdAt)]` |
| Open log entry | Action | Opens the selected entry detail below the list | All | Primary | `READ[ActionLogEntry]` |
| Log entry detail (Card) | Display | Shows the selected entry summary, outcome, undo state, linked subject references, and the acting agent as {name}'s personal agent (AI) when a personal agent acted | All | — | `READ[ActionLogEntry(summary, outcome, undoStatus, relatedEntryId, ownerSessionId, friendThreadId, approvalRequestId, connectedActionId)]; READ[Account(displayName)]` |
| Open linked owner session | Action | Opens the Owner Session referenced by the selected entry | All | Secondary | `READ[ActionLogEntry(ownerSessionId)]` |
| Open linked friend thread | Action | Opens the Friend Thread referenced by the selected entry | All | Secondary | `READ[ActionLogEntry(friendThreadId)]` |
| Retry action | Action | Retries a failed or denied connected action after a fresh policy and approval check | All | Secondary | `READ[ActionLogEntry(connectedActionId)]; WRITE[ConnectedAction(status, resultSummary)]` |
| Open manual path | Action | Opens Agent Controls for a revoked or expired connected account or Payment Methods for a payment method problem | All | Secondary | `READ[ConnectedAction(status, resultSummary)]` |
| Undo action | Action | Opens Destructive confirmation for an eligible selected action | All | Secondary | `READ[ActionLogEntry(undoStatus)]` |
| Undo confirmation (Modal) | Library: Destructive confirmation | Confirms undo of the selected action before an undo entry is appended | All | Secondary | `READ[ActionLogEntry(summary -> Slot.title)]; WRITE[ActionLogEntry(relatedEntryId, outcome, undoStatus)]` |
| Report action | Action | Opens Report action for the selected logged action | All | Secondary | `READ[ActionLogEntry(summary)]` |
| Report action (Bottom sheet) | Overlay | Opens from Report action; blocks until the owner submits a report against the selected logged action or cancels | All | Secondary | `WRITE[SafetyReport(reporterAccountId, reportedActionLogEntryId, reasonCode, descriptionText, status)]` |
| Open safety and help | Action | Opens Safety & Help to review report status or blocked owners | All | Secondary | `READ[SafetyReport(status)]` |
| Action log feedback (Snackbar) | Feedback | Shows load, filter, retry, manual path, undo, report, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Action log entries are being fetched | Progress indicator over the list region |
| Screen | empty | No personal agent activity has been logged yet | No action log route illustration with the action to start an owner session |
| Screen | error | Log load, retry, undo, or report failed | Inline error with retry; the original entry stays unchanged |
| Screen | offline | No connection | Cached entries readable; retry, undo, and report disabled |
| Action log list (List) | empty | Filters exclude every entry | Filtered empty state with a clear-filters action |
| Retry action | error | Retry failed policy check, approval requirement, or provider step | Inline error naming the blocking reason with retry and manual path |
| Retry action | offline | No connection when retrying | Retry action disabled until reconnected |
| Undo confirmation (Modal) | error | Undo failed at the provider | Inline error with retry; the original entry stays unchanged |
| Undo confirmation (Modal) | offline | No connection when confirming undo | Confirm action disabled until reconnected |
| Report action (Bottom sheet) | error | Report failed to save | Inline error with retry inside the sheet |
| Action log feedback (Snackbar) | error | Retry, report, or undo result cannot be recorded | Inline error naming the failed action with retry |
