## Screen 9: Action Log

**Route:** `/action-log`
**Device Classes:** All
**Purpose:** Let the owner inspect, filter, report, retry failed actions, and undo eligible personal agent exchanges and actions from one log.
**Visual Focus:** Action log entries with outcome and undo state
**Design note:** The log list owns the screen; selecting an entry opens its detail without leaving the log.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Friend Thread](05-friend-thread.md), [Approvals](08-approvals.md), [Notifications](12-notifications.md), [Settings](13-settings.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Owner Session](03-owner-session.md), [Friend Thread](05-friend-thread.md), [Agent Controls](06-agent-controls.md), [Approvals](08-approvals.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No action log route | Show an owner with no logged personal agent activity yet that agent exchanges and actions will appear here, and point to starting an owner session. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Action log list | Collection | Shows logged exchanges, actions, outcomes, and undo states newest first with filters by outcome, acting kind, date range, or purchase preset and an option to load older entries, names a personal agent entry as {name}'s personal agent (AI) while system and support entries show no agent name, and selects an entry; empty state shows the No action log route illustration | All | Primary | `READ[ActionLogEntry(actorKind, summary, outcome, undoStatus, createdAt), Account(displayName)]` |
| Log entry detail | Content | Shows the selected entry summary, outcome, undo state, linked subject references, and acting agent as {name}'s personal agent (AI) when a personal agent acted; opens the linked Owner Session or Friend Thread, retries a failed or denied connected action after a fresh policy and approval check, opens Agent Controls or Payment Methods for a revoked, expired, or payment problem, opens Safety & Help, and opens Undo confirmation or Report action | All | Secondary | `READ[ActionLogEntry(summary, outcome, undoStatus, relatedEntryId, ownerSessionId, friendThreadId, approvalRequestId, connectedActionId), Account(displayName), ConnectedAction(status, resultSummary), SafetyReport(status)]; WRITE[ConnectedAction(status, resultSummary)]` |
| Undo confirmation | Overlay | Opens from Log entry detail; blocks until confirmed or cancelled; shows the selected action summary and confirms undo before an undo entry is appended | All | Secondary | `READ[ActionLogEntry(summary)]; WRITE[ActionLogEntry(relatedEntryId, outcome, undoStatus)]` |
| Report action | Overlay | Opens from Log entry detail; blocks until the owner submits a report against the selected logged action or cancels; shows the selected action summary with report reason and description entry | All | Secondary | `WRITE[SafetyReport(reporterAccountId, reportedActionLogEntryId, reasonCode, descriptionText, status)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Action log entries are being fetched | Progress indicator over the list region |
| Screen | empty | No personal agent activity has been logged yet | No action log route illustration with the action to start an owner session |
| Screen | error | Action log failed to load | Inline error with retry; the original entry stays unchanged |
| Screen | offline | No connection | Cached entries readable; retry, undo, and report disabled |
| Action log list | empty | Filters exclude every entry | Filtered empty state with a clear-filters action |
| Log entry detail | retryError | Retry failed policy check, approval requirement, or provider step | Inline error naming the blocking reason with retry and manual path |
| Log entry detail | resultError | Retry, report, or undo result cannot be recorded | Inline error naming the failed action with retry |
| Undo confirmation | error | Undo failed at the provider | Inline error with retry; the original entry stays unchanged |
| Undo confirmation | offline | No connection when confirming undo | Confirm action disabled until reconnected |
| Report action | loading | Report submission is in progress | Progress indicator inside the overlay; actions disabled until resolved |
| Report action | error | Report failed to save | Inline error with retry inside the overlay |
| Report action | offline | No connection when submitting a report | Actions disabled until reconnected |
