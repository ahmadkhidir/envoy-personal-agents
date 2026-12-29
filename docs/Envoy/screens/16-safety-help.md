## Screen 16: Safety & Help

**Route:** `/safety`
**Device Classes:** All
**Purpose:** Let the owner review and unblock blocked owners, see report status, read safety guidance and crisis resources, and contact support.
**Visual Focus:** Blocked accounts and report history
**Design note:** The blocked list owns the top of the screen; report history, crisis resources, and contact support follow.
**Entry Points:** [Friend Connections](04-friend-connections.md), [Friend Thread](05-friend-thread.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md), [Settings](13-settings.md), [Owner Sessions](02-owner-sessions.md)
**Exit Points:** [Friend Connections](04-friend-connections.md), [Action Log](09-action-log.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No safety activity route | Show an owner with no blocked owner or report yet that blocks, report status, and crisis resources live here, and point to the Contact support action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Blocked accounts list (List) | Data | Shows blocked owners with display name and block state; empty state shows the No safety activity route illustration | All | — | `READ[Friendship(accountAId, accountBId, blockedByAccountId, status, updatedAt)]; READ[Account(displayName)]` |
| Unblock account | Action | Clears the selected block; both owners must consent again before agent contact is eligible | All | Secondary | `WRITE[Friendship(blockedByAccountId, status)]` |
| Report history list (List) | Data | Shows each filed report with reason, status, filing time, and closure time | All | — | `READ[SafetyReport(reasonCode, status, createdAt, closedAt)]` |
| Help resources list (List) | Display | Shows guidance on agent disclosure, consent, blocking, and reporting | All | — | `Static` |
| Crisis resources (Card) | Display | Shows locale and region-specific self-harm and crisis response resources for the owner's account locale | All | — | `READ[Account(locale)]` |
| Contact support | Action | Opens the device mail composer addressed to `support@envoy.app` for reports, safety concerns, or account help; when no mail handler is available, copies the address and shows feedback | All | Primary | `Static` |
| Safety feedback (Snackbar) | Feedback | Shows unblock, support, address-copy, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Blocked owners and report history are being fetched | Progress indicator over the list regions; crisis resources stay available |
| Screen | empty | Owner has no safety data yet | Blocked list and report history empty states with crisis resources and Contact support still available |
| Screen | error | Blocked owners or report history failed to load | Inline error with retry; crisis resources and Contact support stay available |
| Screen | offline | No connection | Cached blocked list and report history readable; unblock disabled; Contact support opens the mail composer or copies the address; crisis resources stay available |
| Blocked accounts list (List) | empty | No blocked owner exists | No safety activity route illustration with the Contact support action |
| Report history list (List) | empty | No report exists yet | Message that filed reports appear here with their status |
| Unblock account | error | Unblock failed to save | Inline error with retry; the owner stays blocked |
| Contact support | handlerUnavailable | No device app can open a mail composer | Copies `support@envoy.app` and shows feedback that the address was copied |
| Crisis resources (Card) | unavailable | The account locale does not resolve to a supported region | Shows default United States and European Union crisis resources and the Contact support action |
