## Screen 16: Safety & Help

**Route:** `/safety`
**Device Classes:** All
**Purpose:** Let the owner review and unblock blocked owners, see report status, read safety guidance and crisis resources, and contact support.
**Visual Focus:** Blocked accounts and report history
**Design note:** The blocked list owns the top of the screen; report history, crisis resources, and contact support follow.
**Entry Points:** [Friend Connections](04-friend-connections.md), [Action Log](09-action-log.md), [Notifications](12-notifications.md), [Settings](13-settings.md)
**Exit Points:** [Friend Connections](04-friend-connections.md), [Action Log](09-action-log.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No safety activity route | Show an owner with no blocked owner or report yet that blocks, report status, and crisis resources live here, and point to the Contact support action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Blocked accounts | Collection | Shows blocked owners with display name and block state and clears a selected block, after which both owners must consent again before agent contact is eligible; empty state shows the No safety activity route illustration | All | Secondary | `READ[Friendship(accountAId, accountBId, blockedByAccountId, status, updatedAt), Account(displayName)]; WRITE[Friendship(blockedByAccountId, status)]` |
| Report history | Collection | Shows each filed report with reason, status, filing time, and closure time | All | — | `READ[SafetyReport(reasonCode, status, createdAt, closedAt)]` |
| Support resources | Content | Shows guidance on agent disclosure, consent, blocking, and reporting, shows locale and region-specific self-harm and crisis response resources for the owner's account locale with default United States and European Union resources when none matches, and offers Contact support to open the device mail composer addressed to `support@envoy.app` or copy the address with feedback when no mail handler exists | All | Primary | `READ[Account(locale)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Safety activity is being fetched | Progress indicator over the list regions; crisis resources stay available |
| Screen | error | Safety activity failed to load | Inline error with retry; crisis resources and Contact support stay available |
| Screen | offline | No connection | Cached blocked list and report history readable; unblock disabled; Contact support opens the mail composer or copies the address; crisis resources stay available |
| Blocked accounts | empty | No blocked owner exists | No safety activity route illustration with the Contact support action |
| Blocked accounts | error | Unblock failed to save | Inline error with retry; the owner stays blocked |
| Report history | empty | No report exists yet | Message that filed reports appear here with their status |
| Support resources | handlerUnavailable | No device app can open a mail composer | Copies `support@envoy.app` and shows feedback that the address was copied |
| Support resources | crisisUnavailable | The account locale does not resolve to a supported region | Shows default United States and European Union crisis resources and the Contact support action |
