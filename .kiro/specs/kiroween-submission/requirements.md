# Requirements: Kiroween 2026 submission readiness

## Introduction
Make the Echo repository meet the Kiroween 2026 submission rules (deadline 2026-12-04 14:00 PT) without changing app behavior.

## Requirement 1: Open source
**User story:** As a judge, I want a public, licensed repo, so that I can read and run the code.
1. WHEN the repo is viewed on GitHub THEN the About panel SHALL show an OSI license (MIT).
2. WHEN the repo is made public THEN it SHALL contain no real keys, tokens or personal data.

## Requirement 2: Kiro usage is visible
**User story:** As a judge, I want to see how Kiro was used, so that I can score Technological Implementation.
1. The repo root SHALL contain `/.kiro` with steering, specs and hooks, and `.gitignore` SHALL NOT exclude it.
2. The repo SHALL contain an English write-up of how Kiro was used (`docs/KIRO_USAGE.md`) that is honest about what was built with which tool.

## Requirement 3: Live demo
**User story:** As a judge without an iPhone Duo, I want a link I can open, so that I can try the interaction.
1. WHEN code is pushed to `main` THEN GitHub Pages SHALL publish `prototype/echo_sensory_sandbox.html` as the site index.
2. The README SHALL link the live demo and the demo video.

## Requirement 4: English materials
1. The README SHALL start with an English overview, build steps and links; the Chinese text stays below.

## Requirement 5: No regressions
1. `swift test` SHALL stay green (15 tests).
