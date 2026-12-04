# Design: Kiroween 2026 submission readiness

## Overview
Docs-and-infra only change. No Swift source changes.

## Components
| Piece | Choice | Why |
|---|---|---|
| License | MIT in `/LICENSE` | GitHub detects it and shows it in About |
| Kiro context | `.kiro/steering/{product,tech,structure}.md` (`inclusion: always`) | Gives every Kiro session the product rules (no spoilers, redact before egress) and exact build commands |
| Spec | `.kiro/specs/kiroween-submission/` | This requirements → design → tasks flow |
| Hooks | `.kiro/hooks/*.kiro.hook` | On edit of `Sources/**/*.swift` run tests; on edit of redaction code run the eval |
| Live demo | `.github/workflows/pages.yml` uploads `prototype/` with the sandbox copied to `index.html` | Free, no server, works once the repo is public |
| Write-up | `docs/KIRO_USAGE.md` | Required "how Kiro was used" text, English |

## Risks
- GitHub Pages on a private repo needs a paid plan, so Pages is enabled after the repo is public.
- The test fixture `evals/desensitize_seed.jsonl` contains fake key-shaped strings (e.g. `AKIAIOSFODNN7EXAMPLE`). GitHub secret scanning may flag them; they are intentional redaction test inputs.
