## FEAT-010: Memory controls

**Priority:** P0
**Driver:** Elena
**Effort:** M
**Depends On:** FEAT-003

**User Story:**
As Elena, I want to view, correct, and delete what my personal agent remembers so that wrong or stale details do not carry into future sessions.

**Description:**
The owner can view the confirmed memory their personal agent carries across sessions, add a remembered detail directly, correct a remembered detail, and delete a remembered detail after confirming the deletion. Unconfirmed session content does not become carried memory until the owner confirms it.

**Acceptance Criteria:**
- **Given** confirmed memory exists, **When** the owner opens memory controls, **Then** each remembered detail is shown for review.
- **Given** a remembered detail is wrong, **When** the owner corrects it, **Then** later sessions use the corrected detail.
- **Given** the owner opens delete on a remembered detail, **When** they confirm the deletion, **Then** the detail is marked deleted and a later session no longer uses it.
- **Given** the owner adds a new remembered detail with a label and text, **When** they save it, **Then** an active ConfirmedMemory record exists and later sessions may use it.
- **Given** the owner cancels a delete confirmation, **When** the dialog closes, **Then** the detail stays active and unchanged.

**Edge Cases & Failure States:**
- The owner corrects a detail to an empty value → the correction is refused and the existing detail stays until the owner replaces or deletes it.
- The owner adds a remembered detail with an empty label or empty text → the save is refused and no record is created.
- Memory is empty → memory controls show an empty state and no carried detail is invented in later sessions.
- A detail was discussed but never confirmed → it is not carried into a later session as memory.
- Deletion fails to save → the detail stays active and an inline retry is shown.
