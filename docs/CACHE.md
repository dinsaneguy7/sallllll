# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **v2.1 Milestone 3 (`SC-031`)** on top of `SC-030` (`7f5af96`, CI `52802814003` green). **0 open bugs.**
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`), auto-deploying free preview to `https://latest--merry-monstera-aee433.netlify.app` (`--alias=latest`).
- **Schema Version:** Local `v1.10` (`AppDatabase` via `LocalDatabase` `shared_preferences` JSON tables + `kk_sync_config`) | Remote Supabase `v2.1` (13 tables incl. `platform_admins`, RLS enabled, `anon` execute revoked on all helpers incl. `is_superadmin()`, Realtime active).
- **Supabase Project:** `KioskKhata` (`utauiiigbpkaqheypemq`, `ap-southeast-1`, Postgres 17.12, `https://utauiiigbpkaqheypemq.supabase.co`, `ACTIVE_HEALTHY`).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) | [dbschema.md](../dbschema.md) | [features.md](../features.md).
- **Security UX Rule (v2.0+):** Normal shop owners/admins/staff/kiosks MUST NEVER see technical details (Supabase URL, keys, Tenant/Branch UUIDs, raw errors, or Realtime/sync config). App connects via pre-configured build defaults (`--dart-define`); only **Superadmin** (`platform_admins` + `is_superadmin()`) manages tenants, branches, sync-mode policy, and diagnostics at `/superadmin`.
- **Deferred Scope:** Staff payments/payroll, commissions, formal receipts, face recognition/biometrics.
- **Errors Status:** **0 open bugs.** `E-016`–`E-018` recorded in [ERRORS_FIXED.md](ERRORS_FIXED.md).
- **Next Step:** Verify `SC-031` CI green, set `SUPABASE_ANON_KEY` secret in GitHub repo settings, insert your Auth `user_id` into `public.platform_admins`, and run end-to-end live multi-device sync testing (**Milestone 4**).

## Key Invariants (Quick Ref)
- **Sync Modes (`SyncMode`):** `offline_only` (zero network calls), `hybrid` (default — local write first, debounced push/pull + graceful offline fallback), `cloud_only` (fails closed when unreachable).
- **Build-Time Defaults:** `SupabaseBuildConfig` reads `--dart-define=SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SYNC_MODE_DEFAULT`, `DEFAULT_TENANT_ID`, `DEFAULT_BRANCH_ID`.
- **Service Tree:** Unlimited depth. Leaf (`has_children = 0`) = bookable + priced + time rule. Branch (`has_children = 1`) = display only; `same_price = 1` sets `common_price`, `same_visuals = 1` shares images with descendants.
- **Permissions:** Stored ONLY as `(staff_id, leaf_node_id)`. Branch states (`checked` / `unchecked` / `mixed`) are derived.
- **Offline Staff-Code Guard:** `findDuplicateStaffCodes()` warns in `StaffListScreen`; `saveStaff()` rejects collisions; `authenticateStaff()` fails closed on duplicates.
- **Admin & Staff Auth:** Salted iterated HMAC-SHA256 (`PinHasher`, 10k iterations) for Owner PINs and Staff passwords. Live store auto-opens `OwnerDashboardScreen` without PIN; Setup Hub requires Owner PIN.
- **Presence & ETA (`QueueEngine`):** `isStaffPresent()` enforces `isActive`, `attendanceStatus == 'in'`, business `offDays`, and overnight shifts. Greedy assignment by `[worstEnd, bestEnd]`.

