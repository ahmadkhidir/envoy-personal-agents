## Screen 12: Notifications

**Route:** `/notifications`
**Device Classes:** All
**Purpose:** Let the owner see every invitation, joining request, negotiation outcome, approval request, action result, and safety update in one inbox and open its source.
**Visual Focus:** Notification list with unread state
**Design note:** The notification list owns the screen; source destinations open from each row.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Owner Session](03-owner-session.md), [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md), [Agent Controls](06-agent-controls.md), [Memory](07-memory.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Settings](13-settings.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No notifications route | Show an owner with no notifications yet that invitations, joining requests, approvals, and action outcomes will appear here, and point to the Open sessions action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Enable notifications | Action | Requests device push permission, obtains the Push Notification Service registration token, registers the device for push through the Core Service, and explains that the in-app list stays complete without it | All | Secondary | `WRITE[DeviceRegistration(accountId, platform, pushToken, status)]` |
| Notification filters (Tabs) | Input | Filters between all notifications and unread notifications | All | Secondary | `READ[Notification(readAt)]` |
| Notification list (List) | Data | Shows notifications newest first with unread indicator, kind, summary, and time; personal agent notifications name the acting personal agent; empty state shows the No notifications route illustration | All | — | `READ[Notification(kind, summary, actingPersonalAgentId, readAt, createdAt)]` |
| Load more notifications | Action | Loads older notifications below the current list | All | Secondary | `READ[Notification(createdAt)]` |
| Open notification | Action | Marks the selected notification read and opens its source screen; a system notification opens Settings | All | Primary | `READ[Notification(kind, friendshipId, friendThreadId, approvalRequestId, connectedActionId, safetyReportId)]; WRITE[Notification(readAt)]` |
| Open sessions | Action | Opens Owner Sessions from the empty notification state | All | Secondary | `Static` |
| Mark all read | Action | Marks every unread notification read | All | Secondary | `WRITE[Notification(readAt)]` |
| Notifications feedback (Snackbar) | Feedback | Shows unread, mark-all-read, permission, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Notifications are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no notification yet | No notifications route illustration with the Open sessions action |
| Screen | error | Notifications failed to load or mark read | Inline error with retry; notification read state unchanged |
| Screen | offline | No connection | Cached notifications readable; opening and marking read disabled |
| Enable notifications | denied | Device push permission is denied | Guidance that the in-app list remains complete and push can be enabled in device settings |
| Enable notifications | error | Device registration could not be saved | Inline error with retry; no DeviceRegistration is active and the in-app list remains complete |
| Notification list (List) | filteredEmpty | The unread filter has no matching notifications | Empty unread message with the option to switch to all notifications |
| Open notification | unavailable | A notification source record was deleted before opening | Notification opens the list with a message that the source is no longer available and is marked read |
