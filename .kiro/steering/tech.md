---
inclusion: always
---

# Tech stack and commands

- Swift 6, strict concurrency `complete`. SwiftUI apps, Metal shaders for ripple / frost / darkroom effects, CoreHaptics.
- Shared logic is the `EchoCore` Swift package (`Package.swift`). Apps are generated with XcodeGen from `project.yml`; never commit `Echo.xcodeproj`.
- Tests use Swift Testing (`@Test`, `#expect`).

## Commands
```bash
swift test                                        # EchoCore unit tests
python3 evals/run_eval_check.py check-redaction   # E6 zero-leak redaction eval
xcodegen generate
xcodebuild -project Echo.xcodeproj -scheme EchoMac -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Echo.xcodeproj -scheme EchoiOS -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```
Inside a sandboxed agent shell, add `--disable-sandbox` to `swift test` / `swift build`.

## Rules for changes
- Every change to `Sources/EchoCore` keeps `swift test` green and the redaction eval at zero leaks.
- New outbound data paths must call `PrivacyRedactor` and `EndpointSecurity`; add a seed case to `evals/desensitize_seed.jsonl` when a new kind of secret or PII is handled.
- `EchoEventStore` is append-only. Never rewrite or reorder stored lines.
- Never add real keys, tokens or personal data to the repo. Local presets go in `Apps/SharedUI/LocalSecrets.*` (git-ignored).
