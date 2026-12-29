## FEAT-006: Owner controls

**Priority:** P0
**Driver:** Maya
**Effort:** M
**Depends On:** FEAT-001

**User Story:**
As Maya, I want to set what my personal agent may do for each friend or group, how it responds, and what it knows about me so that its autonomy stays inside rules I chose.

**Description:**
Each owner sets policy by action category (messaging, scheduling, data sharing, purchases) and by relationship or friend group, including all friends, covering what the personal agent may answer, decide, spend, or share. The owner can remove a policy rule, and a conflict warning names any broader and narrower rule that overlap before the owner saves. Deleting a friend group asks the owner to confirm through a destructive confirmation that names every policy rule scoped to that group, then deletes the group, its memberships, and those policy rules in the same transaction; actions those rules covered fall back to the next matching rule or deny. The owner also designs how the personal agent responds, within Envoy disclosure rules, and maintains the owner profile the personal agent carries: availability, preferences, and boundaries. Where no policy permits an action, the personal agent does not take it.

**Acceptance Criteria:**
- **Given** an owner permits scheduling for a friend group and not for a wider group, **When** the personal agent handles a scheduling request from each group, **Then** it acts for the permitted group and requests approval for the wider group.
- **Given** an owner sets a response design, **When** the personal agent answers in an owner session or a friend thread, **Then** the answer follows that design and still names the acting personal agent.
- **Given** no policy permits an action category for a relationship, **When** the personal agent is asked to take that action, **Then** it does not take the action and tells the owner that no permission covers it.
- **Given** an owner saves a rule scoped to all friends, **When** the policy list is shown, **Then** the rule appears for every friend without a narrower rule.
- **Given** an owner deletes a policy rule, **When** the deletion is saved, **Then** the rule no longer appears and actions it covered fall back to the next matching rule or deny.
- **Given** a friend group has policy rules scoped to it, **When** the owner chooses Delete friend group, **Then** a destructive confirmation names each policy rule scoped to that group with its action category and effect before deletion can be confirmed.
- **Given** the owner confirms deletion of a friend group with scoped policy rules, **When** the deletion completes, **Then** the friend group, its memberships, and every policy rule scoped to that group are deleted together and actions those rules covered fall back to the next matching rule or deny.
- **Given** two overlapping policy rules give different effects, **When** the owner edits either rule, **Then** a conflict warning names both rules before saving and the narrower rule still governs until resolved.
- **Given** an owner saves owner profile availability, preferences, or boundaries, **When** a later personal agent step uses the profile, **Then** the saved values are available inside that owner's policy.

**Edge Cases & Failure States:**
- Two policies conflict for the same friend → the narrower permission wins until the owner resolves the conflict.
- A policy change lands mid-thread → the new policy governs the next personal agent action and past messages are not rewritten.
- Response design conflicts with disclosure rules → disclosure wins and the personal agent stays named as an agent in every message header.
- An owner clears all profile fields → the profile saves as empty and later agent steps treat the detail as not provided.
- A friend group deletion fails after the owner confirms → the friend group, its memberships, and its scoped policy rules stay unchanged and an inline retry is shown; no partial deletion occurs.
- A friend group has no policy rule scoped to it → the destructive confirmation names no policy rule and deletion proceeds.
