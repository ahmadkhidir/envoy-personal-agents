## Screen 7: Memory

**Route:** `/memory`
**Device Classes:** All
**Purpose:** Let the owner view, add, correct, and delete the confirmed memory a personal agent carries across sessions.
**Visual Focus:** Confirmed memory list
**Design note:** The memory list owns the screen; editing happens in place on the selected detail.
**Entry Points:** [Agent Controls](06-agent-controls.md), [Owner Sessions](02-owner-sessions.md), [Action Log](09-action-log.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No confirmed memory route | Show an owner with no confirmed memory yet that only confirmed details carry into later sessions, and point to starting an owner session. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Confirmed memory list (List) | Data | Shows active confirmed details the personal agent carries across sessions; empty state shows the No confirmed memory route illustration | All | — | `READ[ConfirmedMemory(label, detailText, status, updatedAt)]` |
| Add memory | Action | Opens a blank Memory editor for a new remembered detail | All | Secondary | `—` |
| Memory editor (Card) | Input | Edits the selected confirmed detail or a new detail's label and text | All | Secondary | `WRITE[ConfirmedMemory(label, detailText)]` |
| Save correction | Action | Saves the corrected or newly added detail for later sessions | All | Primary | `WRITE[ConfirmedMemory(label, detailText)]` |
| Delete memory | Action | Opens Destructive confirmation for the selected confirmed detail | All | Secondary | `READ[ConfirmedMemory(label)]` |
| Delete memory confirmation (Modal) | Library: Destructive confirmation | Confirms deleting the selected detail from later sessions | All | Secondary | `READ[ConfirmedMemory(label -> Slot.title)]; WRITE[ConfirmedMemory(status, deletedAt)]` |
| Memory feedback (Snackbar) | Feedback | Shows save, delete, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Confirmed memory is being fetched | Progress indicator over the list region |
| Screen | empty | No active confirmed memory exists yet | No confirmed memory route illustration with the action to start an owner session |
| Screen | error | Memory load, correction, addition, or deletion failed | Inline error with retry; the existing detail stays unchanged |
| Screen | offline | No connection | Cached memory readable; creation, correction, and deletion disabled |
| Memory editor (Card) | error | Label or detail text is empty or save failed | Inline error with retry; previous detail stays until replaced |
| Delete memory confirmation (Modal) | error | Deletion failed to save | Inline error with retry; the detail stays active |
| Delete memory confirmation (Modal) | offline | No connection when confirming delete | Confirm action disabled until reconnected |
