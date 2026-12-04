# How Kiro was used to build Echo

> Written for the Kiroween 2026 submission. Keep every statement here true: judges compare it with the repo history.

## Disclosure: what came before Kiro
- Repo created 2026-11-25 (inside the Submission Period, which started 2026-10-30).
- Commits `48d0024`, `493f133`, `82541dc` (2026-11-25) were built with: **[OWNER: fill in the tools you actually used, e.g. "Kiro IDE", "Kiro CLI", or another assistant]**.
- No pre-existing code from earlier projects was copied in, except standard Apple frameworks. **[OWNER: confirm or correct]**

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

## Specs vs vibe coding
**[OWNER: describe honestly how you used specs vs. chat, if you used Kiro for the app itself.]**

## MCP
**[OWNER: list MCP servers you used, if any, and what they enabled.]**
