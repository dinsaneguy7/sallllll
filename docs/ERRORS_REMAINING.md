# KioskKhata — Errors & Spec Gaps Remaining (`ERRORS_REMAINING.md`)

> Prioritized backlog audited against Phase 3 (`SC-012`–`SC-017`, `v1.7`) Flutter implementation and [CONTEXT.md](CONTEXT.md) / [ARCHITECTURE.md](ARCHITECTURE.md) (`v1.7`).
> **0 open bugs** — all tracked issues through `E-018` are resolved in [ERRORS_FIXED.md](ERRORS_FIXED.md).
> - Phase 1 resolved: `E-001`, `E-003`, `E-006`, `E-007`, `E-008`, `E-013`.
> - Phase 2 resolved: `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`, `E-010`, `E-011`, `E-012`, `E-014`, `E-015`.
> - Phase 3 resolved: `E-016`, `E-017`, `E-018`.

## Open Errors (`v1.7`)

_None — 0 open bugs._

## Pending Live Verification

- **`E-018` (Flutter Web dialog/dropdown glitch fix, `39dd4cf` / `releasev0.001.22`):** Passed CI (`52652198359`, `No issues found!`). Awaiting user hard-refresh (`Ctrl+Shift+R`) re-test on `https://latest--merry-monstera-aee433.netlify.app`. If the blank/revert-adding-service glitch persists, capture the exact screen, tap sequence, and DevTools (`F12`) console error (also investigate `localStorage` ~5 MB quota / `QuotaExceededError` for base64 service images in `LocalDatabase`).
