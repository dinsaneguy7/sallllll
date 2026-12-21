# KioskKhata — Project Updates & Milestones (`UPDATES.md`)

> Append-only chronological changelog of features, spec revisions, and milestones.
> **Do not read in full at startup** — append 1 concise line per update.

| Date | Version | Type | Summary | Refs |
|---|---|---|---|---|
| 2026-12-19 | `v0.1` | Prototype | Baseline single-file prototype audited (`KioskKhata.html`, 207 lines, `localStorage['kk']`). | [CACHE.md](CACHE.md) |
| 2026-12-19 | `v1.0-spec` | Spec / Docs | Locked v1.0 domain spec, offline architecture, Context/ER/Workflow diagrams, SQLite DDL, and initialized `AGENTS.md` + `docs/` suite (8 files). Face scan deprecated; staff payments/billing/reports deferred. | [CONTEXT.md](CONTEXT.md), [ARCHITECTURE.md](ARCHITECTURE.md), [STRUCTURAL_CHANGES.md](STRUCTURAL_CHANGES.md) |
| 2026-12-19 | `v1.0-spec` | Policy / CI | Added **Flutter App + Flutter Web** target stack and **GitHub Actions-only** build/test/install rule to protect local laptop resources. | [AGENTS.md](../AGENTS.md), [STRUCTURAL_CHANGES.md](STRUCTURAL_CHANGES.md) |
| 2026-12-19 | `v1.0-phase1-docs` | Phase 1 Docs | Created [PHASE_1.md](PHASE_1.md) (Welcome Register/Login, Admin setup, Store details, Service Tree, Staff creation & leaf linking; no staff login accounts). Synced `CONTEXT.md`, `ARCHITECTURE.md`, `STRUCTURAL_CHANGES.md`, `CACHE.md`. | [PHASE_1.md](PHASE_1.md), [STRUCTURAL_CHANGES.md](STRUCTURAL_CHANGES.md) |

| 2026-12-19 | `v0.1.0-phase1` | Implementation | Scaffolded minimal Flutter app (`pubspec.yaml`, `lib/`, `test/`) + `.github/workflows/flutter_ci.yml` and implemented all Phase 1 screens (Welcome, Admin Register/Login, Setup Hub, Store Details, Service Tree CRUD, Staff CRUD & tri-state leaf linking, Co-Owners, Setup Preview & Readiness) with 5 unit test files. | [PHASE_1.md](PHASE_1.md), [STRUCTURAL_CHANGES.md](STRUCTURAL_CHANGES.md) |
- `2026-12-20` — Added `structure.md` documenting Phase 1 architecture, data structures, classes, functions, methods, variables, paradigms, and design patterns.
- `2026-12-20` — Pushed Phase 1 (`b5f12e6`) & CI fix (`6a93aa2`, `--no-fatal-infos` for Flutter 3.50 `material.dart` info). GitHub Actions run `50567614857` passed all checks (`analyze`, `test`, Web release build, Debug APK + artifacts).
- `2026-12-20` — Audited `ERRORS_REMAINING.md` against Phase 1 Flutter (`lib/`); moved 6 resolved items (`E-001`, `E-003`, `E-006`, `E-007`, `E-008`, `E-013`) to `ERRORS_FIXED.md` and scoped remaining items (`E-002`, `E-004`, `E-005`, `E-007b`, `E-009`–`E-012`) to Phase 2.
- `2026-12-20` — Added `dbschema.md` documenting schema `v1.0` (ER diagram, table definitions, `SharedPreferences` keys, canonical SQLite DDL, derived fields, and extension hooks).
- `2026-12-20` — Implemented **Service Visuals (`v1.1` / `SC-008`)**: `same_visuals` inheritance, `service_node_images` table, upload + URL offline caching (`image_picker`, `http`), `ServiceImageThumbnail`, gallery UI, and unit tests.
- `2026-12-20` — Implemented **Phase 2 (`SC-009`)**: Go Live PIN gate, `QueueEngine` (off-days/overnight shifts, greedy ETA, daily partitioning, `changeService`, start guard, `E-007b` delete guards), Customer Kiosk with `ServiceImageThumbnail`, mockup-inspired Owner Dashboard (no dummy data, placeholder `New Customer` button, 2-column Staff Status grid), and `test/queue_engine_test.dart`. Closed `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`–`E-012`.

- `2026-12-20`: Fixed `package:kioskkhata` → `package:kiosk_khata` imports in `test/queue_engine_test.dart` (`ea8888c`); Phase 2 (`SC-009`) verified green in CI run `50584281778` (`kioskkhata-web-releasev0.001.06`, `kioskkhata-android-debug-releasev0.001.06`).
- `2026-12-21` — Wired Owner Dashboard `New Customer` shortcut to `AppRoutes.kiosk` (`SC-010`).
- `2026-12-21` — Implemented **Direct Dashboard Launch & Staff Login (`v1.2` / `SC-011`)**: auto-open Dashboard when live (Setup Hub stays PIN-gated), auto-generated Staff IDs (`S-01`) + hashed passwords, `StaffLoginScreen` & `StaffStatusScreen`, locked dashboard toggles when not in Owner mode, and `test/staff_auth_test.dart`.
- `2026-12-21` — Verified **SC-011 (`v1.2`, `4f1a651`)** green in GitHub Actions CI run `50847142665` (5m32s) and synced `ARCHITECTURE.md`, `CONTEXT.md`, `ERRORS_REMAINING.md` to `v1.2`.
- `2026-12-21` — Patched **`E-014` & `E-015`**: auto-assign `staff_code` to owner-linked staff + backfill missing codes on `AppController.refresh()`, add `AdminLoginScreen(returnToCaller: true)`, Dashboard `Owner Unlock` button + owner-card PIN routing, `Owner? Unlock with PIN` link on `StaffLoginScreen`, and unit tests in `test/staff_auth_test.dart` (kept open in `ERRORS_REMAINING.md` awaiting manual confirmation).
- `2026-12-21` — CI run `50853944559` for `f029a40` passed green (5m1s on rerun after transient Maven Central HTTP 429 during Android Gradle download); `E-014`/`E-015` remain open awaiting manual verification.
