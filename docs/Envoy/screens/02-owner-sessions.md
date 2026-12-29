## Screen 2: Owner Sessions

**Route:** `/sessions`
**Device Classes:** All
**Purpose:** Let the owner resume, rename, or delete an existing owner session, or start a fresh session with their personal agent.
**Visual Focus:** Owner session list
**Design note:** The session list owns the screen; the App navigation shell provides persistent access to the authenticated destinations.
**Entry Points:** [Sign In](01-sign-in.md), [Onboarding](11-onboarding.md), [Owner Profile](14-owner-profile.md), [Settings](13-settings.md)
**Exit Points:** [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No owner sessions route | Show an owner with no owner session yet that a fresh session starts with a stated goal, and point to the new-session action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Owner session list (List) | Data | Shows resumable owner sessions with title, latest-message preview, activity time, and status; empty state shows the No owner sessions route illustration | All | — | `READ[OwnerSession(title, previewText, status, updatedAt)]` |
| Open session | Action | Opens the selected Owner Session | All | Secondary | `READ[OwnerSession]` |
| New session (Floating action button) | Action | Starts a fresh Owner Session with the owner's personal agent | All | Primary | `WRITE[OwnerSession(accountId, personalAgentId, title, status)]` |
| Session name (Text field) | Input | Lets the owner rename the selected session | All | Secondary | `WRITE[OwnerSession(title)]` |
| Rename session | Action | Saves the session title | All | Secondary | `WRITE[OwnerSession(title, updatedAt)]` |
| Delete session | Action | Opens Destructive confirmation for the selected session | All | Tertiary | `READ[OwnerSession(title)]` |
| Delete confirmation (Modal) | Library: Destructive confirmation | Confirms deleting the selected session and hides its content from later session search | All | Tertiary | `READ[OwnerSession(title -> Slot.title)]; WRITE[OwnerSession(status, deletedAt)]` |
| Sessions feedback (Snackbar) | Feedback | Shows load, rename, delete, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Owner sessions are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no owner session yet | No owner sessions route illustration with the new-session action |
| Screen | error | Owner sessions failed to load | Inline error with retry |
| Screen | offline | No connection | Cached session list marked unavailable for opening, renaming, deleting, or creating sessions |
| Session name (Text field) | error | Rename is saved with an empty title | Inline error with retry; previous title stays |
| Delete confirmation (Modal) | error | Session delete failed | Inline error with retry; the session stays listed |
| Delete confirmation (Modal) | offline | No connection when confirming delete | Confirm action disabled until reconnected |
