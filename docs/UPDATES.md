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
