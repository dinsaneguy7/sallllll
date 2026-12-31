# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.

## Active State
- **Phase:** **v2.2 Milestone 4 Complete (`SC-035`)** — CI analyze fix (`584243d`) + Prefixed IDs, GPS Geofenced Staff Devices, Staff My Jobs view, & Public QR Kiosk (`/k/<PREFIX>`). **0 open bugs.**
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`), auto-deploying preview to `https://latest--merry-monstera-aee433.netlify.app`.
- **GitHub Secrets Configured:** `SUPABASE_ANON_KEY`, `NETLIFY_AUTH_TOKEN`, `NETLIFY_SITE_ID`.
- **Supabase Project:** `KioskKhata` (`utauiiigbpkaqheypemq`, `ap-southeast-1`, Postgres 17.12, `https://utauiiigbpkaqheypemq.supabase.co`, `ACTIVE_HEALTHY`).
- **Supabase Schema:** `v2.2` (13 tables incl. `platform_admins`, `tenants.prefix`, `branches` GPS geofence default `10m`, global unique `owner_code`/`staff_code`, scoped public RPCs `get_public_kiosk_menu` & `create_public_kiosk_ticket`).
- **Supabase Edge Function:** `provision-tenant` (**v2**, `ACTIVE`, `verify_jwt: true`, auto-generates unique 3-letter `prefix` & `owner_code`).
- **Active Superadmin:** `boylord193@gmail.com` (`33e51fea-9b0c-4b4a-bf5d-a70a48131e81`).
- **Test Tenant Created:** `Salon1` (slug `salon1`, prefix `SAL`, branch `br_salon1`, owner `salon1@kioskkhata.local`).
- **Security UX Rule (v2.0+):** Normal shop owners/admins/staff/kiosks NEVER see technical details (URLs, keys, UUIDs, raw errors, or sync config). Only **Superadmin** manages them at `/superadmin`.
- **Untracked:** `db/` left untouched.

## Key Invariants (Quick Ref)
- **Sync Modes (`SyncMode`):** `offline_only` (zero network, geofence skipped), `hybrid` (default — local first + sync + geofence when GPS set), `cloud_only` (fails closed when unreachable, staff sees assigned-only jobs).
- **Prefixed Codes (`PrefixedCodeHelper`):** Unique 3-letter tenant prefix (`SAL`), Admin `SAL-A01`, Staff `SAL-S01` (globally unique, prevents cross-tenant collisions).
- **GPS Geofence (`GeofenceHelper`):** Haversine distance, default `10m` radius (configurable `5–5000m`), enforced on Staff login in `hybrid`/`cloud_only` when shop GPS is set; skipped in `offline_only`.
- **Public QR Kiosk (`/k/<PREFIX>`):** Zero-install phone route backed by `get_public_kiosk_menu` & `create_public_kiosk_ticket` (`SECURITY DEFINER`, returns only public menu / aggregate wait count / own ticket receipt).
- **Offline Token Collision (`SC-034`):** On HTTP `409`, `SyncEngine` pulls remote state, bumps colliding offline tokens in `registeredAt` order, logs `token_auto_bumped` string in `actionLogs`, updates counter, and retries.

## Code Map (`lib/` & `test/`)
| Path | Responsibility |
|---|---|
| `supabase/migrations/20261231000002_v2_2_prefixed_ids_geofence_qr.sql` | `v2.2`: `tenants.prefix`, `branches` GPS geofence, global unique `owner_code`/`staff_code`, public QR RPCs |
| `supabase/functions/provision-tenant/index.ts` | Edge Function v2: auto-creates Auth user, tenant w/ unique `prefix`, branch, `owner_code`, password |
| `lib/core/location/geofence_helper.dart` | Pure-Dart Haversine `GeofenceHelper` & `PrefixedCodeHelper` |
| `lib/core/sync/supabase_rest_client.dart`, `sync_mappers.dart`, `sync_engine.dart` | PostgREST + Auth + RPC (`getPublicKioskMenu`, `createPublicKioskTicket`), v2.2 mappers, `409` auto-bump |
| `lib/domain/models/models.dart`, `services/{business_service,app_controller}.dart` | `Business` GPS/radius fields, `Owner.ownerCode`, `QueueCustomer.copyWith` token fields |
| `lib/presentation/auth/admin_login_screen.dart` | Shop ID & Password + Prefixed Admin User ID (`SAL-A01`) & PIN login |
| `lib/presentation/staff/{staff_login_screen,staff_status_screen}.dart` | Prefixed Staff ID + geofence check, dedicated **My Jobs** view (Start/Buffer/Resume/Done) |
| `lib/presentation/setup/business_form_screen.dart` | Store details + **Shop Check-in Area (GPS Geofence)** in `hybrid`/`cloud_only` |
| `lib/presentation/kiosk/public_qr_kiosk_screen.dart`, `lib/app/routes.dart` | Zero-install `/k/<PREFIX>` public QR self-check-in & token receipt |
| `test/geofence_and_prefixed_test.dart` (+ 13 existing suites) | Unit tests for geofence, prefixed codes, v2.2 mappers, and public QR RPCs |

## Session Memory (Rolling, max 5 bullets)
- `2026-12-31`: **`SC-031`–`SC-033`**: Supabase `v2.1`, `/superadmin`, `provision-tenant` v1, Shop ID & Password login, `SUPABASE_ANON_KEY` in GitHub Secrets.
- `2026-12-31`: **`SC-034` (`bcdbb5d`) + analyze fix (`584243d`)**: Fixed `QueueActionLog`→`String`, `QueueCustomer.copyWith` token fields, dashboard `use_build_context_synchronously`, and test assertion.
- `2026-12-31`: **`SC-035` (`v2.2` Milestone 4)**: Applied `v2.2` migration + deployed `provision-tenant` v2; built prefixed IDs, GPS geofence (default 10m), Staff My Jobs view, and `/k/<PREFIX>` public QR kiosk + unit tests.
