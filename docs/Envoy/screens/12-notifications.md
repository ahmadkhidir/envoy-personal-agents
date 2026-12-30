## Screen 12: Notifications

**Route:** `/notifications`
**Device Classes:** All
**Purpose:** Let the owner see every invitation, joining request, negotiation outcome, approval request, action result, and safety update in one inbox and open its source.
**Visual Focus:** Notification list with unread state
**Design note:** The notification list owns the screen; source destinations open from each row.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Settings](13-settings.md)
**Exit Points:** [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md), [Approvals](08-approvals.md), [Action Log](09-action-log.md), [Settings](13-settings.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No notifications route | Show an owner with no notifications yet that invitations, joining requests, approvals, and action outcomes will appear here, and point to the Open sessions action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Push notification setup | Form | Requests device push permission, obtains the Push Notification Service registration token, registers the device for push through the Core Service, and explains that the in-app list stays complete without it | All | Secondary | `WRITE[DeviceRegistration(accountId, platform, pushToken, status)]` |
| Notification inbox | Collection | Shows notifications newest first with unread indicator, kind, summary, time, and acting personal agent name, filters between all and unread, loads older notifications, marks a selected notification read and opens its source screen with a system notification opening Settings, marks every unread notification read, and opens Owner Sessions from the empty state; empty state shows the No notifications route illustration | All | Primary | `READ[Notification(kind, summary, actingPersonalAgentId, readAt, createdAt, friendshipId, friendThreadId, approvalRequestId, connectedActionId, safetyReportId)]; WRITE[Notification(readAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Notifications are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no notification yet | No notifications route illustration with the Open sessions action |
| Screen | error | Notifications failed to load | Inline error with retry; notification read state unchanged |
| Screen | offline | No connection | Cached notifications readable; opening and marking read disabled |
| Push notification setup | denied | Device push permission is denied | Guidance that the in-app list remains complete and push can be enabled in device settings |
| Push notification setup | error | Device registration could not be saved | Inline error with retry; no DeviceRegistration is active and the in-app list remains complete |
| Notification inbox | filteredEmpty | The unread filter has no matching notifications | Empty unread message with the option to switch to all notifications |
| Notification inbox | openError | Marking the selected notification read failed | Inline error with retry; notification stays unread and its source does not open |
| Notification inbox | unavailable | A notification source record was deleted before opening | Notification opens the list with a message that the source is no longer available and is marked read |
| Notification inbox | markAllError | Marking all notifications read failed | Inline error with retry; unread states stay unchanged |
