## FEAT-009: Action log

**Priority:** P0
**Driver:** Maya
**Effort:** M
**Depends On:** FEAT-005, FEAT-008

**User Story:**
As Maya, I want a complete log of my personal agent's exchanges and actions so that I can inspect what happened and undo eligible actions.

**Description:**
Every personal agent exchange and action is recorded in the owner's action log with the acting personal agent, the thread or session, the action taken, and its result. The owner can filter and page through the log, open the linked owner session or friend thread, report a logged action under FEAT-011, retry a failed connected action or open its manual path under FEAT-008, and undo an eligible action after confirming where the connected provider supports undo. Denied approvals, refused actions, and failed actions are logged with their outcomes.

**Acceptance Criteria:**
- **Given** a personal agent sends a message or takes an action, **When** the owner opens the action log, **Then** an entry shows the acting personal agent, where it happened, what was taken, and the result.
- **Given** a logged action is eligible for undo and the connected provider supports undo, **When** the owner confirms undo, **Then** the action is reversed and the undo is appended to the log.
- **Given** a logged action cannot be undone, **When** the owner opens its log entry, **Then** the entry states that undo is unavailable for that action.
- **Given** an owner selects a filter for outcome, acting kind, date range, or the purchase preset, **When** the filter applies, **Then** only matching log entries appear and clearing the filter restores all entries.
- **Given** a log entry references an owner session, **When** the owner opens the linked session, **Then** Owner Session opens for that session.
- **Given** a log entry references a friend thread, **When** the owner opens the linked thread, **Then** Friend Thread opens for that thread.
- **Given** an owner reports a logged action, **When** the report is submitted, **Then** a SafetyReport is recorded against that action log entry and the report appears in Safety & Help.
- **Given** more log entries exist than the first page, **When** the owner loads more, **Then** older entries append below without duplicates.

**Edge Cases & Failure States:**
- Undo fails at the provider → the original entry stays unchanged and the failed undo is appended with its outcome.
- An action was denied or refused → the denial is logged and no successful action entry is created for it.
- The owner has no entries yet → the log shows an empty state naming the actions that will appear there.
- An undo confirmation is cancelled → no undo is appended and the entry stays unchanged.
- The linked session or thread was deleted → the log entry stays readable and states that the source is no longer available.
