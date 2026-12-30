## Screen 6: Agent Controls

**Route:** `/agent-controls`
**Device Classes:** All
**Purpose:** Let the owner set personal agent policy by action category and relationship or group, spend limit, response design, and connected email, calendar, or payment setup.
**Visual Focus:** Owner controls form
**Design note:** The controls form owns the screen; missing permission defaults to deny is stated beside categories with no rule.
**Entry Points:** [Action Log](09-action-log.md), [Onboarding](11-onboarding.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Connections](04-friend-connections.md), [Settings](13-settings.md), [Owner Profile](14-owner-profile.md), [Payment Methods](15-payment-methods.md)

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Navigation | Gives persistent access to Owner Sessions, Friend Connections, Approvals with the pending request badge, Action Log, Notifications with the unread badge, and Settings; shows paused or suspended personal agent status and pending legal re-acceptance notice; opens Settings from the agent status notice | All | — | `READ[ApprovalRequest(status), Notification(readAt), PersonalAgent(status), LegalAcceptance(documentType, documentVersion, acceptedAt)]` |
| Policy rules | Collection | Shows saved rules by action category, scope, and effect, edits or deletes one messaging, scheduling, data-sharing, or purchases rule scoped to a friend, friend group, or all friends, names conflicting broader and narrower rules, states that missing permission denies the action | All | Secondary | `READ[PolicyRule(actionCategory, scopeType, scopeAccountId, scopeFriendGroupId, effect), FriendGroup(name), FriendGroupMember(memberAccountId)]; WRITE[PolicyRule(accountId, personalAgentId, actionCategory, scopeType, scopeAccountId, scopeFriendGroupId, effect)]` |
| Spend limit and response design | Form | Sets the per-purchase limit and currency for purchases and how the personal agent responds within disclosure rules, and saves displayed policy rules, spend limit, and response design as the owner's controls | All | Primary | `WRITE[PolicyRule(actionCategory, scopeType, effect)]; WRITE[ResponseDesign(instructionText)]; WRITE[Account(spendLimitMinor, spendCurrency)]` |
| Connected accounts | Collection | Shows Google and Microsoft accounts connected for later connected actions with connection state, connects or reconnects a chosen provider account, and opens Disconnect account confirmation for a selected account | All | Secondary | `READ[ConnectedAccount(provider, providerAccountLabel, status, connectedAt)]; WRITE[ConnectedAccount(accountId, provider, providerAccountLabel, externalAccountId, secretReference, status, connectedAt, revokedAt, updatedAt)]` |
| Related destinations | Navigation | Opens Owner Profile for availability, preferences, and boundaries and Payment Methods for purchase funding | All | Secondary | `READ[OwnerProfile]; READ[PaymentMethod(status)]` |
| Disconnect account confirmation | Overlay | Opens from Connected accounts; blocks until confirmed or cancelled; shows the selected connected account and confirms disconnecting it and revoking its credential | All | Tertiary | `READ[ConnectedAccount(providerAccountLabel)]; WRITE[ConnectedAccount(status, revokedAt, updatedAt)]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Controls are being fetched | Progress indicator over the form |
| Screen | empty | No policy rule has been saved yet | Blank form stating that missing permission denies the action |
| Screen | error | Controls failed to load | Inline error with retry; unsaved edits remain in the form |
| Screen | offline | No connection | Cached controls readable; save and connection actions disabled |
| Policy rules | conflict | Two overlapping rules give different effects | Warning names both rules and states that the narrower rule governs until resolved |
| Policy rules | error | Rule save failed | Inline error with retry; previous rule stays |
| Spend limit and response design | error | Controls save failed | Inline error with retry; unsaved edits remain in the form |
| Connected accounts | empty | No connected account exists yet | Provider choice and connect action with no account listed |
| Connected accounts | error | Connected accounts failed to load | Inline error with retry over the list |
| Disconnect account confirmation | error | Disconnecting the account failed | Inline error with retry; the account stays connected |
| Disconnect account confirmation | offline | No connection when confirming disconnect | Confirm action disabled until reconnected |
