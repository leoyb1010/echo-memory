---
inclusion: always
---

# Product: Echo (回声)

Echo lets you send today's judgment to your future self. When the date arrives, the app reminds you, and you wipe away the frost by hand to compare what you thought with what happened.

## Users
- People who want to check their own predictions, estimates and decisions over time.
- Primary devices: iPhone (including the foldable iPhone Duo) and Mac.

## Non-negotiable product rules
- No spoilers: a sealed echo must never be shown, searched or uploaded before it is due.
- Privacy first: data stays on device / the user's own iCloud. Anything leaving the device (custom LLM, Second Brain gateway, share cards) goes through `PrivacyRedactor` first.
- Network endpoints are HTTPS only (localhost and `.local` excepted for debugging).
- API keys live in the Keychain, never in source or logs.
- Copy is short and calm. UI language is Chinese first; submission materials are English.
