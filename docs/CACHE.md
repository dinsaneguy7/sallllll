# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **v2.0 Milestone 2 (`SC-030`)** on top of `SC-029` (`60bdc53`, CI `52800437754` green). **0 open bugs.**
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`), auto-deploying free preview to `https://latest--merry-monstera-aee433.netlify.app` (`--alias=latest`).
- **Schema Version:** Local `v1.10` (`AppDatabase` via `LocalDatabase` `shared_preferences` JSON tables + `kk_sync_config`) | Remote Supabase `v2.0` (12 multi-tenant/multi-branch tables, RLS enabled, `anon` helper execute revoked, Realtime publication active).
- **Supabase Project:** `KioskKhata` (`utauiiigbpkaqheypemq`, `ap-southeast-1`, Postgres 17.12, `https://utauiiigbpkaqheypemq.supabase.co`, `ACTIVE_HEALTHY`).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) | [dbschema.md](../dbschema.md) | [features.md](../features.md).
- **Deferred Scope:** Staff payments/payroll, commissions, formal receipts, face recognition/biometrics, Supabase Auth user signup/onboarding wizard & multi-branch switcher UI.
- **Errors Status:** **0 open bugs.** `E-016`–`E-018` recorded in [ERRORS_FIXED.md](ERRORS_FIXED.md).
- **Next Step:** Verify `SC-030` CI build green, then build **Milestone 3**: Supabase Auth onboarding/tenant provisioning flow, branch switcher, and end-to-end live multi-device sync testing.

## Key Invariants (Quick Ref)
- **Sync Modes (`SyncMode`):** `offline_only` (zero network calls), `hybrid` (default — local write first, debounced push/pull + graceful offline fallback), `cloud_only` (fails closed when unreachable).
- **Service Tree:** Unlimited depth. Leaf (`has_children = 0`) = bookable + priced + time rule. Branch (`has_children = 1`) = display only; `same_price = 1` sets `common_price`, `same_visuals = 1` shares images with descendants.
- **Price & Duration:** `effectivePrice(leaf) = nearestAncestorWithSamePrice?.commonPrice ?? leaf.ownPrice`. Fixed → `[dur, dur]`. Dynamic → `[min, max + buffer]`.
- **Permissions:** Stored ONLY as `(staff_id, leaf_node_id)`. Branch states (`checked` / `unchecked` / `mixed`) are derived.
- **Delete Guards (`E-007b`):** `softDeleteSubtree()` & `deactivateStaff()` block deletion while referenced by waiting/active queue rows.
- **Admin & Staff Auth:** Salted iterated HMAC-SHA256 (`PinHasher`, 10k iterations) for both Owner PINs and Staff passwords. Live store auto-opens `OwnerDashboardScreen` without PIN; Setup Hub requires Owner PIN.
- **Presence & ETA (`QueueEngine`):** `isStaffPresent()` enforces `isActive`, `attendanceStatus == 'in'`, business `offDays`, and overnight shifts. Greedy assignment by `[worstEnd, bestEnd]`.

