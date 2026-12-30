## Screen 15: Payment Methods

**Route:** `/payments`
**Device Classes:** All
**Purpose:** Let the owner connect, default, reconnect, or remove the payment methods that fund personal agent purchases within the spend limit.
**Visual Focus:** Payment method list
**Design note:** The method list owns the screen; the provider authorization sheet handles adding or reconnecting a method.
**Entry Points:** [Agent Controls](06-agent-controls.md), [Action Log](09-action-log.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Agent Controls](06-agent-controls.md), [Action Log](09-action-log.md), [Settings](13-settings.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No payment methods route | Show an owner with no payment method yet that purchases use a connected method within the spend limit, and point to the Add payment method action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Spend limit summary | Content | Shows the current per-purchase spend limit and currency from Agent Controls and opens Agent Controls to adjust spend limit or purchase policy; empty state states that purchases stay unavailable until a limit is set | All | Secondary | `READ[Account(spendLimitMinor, spendCurrency)]` |
| Payment methods | Collection | Shows each method with label, brand, last four digits, default state, status, and connection time, adds a method through provider-hosted authorization, makes a selected active method default, reconnects an expired or revoked method, opens Remove payment method confirmation or Default method replacement, and opens Action Log filtered to purchase results; empty state shows the No payment methods route illustration | All | Primary | `READ[PaymentMethod(label, brand, last4, isDefault, status, connectedAt), ConnectedAction(actionType, amountMinor, amountCurrency, status)]; WRITE[PaymentMethod(accountId, provider, label, brand, last4, isDefault, status, connectedAt, updatedAt, revokedAt)]` |
| Default method replacement | Form | Prompts the owner to choose a replacement active payment method as default after the default method is removed and another active method exists | All | Secondary | `READ[PaymentMethod(label, isDefault, status)]; WRITE[PaymentMethod(isDefault, updatedAt)]` |
| Remove payment method confirmation | Overlay | Opens from Payment methods; blocks until confirmed or cancelled; shows the selected method and confirms removing it, revoking its provider reference, prompting for a new default when it was default and another active method exists, and showing the empty state when it was the last method | All | Tertiary | `READ[PaymentMethod(label)]; WRITE[PaymentMethod(status, revokedAt, updatedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Payment methods are being fetched | Progress indicator over the list region |
| Screen | empty | No payment method exists yet | No payment methods route illustration with the Add payment method action |
| Screen | error | Payment methods failed to load | Inline error with retry over the list |
| Screen | offline | No connection | Cached methods readable; add, default, reconnect, and remove disabled |
| Spend limit summary | empty | No per-purchase spend limit is set | Message that purchases stay unavailable until a limit is set in Agent Controls with the Open agent controls action |
| Payment methods | addError | Provider authorization failed or was cancelled | Inline error with retry; no method is added |
| Remove payment method confirmation | error | Payment method removal failed | Inline error with retry; the method stays listed |
| Remove payment method confirmation | offline | No connection when confirming removal | Confirm action disabled until reconnected |
| Remove payment method confirmation | lastMethod | Removed method was the only active method | Notice that purchases stay unavailable until Add payment method; list moves to the empty state |
| Default method replacement | required | Removed method was default and another active method exists | Prompt to choose a replacement default before another purchase can run |
| Default method replacement | error | New default failed to save | Inline error with retry; no default is set and purchases stay blocked |
