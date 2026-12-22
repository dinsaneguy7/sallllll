# KioskKhata — Errors & Spec Gaps Remaining (`ERRORS_REMAINING.md`)

> Prioritized backlog audited against Phase 2 (`SC-009`–`SC-011`, `v1.2`) Flutter implementation and [CONTEXT.md](CONTEXT.md) / [ARCHITECTURE.md](ARCHITECTURE.md) (`v1.2`).
> **0 open bugs** — all tracked issues through `E-015` are resolved and verified in [ERRORS_FIXED.md](ERRORS_FIXED.md).
> - Phase 1 resolved: `E-001`, `E-003`, `E-006`, `E-007`, `E-008`, `E-013`.
> - Phase 2 resolved: `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`, `E-010`, `E-011`, `E-012`, `E-014`, `E-015`.

## Open Errors (`v1.5`)

| ID | Logged | Severity | Area / Files | Issue | Current Status |
|---|---|---|---|---|---|
| `E-016` | 2026-12-22 | High | `lib/domain/services/queue_engine.dart`, `lib/presentation/dashboard/owner_dashboard_screen.dart`, `test/queue_engine_test.dart` | In multi-service bookings, a second staff member could start another service on a customer who was already actively being served by someone else. Rule expanded in `SC-014` (`v1.5`): hands-on locks per customer & per staff, buffer frees staff, and preferred-staff override requires a pre-added reason. | **Patched (`FIX-004` + `SC-014` / `v1.5`) — awaiting CI & manual confirmation.** |
