## Screen 4: Friend Connections

**Route:** `/friends`
**Device Classes:** All
**Purpose:** Let the owner invite mutual friends, respond to and manage personal agent contact invitations, organize consenting friends into friend groups, review or open friend threads, and stop unwanted contact.
**Visual Focus:** Friendship and consent list
**Design note:** Consent state owns each row; safety actions stay inside the row overflow sheet.
**Entry Points:** [Owner Sessions](02-owner-sessions.md), [Owner Session](03-owner-session.md), [Friend Thread](05-friend-thread.md), [Onboarding](11-onboarding.md), [Notifications](12-notifications.md), [Safety & Help](16-safety-help.md)
**Exit Points:** [Owner Sessions](02-owner-sessions.md), [Friend Thread](05-friend-thread.md), [Safety & Help](16-safety-help.md)

### Declared Assets

| Asset | Purpose | Block |
|---|---|---|
| No friend connections route | Show an owner with no mutual friend yet that personal agents connect only after both owners consent, and point to the invite action. | [Illustration Direction](../branding.md#illustration-direction) |

### Components

| Component | Type | Purpose | Available On | Priority | Data Source |
|---|---|---|---|---|---|
| App navigation shell | Library: App navigation shell | Gives persistent access to authenticated destinations and shows approval, notification, and agent status indicators | All | — | `READ[ApprovalRequest(status -> Slot.approvals), Notification(readAt -> Slot.notifications), PersonalAgent(status -> Slot.agent-status), LegalAcceptance(documentType -> Slot.legal-document, documentVersion -> Slot.legal-version, acceptedAt)]` |
| Friendship tabs (Tabs) | Input | Switches between received invitations, sent invitations, and all friendships | All | Secondary | `READ[Friendship(status)]` |
| Friendship list (List) | Data | Shows mutual friendships and invitations labeled with the other owner's display name, direction, per-owner consent, and block states; empty state shows the No friend connections route illustration | All | — | `READ[Friendship(accountAId, accountBId, accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]; READ[Account(displayName)]` |
| Consent response (Radio group) | Input | Lets the owner accept, decline, or withdraw for the selected invitation | All | Secondary | `WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, status)]` |
| Respond to invitation | Action | Records only the acting owner's consent decision for the selected friendship | All | Primary | `WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, status)]` |
| Invite email (Text field) | Input | Collects the exact email address of the mutual friend being invited; the server resolves it to the holding account | All | Secondary | `WRITE[Friendship(accountAConsentStatus)]` |
| Invite friend | Action | Sends the entered email for resolution to the holding account and invites that mutual friend to consent to personal agent contact | All | Secondary | `WRITE[Friendship(accountAId, accountBId, accountAConsentStatus)]` |
| Consent pending notice | Display | Shows invitations still awaiting the other owner's consent | All | — | `READ[Friendship(status)]` |
| Cancel invite | Action | Cancels a sent invitation that is still pending | All | Secondary | `WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, status)]` |
| Resend invite | Action | Resends a pending invitation to the invited owner | All | Secondary | `READ[Friendship(status)]` |
| Remove friend | Action | Opens Destructive confirmation to remove the selected active friend | All | Tertiary | `READ[Friendship(status)]` |
| Remove friend confirmation (Modal) | Library: Destructive confirmation | Confirms removing the selected friend and stops future personal agent contact for that pair | All | Tertiary | `READ[Account(displayName -> Slot.title)]; WRITE[Friendship]` |
| Unblock account | Action | Clears the selected block; both owners must consent again before contact is eligible | All | Secondary | `WRITE[Friendship(blockedByAccountId, status)]` |
| Open safety and help | Action | Opens Safety & Help to review blocked owners and report history | All | Secondary | `READ[SafetyReport(status)]` |
| Report or block friend | Action | Opens Report and Block for the selected friendship | All | Tertiary | `READ[Friendship(status)]` |
| Friend threads list (List) | Data | Shows every friend thread where the acting owner's personal agent is invited or joined, with purpose, joining state, and negotiation state | All | — | `READ[ThreadParticipant(joiningStatus)]; READ[FriendThread(purpose, status, negotiationStatus)]` |
| Review joining | Action | Opens Join Confirmation for the selected invited friend thread | All | Secondary | `READ[ThreadParticipant]` |
| Open friend thread | Action | Opens the selected joined Friend Thread | All | Secondary | `READ[FriendThread]` |
| Join confirmation (Bottom sheet) | Library: Join confirmation | Opens from Review joining; blocks until the acting owner confirms or declines only their own personal agent joining | All | Secondary | `READ[FriendThread(purpose -> Slot.purpose), ThreadParticipant(personalAgentId -> Slot.participants)]` |
| Friend group list (List) | Display | Shows owner-created friend groups and their consenting mutual-friend members | All | — | `READ[FriendGroup(name)]; READ[FriendGroupMember(memberAccountId)]` |
| Create friend group (Card) | Input | Creates a named friend group from consenting mutual friendships | All | Secondary | `WRITE[FriendGroup(ownerAccountId, name)]` |
| Friend group members (Checkbox group) | Input | Adds or removes consenting mutual friends in the selected friend group | All | Secondary | `READ[Friendship(status)]; WRITE[FriendGroupMember(friendGroupId, memberAccountId)]` |
| Save friend group | Action | Saves the displayed friend group and selected members for Agent Controls policy scope | All | Secondary | `WRITE[FriendGroup(name)]; WRITE[FriendGroupMember(friendGroupId, memberAccountId)]` |
| Delete friend group | Action | Opens Destructive confirmation to delete the selected friend group, its memberships, and the policy rules scoped to it | All | Tertiary | `READ[FriendGroup(name)]; READ[PolicyRule(actionCategory, scopeType, scopeFriendGroupId, effect)]` |
| Delete friend group confirmation (Modal) | Library: Destructive confirmation | Confirms deleting the selected friend group, its memberships, and every policy rule scoped to that group, naming each scoped rule; actions those rules covered fall back to the next matching rule or deny | All | Tertiary | `READ[FriendGroup(name -> Slot.title), PolicyRule(actionCategory, scopeType, scopeFriendGroupId, effect)]; WRITE[FriendGroup]; WRITE[FriendGroupMember]; WRITE[PolicyRule]` |
| Block or withdraw consent (Bottom sheet) | Overlay | Opens from a friendship row; blocks until the owner blocks, withdraws consent, or cancels | All | Tertiary | `WRITE[Friendship(accountAConsentStatus, accountBConsentStatus, blockedByAccountId, status)]` |
| Report and block (Bottom sheet) | Overlay | Opens from a friendship row; blocks until the owner submits a report, blocks, or cancels | All | Tertiary | `WRITE[SafetyReport(reporterAccountId, reportedAccountId, reportedFriendshipId, reasonCode, descriptionText, status)]; WRITE[Friendship(blockedByAccountId, status)]` |
| Friend connections feedback (Snackbar) | Feedback | Shows consent, invitation, group, report, and server-error outcomes inline | All | — | `READ[Screen state]` |

### States

| Scope | State | Condition | What the User Sees |
|---|---|---|---|
| Screen | loading | Friendships are being fetched | Progress indicator over the list region |
| Screen | empty | The owner has no mutual friend yet | No friend connections route illustration with the invite action |
| Screen | error | Friendships failed to load, a consent change failed, or the entered email matches no account | Inline error with retry; no consent state changes, and no friendship is created when the entered email matches no account |
| Screen | offline | No connection | Cached friendships readable; invite and consent actions disabled |
| Block or withdraw consent (Bottom sheet) | error | Block or withdrawal submission failed | Inline error with retry inside the sheet |
| Report and block (Bottom sheet) | error | Report or block failed to save | Inline error with retry inside the sheet |
| Remove friend confirmation (Modal) | error | Friend removal failed | Inline error with retry; the friendship stays active |
| Remove friend confirmation (Modal) | offline | No connection when confirming removal | Confirm action disabled until reconnected |
| Friend group list (List) | empty | No friend group exists yet | Prompt to create a first friend group from consenting mutual friendships |
| Friend threads list (List) | empty | No invited or joined friend thread exists yet | Prompt to state a goal in Owner Session to propose a first friend thread |
| Join confirmation (Bottom sheet) | error | Joining confirmation failed to save | Inline error with retry; the personal agent has not joined |
| Join confirmation (Bottom sheet) | offline | No connection when confirming joining | Confirm action disabled until reconnected |
| Delete friend group confirmation (Modal) | error | Friend group deletion failed | Inline error with retry; the friend group, its memberships, and its scoped policy rules stay unchanged |
| Delete friend group confirmation (Modal) | offline | No connection when confirming friend group deletion | Confirm action disabled until reconnected |