## Code Map (`lib/` & `test/`)
| Path | Responsibility |
|---|---|
| `pubspec.yaml`, `.github/workflows/flutter_ci.yml` | Minimal deps (`camera`, `crypto`, `shared_preferences`, `image_picker`, `http`, `material_ui`, `web_socket_channel`) & CI-only build/test/analyze |
| `supabase/migrations/20261230000001_v2_multitenant_schema.sql` | 12-table multi-tenant/multi-branch Postgres schema + RLS + Realtime publication |
| `lib/main.dart`, `lib/app/{app,routes}.dart` | Boot (auto-opens Dashboard when live), Material 3 offline theme, `AppScope`, routes incl. `/dashboard`, `/kiosk`, `/analytics`, `/settings/sync` |
| `lib/core/db/{app,local}_database.dart` | `AppDatabase` (`v1.10` + `kk_sync_config`) + `InMemoryDatabase` + `shared_preferences` adapter |
| `lib/core/sync/sync_config.dart` | `SyncMode` (`offlineOnly`/`hybrid`/`cloudOnly`), `DeviceRole`, `SyncConfig` JSON codec |
| `lib/core/sync/sync_mappers.dart` | Pure bidirectional mappers between local v1.10 Dart models & Supabase v2.0 rows |
| `lib/core/sync/supabase_rest_client.dart` | Cross-platform `package:http` PostgREST + Auth client (`signInWithPassword`, `upsertRows`, `fetchRows`, `checkHealth`) |
| `lib/core/sync/supabase_realtime_listener.dart` | Phoenix v1.0.0 WebSocket Realtime listener (`postgres_changes` scoped by `branch_id`) |
| `lib/core/sync/sync_engine.dart` | Orchestrates Offline-Only / Hybrid / Cloud-Only sync, debounced push/pull, last-write-wins, Realtime trigger |
| `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart` | PIN hashing/verify, phone/PIN/email/HH:MM/shift validators |
| `lib/domain/models/models.dart` | Business, Owner, Staff, ServiceNode, ServiceNodeImage, DailyCounter, QueueCustomer, AttendanceLog, QueueSnapshot |
| `lib/domain/services/*.dart` | `auth`, `business`, `service_tree`, `staff`, `readiness`, `image_cache`, `queue_engine`, `analytics_service`, `app_controller` |
| `lib/presentation/settings/sync_settings_screen.dart` | `/settings/sync`: SyncMode selector cards, Supabase URL/key/tenant/branch/device config, Auth sign-in, live Sync/Realtime status |
| `lib/presentation/setup/*.dart` | Setup Hub (incl. Cloud Sync & Mode, Analytics, Dashboard, Kiosk tiles), Business, Service Tree/Form, Staff/Link, Co-Owners, Preview |
| `lib/presentation/{welcome,auth,kiosk,dashboard,analytics,staff}/*.dart` | Welcome, Admin auth, Kiosk (multi-service + edit), Dashboard, Analytics (6 tabs), Staff login/status |
| `test/*_test.dart` (12 files) | Existing 10 suites + `sync_config_test.dart` + `sync_engine_test.dart` |

## Session Memory (Rolling, max 6 bullets)
- `2026-12-30`: Verified **`SC-027` (`eeac3d0`, CI `52678457047`)** green: 6 analytics headers (**Overview**, **Revenue**, **Staff**, **Attendance**, **Services**, **Micro**).
- `2026-12-30`: Verified **`SC-028` (`797149b`, CI `52796931267`)** green: Historical **Attendance Punch Logs** (`kk_attendance_logs`) + `test/attendance_log_test.dart`.
- `2026-12-30`: Verified **`SC-029` (`60bdc53`, CI `52800437754`)** green: Supabase project `KioskKhata` (`utauiiigbpkaqheypemq`) provisioned with 12-table schema, RLS, Realtime; added `sync_config.dart` + `sync_config_test.dart`.
- `2026-12-30`: Updated `docs/STRUCTURAL_CHANGES.md` & `docs/CACHE.md` with `SC-029` and `SC-030` (bypassed Google Drive mmap lock via `Copy-Item`).
- `2026-12-30`: Implemented **`SC-030` (`v2.0` Milestone 2)**: `SyncConfig` persistence (`kk_sync_config`), `SyncMode` selector & Supabase settings UI (`/settings/sync`), `SyncMappers`, `SupabaseRestClient`, `SupabaseRealtimeListener`, `SyncEngine`, and `test/sync_engine_test.dart`.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata v2.0 in g:\My Drive\Kiosk.
Follow AGENTS.md strictly: read ONLY docs/CACHE.md first, and run ALL Flutter commands ONLY in GitHub Actions (never locally).

Current state:
- main HEAD has SC-030 (v2.0 Milestone 2: SyncConfig persistence, SyncMode selector UI, SyncEngine, SupabaseRestClient, SupabaseRealtimeListener, SyncMappers, sync_engine_test.dart).
- SC-029 (60bdc53, CI 52800437754) is green.
- Dedicated Supabase project KioskKhata (utauiiigbpkaqheypemq, ap-southeast-1, Postgres 17.12, https://utauiiigbpkaqheypemq.supabase.co) is ACTIVE_HEALTHY with all 12 tables, RLS enabled, anon execute revoked on helpers, and Realtime active.
- Untracked db/ left untouched.

Task:
1. Verify SC-030 GitHub Actions CI run is green.
2. Build Milestone 3: Supabase Auth onboarding / tenant & branch provisioning flow, branch switcher UI, and multi-device sync polish.
```