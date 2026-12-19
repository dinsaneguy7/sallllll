# KioskKhata — Structural Changes & Concept Log (`STRUCTURAL_CHANGES.md`)

> Append-only log of **every concept change, workflow change, DB schema migration, and architecture shift**.
> **Do not read in full at startup** — only append new rows/ADRs or inspect recent history.

## Change Log
| Rev | Date | Scope | What Changed | Why | DB / Migration Impact | Affected Files |
|---|---|---|---|---|---|---|
| `SC-001` | 2026-12-19 | Baseline | Documented existing `v0.1` single-file prototype (`KioskKhata.html` using `localStorage['kk']`). | Establish ground truth before changing code or schema. | None (read-only audit). | `KioskKhata.html`, `docs/CACHE.md` |
| `SC-002` | 2026-12-19 | Concept / Auth | Deprecated biometric **face scanning** (owner, staff, customer). Replaced with **Owner PIN (4–6 digits, hashed)** and **Customer Name + Token**. | Simpler, privacy-friendly, fully offline UX aligned with v1.0 spec. | Dropped face fields; added `owners.pin_hash`, `owners.pin_salt`, `queue_customers.name`, `queue_customers.token_code`. | `docs/CONTEXT.md`, `docs/ARCHITECTURE.md`, `docs/ERRORS_REMAINING.md` |
| `SC-003` | 2026-12-19 | DB / Architecture | Designed normalized relational schema **`v1.0`** (SQLite DDL + IndexedDB mapping) replacing nested `S.tree[]` JSON blob & global `S.q`. | Enforce referential integrity, unique sibling names, daily token resets, leaf-only permissions, and clean future payment hooks. | New tables: `businesses`, `owners`, `staff`, `service_nodes`, `staff_service_permissions`, `daily_counters`, `queue_customers`, `schema_migrations`. | `docs/ARCHITECTURE.md` |
| `SC-004` | 2026-12-19 | Repo / Token Strategy | Created root `AGENTS.md` + `docs/` (8 `.md` files). Consolidated state/memory into `docs/CACHE.md` instead of separate `PROJECT_STATE.md` and `CHAT_MEMORY.md`. | Meet >5× token savings target without duplicating state across overlapping files. | None. | `AGENTS.md`, `docs/*.md` |
| `SC-005` | 2026-12-19 | Platform / CI-CD | Locked target stack as **Flutter (mobile app + Flutter Web)** with **all SDK setup, builds, analysis, and tests executed strictly in GitHub Actions** (no local Flutter install or builds). | Protect low-resource laptop; laptop is used only for editing code & docs. | None (SQLite canonical schema unchanged; Web uses IndexedDB/SQLite WASM adapter). | `AGENTS.md`, `docs/ARCHITECTURE.md`, `docs/CACHE.md`, `docs/UPDATES.md` |

## Mini-ADR Template (Copy When Concept / DB Changes)
```markdown
### ADR-00X: <Short Title> (YYYY-MM-DD, Schema v1.x)
- **Trigger / Concept Change:** What user workflow or business rule changed?
- **Decision:** New design choice made.
- **Schema / Code Impact:** Exact tables/columns added, altered, or deprecated; migration steps if data exists.
- **Trade-offs / Deferred:** Anything intentionally postponed.
```