## Code Map (`lib/` & `test/`)
| Path | Responsibility |
|---|---|
| `pubspec.yaml`, `.github/workflows/flutter_ci.yml` | Minimal deps & CI-only build/test/analyze with `--dart-define` Supabase defaults |
| `supabase/migrations/20261230000001_v2_multitenant_schema.sql` | 12-table multi-tenant/multi-branch Postgres schema + RLS + Realtime publication |
| `supabase/migrations/20261231000001_v2_1_platform_superadmin.sql` | `platform_admins` + `is_superadmin()` + updated RLS helpers + superadmin tenant provisioning |
| `lib/main.dart`, `lib/app/{app,routes}.dart` | Boot (auto-opens Dashboard when live), Material 3 offline theme, `AppScope`, routes incl. `/superadmin` |
| `lib/core/db/{app,local}_database.dart` | `AppDatabase` (`v1.10` + `kk_sync_config`) + `InMemoryDatabase` + `shared_preferences` adapter |
| `lib/core/sync/supabase_build_config.dart` | `--dart-define` build-time Supabase defaults & non-destructive `applyDefaults()` |
| `lib/core/sync/sync_config.dart`, `sync_mappers.dart` | `SyncMode` (`offlineOnly`/`hybrid`/`cloudOnly`), `DeviceRole`, `SyncConfig`, v1.10↔v2.0 mappers |
| `lib/core/sync/supabase_rest_client.dart` | Cross-platform `package:http` PostgREST + Auth + Superadmin RPC/CRUD client |
| `lib/core/sync/supabase_realtime_listener.dart`, `sync_engine.dart` | Phoenix v1.0.0 WebSocket listener + Offline-Only / Hybrid / Cloud-Only sync engine |
| `lib/domain/services/*.dart` | `auth`, `business`, `service_tree`, `staff` (incl. duplicate code guard), `readiness`, `image_cache`, `queue_engine`, `analytics_service`, `app_controller` |
| `lib/presentation/superadmin/superadmin_console_screen.dart` | `/superadmin` (and `/settings/sync`): `is_superadmin()` gate + Tenants, Branches, Access, Diagnostics tabs |
| `lib/presentation/setup/*.dart` | Zero-tech Setup Hub (no sync/Supabase tile), Business, Service Tree/Form, Staff (with duplicate ID warning), Co-Owners, Preview |
| `lib/presentation/{welcome,auth,kiosk,dashboard,analytics,staff}/*.dart` | Welcome (long-press title → `/superadmin`), Admin auth, Kiosk, Dashboard, Analytics (6 tabs), Staff login/status |
| `test/*_test.dart` (13 files) | Existing 12 suites + `superadmin_and_guard_test.dart` |

## Session Memory (Rolling, max 6 bullets)
- `2026-12-30`: Verified **`SC-028` (`797149b`, CI `52796931267`)** green: Historical **Attendance Punch Logs** (`kk_attendance_logs`).
- `2026-12-30`: Verified **`SC-029` (`60bdc53`, CI `52800437754`)** green: Supabase `KioskKhata` provisioned with 12-table schema, RLS, Realtime.
- `2026-12-30`: Verified **`SC-030` (`7f5af96`, CI `52802814003`)** green: `SyncConfig`, `SyncMappers`, `SupabaseRestClient`, `SupabaseRealtimeListener`, `SyncEngine`.
- `2026-12-31`: Applied Supabase **`v2.1` migration** (`platform_admins` + `is_superadmin()`, `anon` revoked, RLS helpers updated, tenant create/delete restricted to superadmins).
- `2026-12-31`: Implemented **`SC-031` (Milestone 3)**: `SupabaseBuildConfig` (`--dart-define` in CI), zero-tech `SetupHubScreen`, `/superadmin` console (Tenants/Branches/Access/Diagnostics), offline duplicate `staffCode` guard, and `test/superadmin_and_guard_test.dart`.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata v2.1 in g:\My Drive\Kiosk.
Follow AGENTS.md strictly: read ONLY docs/CACHE.md first, and run ALL Flutter commands ONLY in GitHub Actions (never locally).

Current state:
- main HEAD has SC-031 (v2.1 Milestone 3: platform_admins + is_superadmin(), SupabaseBuildConfig --dart-define defaults, zero-tech Admin Setup Hub, /superadmin console, offline duplicate staff-code guard, superadmin_and_guard_test.dart).
- Supabase project KioskKhata (utauiiigbpkaqheypemq, ap-southeast-1, Postgres 17.12, https://utauiiigbpkaqheypemq.supabase.co) is ACTIVE_HEALTHY with 13 tables (v2.1), RLS enabled, anon execute revoked on all helpers.
- Untracked db/ left untouched.

Task (Milestone 4 — Live Multi-Device Sync Verification):
1. Confirm SC-031 CI run is green.
2. Guide setting SUPABASE_ANON_KEY in GitHub Secrets and adding operator user_id to public.platform_admins.
3. Verify end-to-end Tenant -> Branch -> Owner provisioning via /superadmin and live multi-device sync.
```
