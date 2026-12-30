## Screen 2: Owner Sessions

**Route:** `/sessions`
**Device Classes:** All
**Purpose:** Let the owner resume, rename, or delete an existing owner session, or start a fresh session with their personal agent.
**Visual Focus:** Owner session list
**Design note:** The session list owns the screen; the App navigation shell provides persistent access to the authenticated destinations.
**Entry Points:** [Sign In](01-sign-in.md), [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md)
**Exit Points:** [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No owner sessions route | Show an owner with no owner session yet that a fresh session starts with a stated goal, and point to the new-session action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Owner session list | Collection | Shows resumable sessions with title, latest-message preview, activity time, and status; lets the owner open or rename a selected session, start a fresh session, or open Delete session confirmation; empty state shows the No owner sessions route illustration | All | Primary | `READ[OwnerSession(title, previewText, status, updatedAt)]; WRITE[OwnerSession(accountId, personalAgentId, title, status, updatedAt)]` |
| Delete session confirmation | Overlay | Opens from Owner session list; blocks until confirmed or cancelled; shows the selected session title and consequence, deletes the session, and hides its content from later session search | All | Tertiary | `READ[OwnerSession(title)]; WRITE[OwnerSession(status, deletedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Owner sessions are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no owner session yet | No owner sessions route illustration with the new-session action |
| Screen | error | Owner sessions failed to load | Inline error with retry |
| Screen | offline | No connection | Cached session list marked unavailable for opening, renaming, deleting, or creating sessions |
| Owner session list | renameError | Rename save failed | Inline error with retry; previous title stays |
| Delete session confirmation | error | Session delete failed | Inline error with retry; the session stays listed |
| Delete session confirmation | offline | No connection when confirming delete | Confirm action disabled until reconnected |
