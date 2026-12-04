# Requirements: Mac cold-start hotkey must not corrupt the ledger

## Introduction
Fixes Residual-P1-02 from `docs/03_Carbon复审验收报告.md`. EchoMac is a menu bar app. If the user presses `⌥⌘E` right after launch, before the ledger has loaded, the quick input bar talks to an `EchoEventStore` whose `load()` has not run yet. Then:
- "Ask Echo" finds nothing, because the in-memory event list is empty.
- Sealing a new echo writes `localSeq = 1` again, a duplicate of an event already on disk, and the app's ledger shrinks to just the new event.

`QuickInputBarController.toggle` starts `bootstrap()` but does not wait for it, so the race stays open in the UI layer. The fix belongs in the store, where every caller is protected.

## Requirement 1: Append never reuses a sequence number
**User story:** As a user who presses the hotkey right after login, I want my new echo saved after my old ones, so that no history is lost or duplicated.
1. WHEN `append` is called on a store whose `load()` has not run THEN the store SHALL load the file first.
2. WHEN the file already holds N events from this device THEN the appended event SHALL get `localSeq = N + 1`.
3. WHEN an event is appended to an unloaded store THEN `currentState()` SHALL contain the old events plus the new one.

## Requirement 2: Ask Echo works before the first load
1. WHEN `askEcho` is called on an unloaded store THEN it SHALL search the events on disk, under the same no-spoiler rules.

## Requirement 3: No change for loaded stores
1. WHEN `load()` has already run THEN `append` SHALL NOT read the file again.
2. All existing tests SHALL stay green.
