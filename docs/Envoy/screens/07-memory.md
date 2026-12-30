## Screen 7: Memory

**Route:** `/memory`
**Device Classes:** All
**Purpose:** Let the owner view, add, correct, and delete the confirmed memory a personal agent carries across sessions.
**Visual Focus:** Confirmed memory list
**Design note:** The memory list owns the screen; editing happens in place on the selected detail.
**Entry Points:** [Onboarding](11-onboarding.md), [Settings](13-settings.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No confirmed memory route | Show an owner with no confirmed memory yet that only confirmed details carry into later sessions, and point to starting an owner session. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Confirmed memory list | Collection | Shows active confirmed details the personal agent carries across sessions, starts a blank memory editor for a new detail, selects a detail for correction, and opens Delete memory confirmation; empty state shows the No confirmed memory route illustration | All | Secondary | `READ[ConfirmedMemory(label, detailText, status, updatedAt)]` |
| Memory editor | Form | Edits the selected confirmed detail or a new detail's label and text, and saves the corrected or newly added detail for later sessions | All | Primary | `WRITE[ConfirmedMemory(label, detailText)]` |
| Delete memory confirmation | Overlay | Opens from Confirmed memory list; blocks until confirmed or cancelled; shows the selected confirmed detail and confirms deleting it from later sessions | All | Secondary | `READ[ConfirmedMemory(label)]; WRITE[ConfirmedMemory(status, deletedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Confirmed memory is being fetched | Progress indicator over the list region |
| Screen | empty | No active confirmed memory exists yet | No confirmed memory route illustration with the action to start an owner session |
| Screen | error | Confirmed memory failed to load | Inline error with retry; the existing detail stays unchanged |
| Screen | offline | No connection | Cached memory readable; creation, correction, and deletion disabled |
| Memory editor | error | Memory save failed | Inline error with retry; previous detail stays until replaced |
| Delete memory confirmation | error | Deletion failed to save | Inline error with retry; the detail stays active |
| Delete memory confirmation | offline | No connection when confirming delete | Confirm action disabled until reconnected |
