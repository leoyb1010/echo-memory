# Design: lazy load inside EchoEventStore

## Options considered
| Option | Result |
|---|---|
| A. Await `bootstrap()` in `QuickInputBarController.toggle` before showing the panel | Fixes only this one entry point. App Intents and other callers can hit the same bug. Can't be unit tested without AppKit. |
| B. Lazy load inside `EchoEventStore` (chosen) | One guard covers every caller. `EchoEventStore` is an actor, so the check and the load run together without races. Easy to test in `swift test`. |

## Change
- Add `private var hasLoaded = false` to `EchoEventStore`.
- Set `hasLoaded = true` at the end of each path through `load()`.
- Add `private func ensureLoaded() throws { if !hasLoaded { _ = try load() } }`.
- Call `ensureLoaded()` first in `append(payload:at:)`, and as `try? ensureLoaded()` first in `askEcho(query:)`.

## Testing
A new Swift Testing case writes 2 events with one store and then opens a second store on the same folder without calling `load()`:
- appending gives `localSeq == 3`;
- `currentState()` holds all 3 events;
- the file has 3 lines with distinct `(deviceId, localSeq)`;
- `askEcho` on another fresh, unloaded store finds an opened echo.

The test fails on the old code (`localSeq == 1`) and passes after the change.
