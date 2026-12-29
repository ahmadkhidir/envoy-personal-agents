## Screen 6: Agent Controls

**Route:** `/agent-controls`
**Device Classes:** All
**Purpose:** Let the owner set personal agent policy by action category and relationship or group, spend limit, response design, and connected email, calendar, or payment setup.
**Visual Focus:** Owner controls form
**Design note:** The controls form owns the screen; missing permission defaults to deny is stated beside categories with no rule.
**Entry Points:** [Sign In](01-sign-in.md), [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Policy rules list (List) | Display | Shows saved rules by action category, scope, and effect | All | — | `READ[PolicyRule(actionCategory, scopeType, scopeAccountId, scopeFriendGroupId, effect)]` |
| Policy editor (Card) | Input | Adds or edits one messaging, scheduling, data-sharing, or purchases rule | All | Secondary | `WRITE[PolicyRule(accountId, personalAgentId, actionCategory, scopeType, scopeAccountId, scopeFriendGroupId, effect)]` |
| Delete rule | Action | Deletes the selected policy rule so matching actions fall back to the next rule or deny | All | Tertiary | `WRITE[PolicyRule]` |
| Policy conflict warning (Banner) | Display | Names overlapping broader and narrower rules that give different effects | All | — | `READ[PolicyRule(actionCategory, scopeType, scopeAccountId, scopeFriendGroupId, effect)]` |
| Friend group picker (Dropdown) | Input | Chooses a specific friend, one of the owner's friend groups, or all friends as rule scope | All | Secondary | `READ[FriendGroup(name)]; READ[FriendGroupMember(memberAccountId)]` |
| Open owner profile | Action | Opens Owner Profile for availability, preferences, and boundaries | All | Secondary | `READ[OwnerProfile]` |
| Open payment methods | Action | Opens Payment Methods for purchase funding | All | Secondary | `READ[PaymentMethod(status)]` |
| Spend limit (Text field) | Input | Sets the per-purchase limit and currency for purchases | All | Secondary | `WRITE[Account(spendLimitMinor, spendCurrency)]` |
| Response design editor (Text field) | Input | Sets how the personal agent responds, within disclosure rules | All | Secondary | `WRITE[ResponseDesign(instructionText)]` |
| Connected accounts list (List) | Display | Shows Google and Microsoft accounts connected for later connected actions with connection state | All | — | `READ[ConnectedAccount(provider, providerAccountLabel, status, connectedAt)]` |
| Provider choice (Radio group) | Input | Chooses Google or Microsoft for a new connected account | All | Secondary | `Static` |
| Connect account | Action | Connects the chosen provider account for FEAT-008 actions | All | Secondary | `WRITE[ConnectedAccount(accountId, provider, providerAccountLabel, externalAccountId, secretReference, status, connectedAt)]` |
| Reconnect account | Action | Reconnects an expired or revoked connected account through the provider flow | All | Secondary | `WRITE[ConnectedAccount(status, updatedAt)]` |
| Disconnect account | Action | Opens Destructive confirmation to revoke and disconnect the selected connected account | All | Tertiary | `READ[ConnectedAccount(providerAccountLabel)]` |
| Disconnect confirmation (Modal) | Library: Destructive confirmation | Confirms disconnecting the selected account and revoking its credential | All | Tertiary | `READ[ConnectedAccount(providerAccountLabel -> Slot.title)]; WRITE[ConnectedAccount(status, revokedAt, updatedAt)]` |
| Save controls | Action | Saves the displayed policy rules, spend limit, and response design as the owner's controls | All | Primary | `WRITE[PolicyRule(actionCategory, scopeType, effect)]; WRITE[ResponseDesign(instructionText)]; WRITE[Account(spendLimitMinor, spendCurrency)]` |
| Agent controls feedback (Snackbar) | Feedback | Shows load, save, connection, conflict, offline, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Controls are being fetched | Progress indicator over the form |
| Screen | empty | No owner control has been saved yet | Blank form stating that missing permission denies the action |
| Screen | error | Controls failed to load or save | Inline error with retry; unsaved edits remain in the form |
| Screen | offline | No connection | Cached controls readable; save and connection actions disabled |
| Policy conflict warning (Banner) | conflict | Two overlapping rules give different effects | Warning names both rules and states that the narrower rule governs until resolved |
| Policy editor (Card) | error | Rule save failed or the policy has no selected scope | Inline error with retry; previous rule stays |
| Connected accounts list (List) | empty | No connected account exists yet | Provider choice and connect action with no account listed |
| Connected accounts list (List) | error | Connected accounts failed to load | Inline error with retry over the list |
| Disconnect confirmation (Modal) | error | Disconnecting the account failed | Inline error with retry; the account stays connected |
| Disconnect confirmation (Modal) | offline | No connection when confirming disconnect | Confirm action disabled until reconnected |
