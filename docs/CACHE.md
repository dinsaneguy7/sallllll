# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **Phase 1 + Service Visuals (`v1.1` / `SC-008`) implemented** — push to `main` to verify in GitHub Actions CI before Phase 2.
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`).
- **Schema Version:** `v1.1` (`AppDatabase` contract implemented via `LocalDatabase` using `shared_preferences` JSON tables for Android/Web parity + `InMemoryDatabase` for tests; SQLite/Drift swap deferred to Phase 2+).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) (Phase 1 structures, classes, methods, paradigms, patterns) | [dbschema.md](../dbschema.md) (v1.0 ER diagram, tables, SQLite DDL & keys).
- **Deferred Scope:** Staff login accounts, Customer kiosk/queue/dashboard (Phase 2+), payments/payroll, billing, receipts, revenue reports, charts, cloud sync.
- **Errors Status:** **0 open Phase 1 errors.** (`E-001`, `E-003`, `E-006`, `E-007`, `E-008`, `E-013` moved to [ERRORS_FIXED.md](ERRORS_FIXED.md); remaining `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`–`E-012` are Phase 2 queue/kiosk features.)
- **Next Step (New Chat):** Smoke-test the downloaded CI artifacts (`kioskkhata-web-build`, `kioskkhata-android-debug-apk`) and begin **Phase 2 planning** (Customer Kiosk + Live Queue & ETA Engine + Owner Dashboard).

## Key Invariants (Quick Ref)
- **Service Tree:** Unlimited depth. Leaf (`has_children = 0`) = bookable + priced + time rule. Branch (`has_children = 1`) = display only; `same_price = 1` sets `common_price` inherited by descendants. Sibling names unique (case-insensitive).
- **Price:** `effectivePrice(leaf) = nearestAncestorWithSamePrice?.commonPrice ?? leaf.ownPrice`.
- **Duration `[best, worst]` (min):** Fixed → `[dur, dur]`. Dynamic → `[min, max + buffer]`.
- **Permissions:** Stored ONLY as `(staff_id, leaf_node_id)`. Branch states (`checked` / `unchecked` / `mixed`) are derived.
- **Admin Auth:** Salted iterated HMAC-SHA256 (`PinHasher`, 10k iterations). Plaintext PIN never persisted. Co-owners can only be added inside authenticated session. No staff logins.
- **Presence & ETA (Phase 2):** `present = (attendance == 'in') AND (not weekly off-day) AND (shiftStart <= now < shiftEnd)`. Greedy token-ordered assignment by `[worstEnd, bestEnd]`.

## Phase 1 Code Map (`lib/` & `test/`)
| Path | Responsibility |
|---|---|
| `pubspec.yaml`, `analysis_options.yaml` | Minimal deps (`crypto`, `shared_preferences`, `image_picker`, `http`, `flutter_lints`) |
| `.github/workflows/flutter_ci.yml` | Generates missing `android/`/`web/` safely, runs `pub get`, `analyze`, `test`, web release build, debug APK |
| `lib/main.dart`, `lib/app/app.dart`, `lib/app/routes.dart` | Boot, Material 3 offline theme, `AppScope` (`InheritedNotifier`), named routes |
| `lib/core/db/app_database.dart` | Abstract `AppDatabase` (`v1.0` contract) + `InMemoryDatabase` |
| `lib/core/db/local_database.dart` | Cross-platform offline `shared_preferences` JSON table adapter |
| `lib/core/security/pin_hasher.dart` | Salted iterated HMAC-SHA256 PIN hashing & constant-time verify |
| `lib/core/validation/validators.dart` | Phone(10), PIN(4-6), email, HH:MM, shift, positive/non-neg ints |
| `lib/domain/models/models.dart` | `Business`, `Owner`, `Staff`, `ServiceNode`, `StaffServicePermission`, `ReadinessReport`, `DurationRange`, `TriState` |
| `lib/domain/services/auth_service.dart` | Register primary/co-owner, optional owner-as-staff, PIN login + 5-fail cooldown |
| `lib/domain/services/business_service.dart` | Store details validation & save |
| `lib/domain/services/service_tree_service.dart` | Unlimited-depth CRUD, price inheritance, duration ranges, soft-delete subtree |
| `lib/domain/services/staff_service.dart` | Staff CRUD (no login), leaf-only permission persistence, tri-state calc |
| `lib/domain/services/readiness_service.dart` | Live blocking errors & amber warnings |
| `lib/domain/services/app_controller.dart` | App-wide `ChangeNotifier` with in-memory `currentOwnerId` session |
| `lib/presentation/welcome/welcome_screen.dart` | First-run (`Register` primary) vs returning (`Login` primary) |
| `lib/presentation/auth/admin_register_screen.dart` | Admin & co-owner registration form |
| `lib/presentation/auth/admin_login_screen.dart` | Owner selector (if >1) + PIN login |
| `lib/presentation/setup/setup_hub_screen.dart` | Checklist & live badges, logout |
| `lib/presentation/setup/business_form_screen.dart` | Store details + hours + off-days chips |
| `lib/presentation/setup/service_tree_screen.dart` | Breadcrumb drill-down + edit/soft-delete |
| `lib/presentation/setup/service_node_form_screen.dart` | Branch/leaf form, inherited price, fixed/dynamic time |
| `lib/presentation/setup/staff_list_screen.dart` | Staff list (`(Owner)` tag), shift, remove |
| `lib/presentation/setup/staff_form_screen.dart` | Staff create/edit, optional shift, `provides_all` |
| `lib/presentation/setup/staff_service_link_screen.dart` | Tri-state checkbox tree picker (saves leaf IDs only) |
| `lib/presentation/setup/co_owners_screen.dart` | List owners + add co-owner |
| `lib/presentation/setup/setup_preview_screen.dart` | By Staff / By Service views + errors/warnings banner |
| `test/*_test.dart` (5 files) | `pin_hasher`, `auth_service`, `service_tree_service`, `staff_permissions`, `readiness_service` |

## Session Memory (Rolling, max 5 bullets)
- `2026-12-19`: Created `AGENTS.md` + `docs/` suite (8 files) from user spec & `KioskKhata.html` audit.
- `2026-12-19`: Added **Flutter + Flutter Web** target & **GitHub Actions-only** build/test/install rule (`SC-005`).
- `2026-12-19`: Created **Phase 1 spec** ([PHASE_1.md](PHASE_1.md), `SC-006`).
- `2026-12-19`: Built complete **Phase 1 Flutter app + unit tests + CI workflow** (`SC-007`), using `shared_preferences` JSON table adapter behind `AppDatabase` for zero-WASM CI stability.
- `2026-12-19`: Milestone reached — stop and start a fresh chat for GitHub push/CI verification and Phase 2 planning.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata in g:\My Drive\Kiosk.
Follow AGENTS.md strictly:
1. Read ONLY docs/CACHE.md first (do NOT read KioskKhata.html or append-only logs in full).
2. Read specific lib/ or docs/ files only as needed.
3. Flutter + Flutter Web builds, tests, `pub get`, `analyze`, and SDK installs run ONLY in GitHub Actions (never on my laptop).
4. Log any concept/workflow/DB change in docs/STRUCTURAL_CHANGES.md, docs/UPDATES.md, and refresh docs/CACHE.md.
5. Warn me and stop when this chat grows large (~15+ heavy turns or after a milestone).

Task: Verify Phase 1 GitHub Actions CI (.github/workflows/flutter_ci.yml) — help commit/push if needed, fix any analyze/test/build issues reported by CI, and confirm Phase 1 Definition of Done before starting Phase 2.
```
