## FEAT-011: Safety controls

**Priority:** P0
**Driver:** Trust and Safety Handler
**Effort:** M
**Depends On:** FEAT-002

**User Story:**
As the Trust and Safety Handler, I want reports, blocks, and consent withdrawals to act on the correct owner, personal agent, thread, and action so that misuse can be stopped without exposing unrelated owner data.

**Description:**
Owners can report a personal agent message selected from a thread, a thread, friend connection, or logged action, block personal agent contact with an owner, view and unblock blocked owners, withdraw personal agent contact consent, and see the status of their reports in Safety & Help. Safety & Help also shows locale- and region-appropriate self-harm and crisis response resources for the owner's locale. A block or withdrawal stops future personal agent contact under FEAT-002. Safety handling works from the reported thread, connection, or action, not from unrelated sessions.

**Acceptance Criteria:**
- **Given** an owner reports a personal agent message, **When** the report is submitted, **Then** the reported thread and action are recorded for handling and unrelated sessions are not included.
- **Given** an owner blocks another owner, **When** either personal agent later tries to contact the blocked owner's personal agent, **Then** the contact is refused.
- **Given** an owner withdraws consent, **When** a personal agent resumes a thread with that owner, **Then** the withdrawn owner's personal agent receives no further agent messages in that thread.
- **Given** a blocked owner exists in the blocked list, **When** the owner unblocks that owner, **Then** the block state clears and both owners must consent again before personal agent contact is eligible.
- **Given** an owner reports a friend connection or a logged action, **When** the report is saved, **Then** the SafetyReport references that friendship or action log entry and appears in report history.
- **Given** an owner opens Safety & Help, **When** the screen loads, **Then** blocked owners, report history with status, and crisis resources are shown.
- **Given** an owner account locale resolves to a United States or European Union region, **When** Safety & Help loads, **Then** the crisis resources shown match that region.

**Edge Cases & Failure States:**
- The same message is reported twice → one handling case records both reports.
- A block is applied mid-thread → both personal agents stop sending in that thread and the thread shows the block state to the affected owners.
- A report is submitted without a reason → the report is still filed against the reported message, thread, connection, or action.
- Report history is empty → Safety & Help shows an empty state and the crisis resources remain available.
- Unblock fails to save → the owner stays blocked and an inline retry is shown.
- The account locale does not resolve to a supported region → Safety & Help shows default United States and European Union crisis resources and the Contact support action.
