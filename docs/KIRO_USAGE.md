# How Kiro was used to build Echo

> Written for the Kiroween 2026 submission. Keep every statement here true: judges compare it with the repo history.

## Disclosure: what came before Kiro Crew
- Repo created 2026-11-25 (inside the Submission Period, which started 2026-10-30). No code from earlier projects was copied in.
- The first version (commits `48d0024`, `493f133`, `82541dc`, all 2026-11-25) was built with several AI coding tools: Kiro, Claude Code, Google Antigravity and OpenAI Codex.
- Verified trace: a Claude Code session on the author's MacBook Air ran from 06:39 to 06:57 UTC on 2026-11-25 and produced commit `82541dc` (security hardening, privacy cleanup, rank system). Session logs for the other tools live on machines not checked for this write-up.
- From 2026-12-04 the project is maintained with Kiro (Kiro Crew on Kiro CLI), using the steering, spec and hooks in `/.kiro`.

## Kiro Crew (2026-12-04)
Kiro Crew (the Kiro agent layer on top of Kiro CLI) was used to get the project submission-ready:
- Read the official rules and turned them into a spec: `.kiro/specs/kiroween-submission/` (requirements in EARS style → design table → task list with owner tasks left open).
- Audited the repo for secrets and personal data before making it public. The only key-shaped strings are intentional fake fixtures in `evals/desensitize_seed.jsonl`.
- Ran `swift test` (15/15 passing) in its sandboxed shell, which needed `--disable-sandbox` for SwiftPM; that detail is now in the tech steering doc so future sessions do not lose time on it.
- Added the GitHub Pages workflow that turns the single-file HTML interaction sandbox into the live demo.

## Steering docs
`.kiro/steering/` holds three always-included docs:
- `product.md`: the rules Kiro must never break. No spoilers before an echo is due, redact before anything leaves the device, HTTPS only, keys only in Keychain.
- `tech.md`: Swift 6 strict concurrency, XcodeGen, exact test and build commands.
- `structure.md`: where each kind of code goes.

The product rules matter most. Echo's value depends on "you cannot peek early", and a helpful agent will happily add a preview or a search result that leaks a sealed echo. Putting that invariant in steering makes it part of every request.

## Agent hooks
- `core-tests-on-save`: on save of any `Sources/**/*.swift` or `Tests/**/*.swift`, run `swift test` and fix failures without weakening tests.
- `redaction-guard`: on save of the redactor, endpoint guard, LLM client, Second Brain client, share builder or the seed set, run the zero-leak redaction eval. A leak is a release blocker.

## Bug fix with a spec: Mac cold-start ledger (2026-12-04)
The re-review report left an open P1: on the Mac, pressing `⌥⌘E` right after launch, before the ledger loaded, made new events reuse `localSeq = 1` and shrank the in-memory ledger to one event. Kiro Crew fixed it spec-first in `.kiro/specs/mac-coldstart-ledger/`:
1. **Requirements**: EARS-style acceptance criteria. Appending to an unloaded store must continue the sequence, keep history and keep "Ask Echo" working.
2. **Design**: compared fixing the one UI entry point with a lazy load inside the `EchoEventStore` actor. Chose the store, because one guard protects every caller (hotkey, App Intents, iOS) and it can be tested without AppKit.
3. **Tasks**: wrote the test first and watched it fail on the old code (5 failed expectations, `localSeq` 1 instead of 3). Then a 6-line fix. Then `swift test` 16/16 and an `EchoMac` `xcodebuild` that succeeded.

The spec made the agent check the root cause before patching. The obvious patch was "await bootstrap in the hotkey handler". It would have left App Intents with the same bug.

## Specs vs vibe coding
The product was built with Kiro (alongside the other tools named in the disclosure above). It was then tested with Xcode tests and with web simulation tests on the GitHub Pages interaction sandbox (https://leoyb1010.github.io/echo-memory/). Kiro was used again to fix several patches, and those changes were committed.

That work sits on the steering, specs and hooks already in `/.kiro`:

- **Steering.** `.kiro/steering/product.md` is always included and holds the rules Kiro must not break: no spoilers before an echo is due, redact before anything leaves the device, HTTPS only, keys only in the Keychain. `.kiro/steering/tech.md` records the stack and the commands for `swift test`, the redaction eval, `xcodegen` and `xcodebuild` (EchoMac and EchoiOS). `.kiro/steering/structure.md` says where shared logic, app code and the `prototype/` web sandbox belong.
- **Specs.** `.kiro/specs/kiroween-submission/` is a requirements → design → tasks spec that made the repo submission-ready (MIT license, the `/.kiro` tree, the English README and this write-up, the GitHub Pages workflow) without changing app behavior. `.kiro/specs/mac-coldstart-ledger/` is a later, spec-first patch for the Mac cold-start ledger bug in the previous section: EARS-style requirements, a design that chose a store-level lazy load over a one-off hotkey fix, then a failing test and the fix. One of the patches fixed with Kiro and then committed is this ledger fix; this write-up does not invent details for the others.
- **Hooks.** `.kiro/hooks/core-tests-on-save.kiro.hook` is set to run `swift test` when a Swift file under `Sources/` or `Tests/` is saved, and to fix failures without weakening tests. `.kiro/hooks/redaction-guard.kiro.hook` is set to run the zero-leak redaction eval when the redactor, outbound clients, share builder or the seed set change.

## MCP
MCP servers used:
- GitHub MCP server, for repo, commit and pull-request work.
- Antigravity.
