---
inclusion: always
---

# Repository structure

| Path | What lives there |
|---|---|
| `Sources/EchoCore/` | Shared logic: event store, models, redaction, LLM and Second Brain clients, rank / wager / milestone game rules |
| `Sources/EchoRedactCLI/` | CLI used by the redaction eval |
| `Tests/EchoCoreTests/` | Swift Testing suites (invariants, regressions, game rules) |
| `Apps/EchoiOS/` | iPhone / iPhone Duo app (hinge postures, frost unseal, voice capture) |
| `Apps/EchoMac/` | Menu bar app, global hotkey quick input bar, git context, Sunday review |
| `Apps/SharedUI/` | SwiftUI views and Metal shaders shared by both apps |
| `evals/` | Redaction seed set and eval runner |
| `prototype/` | Single-file HTML interaction sandbox (published as the live web demo) |
| `docs/` | Planning, consent template, audit and re-review reports |
| `.kiro/` | Kiro steering, specs and hooks |

Put new shared logic in `EchoCore` with a test; keep platform code in the app folders.
