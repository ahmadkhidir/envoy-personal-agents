## Screen 15: Payment Methods

**Route:** `/payments`
**Device Classes:** All
**Purpose:** Let the owner connect, default, reconnect, or remove the payment methods that fund personal agent purchases within the spend limit.
**Visual Focus:** Payment method list
**Design note:** The method list owns the screen; the provider authorization sheet handles adding or reconnecting a method.
**Entry Points:** [Onboarding](11-onboarding.md), [Agent Controls](06-agent-controls.md), [Settings](13-settings.md)
**Exit Points:** [Agent Controls](06-agent-controls.md), [Settings](13-settings.md), [Action Log](09-action-log.md), [Owner Sessions](02-owner-sessions.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No payment methods route | Show an owner with no payment method yet that purchases use a connected method within the spend limit, and point to the Add payment method action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Spend limit summary (Card) | Display | Shows the current per-purchase spend limit and currency from Agent Controls | All | — | `READ[Account(spendLimitMinor, spendCurrency)]` |
| Open agent controls | Action | Opens Agent Controls to adjust spend limit or purchase policy | All | Secondary | `READ[Account(spendLimitMinor, spendCurrency)]` |
| Payment methods list (List) | Data | Shows each method with label, brand, last four digits, default state, status, and connection time; empty state shows the No payment methods route illustration | All | — | `READ[PaymentMethod(label, brand, last4, isDefault, status, connectedAt)]` |
| Add payment method | Action | Opens the provider-hosted authorization flow and records the tokenized method without exposing the provider reference to the app | All | Primary | `WRITE[PaymentMethod(accountId, provider, label, brand, last4, isDefault, status, connectedAt)]` |
| Set default method | Action | Makes the selected active method the default for later purchases | All | Secondary | `WRITE[PaymentMethod(isDefault, updatedAt)]` |
| Reconnect payment method | Action | Reconnects an expired or revoked method through the provider flow | All | Secondary | `WRITE[PaymentMethod(status, updatedAt)]` |
| Remove payment method | Action | Opens Destructive confirmation to revoke and remove the selected method | All | Tertiary | `READ[PaymentMethod(label)]` |
| Remove payment method confirmation (Modal) | Library: Destructive confirmation | Confirms removing the selected method, revoking its provider reference, and prompting for a new default when the removed method was default and another active method exists | All | Tertiary | `READ[PaymentMethod(label -> Slot.title)]; WRITE[PaymentMethod(status, revokedAt, updatedAt)]` |
| Choose new default method (Card) | Input | Lets the owner select a replacement active method as default after removing the default method | All | Secondary | `READ[PaymentMethod(label, isDefault, status)]; WRITE[PaymentMethod(isDefault, updatedAt)]` |
| Purchase history link | Action | Opens Action Log filtered to purchase results | All | Secondary | `READ[ConnectedAction(actionType, amountMinor, amountCurrency, status)]` |
| Payment methods feedback (Snackbar) | Feedback | Shows add, default, reconnect, removal, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Payment methods are being fetched | Progress indicator over the list region |
| Screen | empty | No payment method exists yet | No payment methods route illustration with the Add payment method action |
| Screen | error | Payment methods failed to load | Inline error with retry over the list |
| Spend limit summary (Card) | empty | No per-purchase spend limit is set | Message that purchases stay unavailable until a limit is set in Agent Controls with the Open agent controls action |
| Screen | offline | No connection | Cached methods readable; add, default, reconnect, and remove disabled |
| Add payment method | error | Provider authorization failed or was cancelled | Inline error with retry; no method is added |
| Remove payment method confirmation (Modal) | error | Payment method removal failed | Inline error with retry; the method stays listed |
| Remove payment method confirmation (Modal) | offline | No connection when confirming removal | Confirm action disabled until reconnected |
| Remove payment method confirmation (Modal) | lastMethod | Removed method was the only active method | Notice that purchases stay unavailable until Add payment method; list moves to the empty state |
| Choose new default method (Card) | required | Removed method was default and another active method exists | Prompt to choose a replacement default before another purchase can run |
| Choose new default method (Card) | error | New default failed to save | Inline error with retry; no default is set and purchases stay blocked |
