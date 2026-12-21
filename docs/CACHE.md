# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **`E-014`/`E-015` patch CI-VERIFIED** (`f029a40`, CI run `50853944559`, awaiting user manual check).
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`).
- **Schema Version:** `v1.2` (`AppDatabase` contract implemented via `LocalDatabase` using `shared_preferences` JSON tables including `kk_daily_counters`, `kk_queue_customers`, and nullable `staff_code`/`password_hash`/`password_salt` on `staff` + `InMemoryDatabase` for tests).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) | [dbschema.md](../dbschema.md).
- **Deferred Scope:** Payments/payroll, billing, receipts, revenue reports, charts, cloud sync, face scan/camera.
- **Errors Status:** **2 awaiting manual check (`E-014`, `E-015`)** in [ERRORS_REMAINING.md](ERRORS_REMAINING.md) — patched in `f029a40` & CI green (`50853944559`); do not move to [ERRORS_FIXED.md](ERRORS_FIXED.md) until user confirms.
- **Next Step (New Chat):** After user manually verifies `E-014` & `E-015` on the `f029a40` APK/Web build, move them to `ERRORS_FIXED.md`, log in `FIXES_APPLIED.md`, and plan Phase 3 / polish.

## Key Invariants (Quick Ref)
- **Service Tree:** Unlimited depth. Leaf (`has_children = 0`) = bookable + priced + time rule. Branch (`has_children = 1`) = display only; `same_price = 1` sets `common_price`, `same_visuals = 1` shares images with descendants.
- **Price & Duration:** `effectivePrice(leaf) = nearestAncestorWithSamePrice?.commonPrice ?? leaf.ownPrice`. Fixed → `[dur, dur]`. Dynamic → `[min, max + buffer]`.
- **Permissions:** Stored ONLY as `(staff_id, leaf_node_id)`. Branch states (`checked` / `unchecked` / `mixed`) are derived.
- **Delete Guards (`E-007b`):** `softDeleteSubtree()` & `deactivateStaff()` block deletion while referenced by waiting/active queue rows.
- **Admin & Staff Auth:** Salted iterated HMAC-SHA256 (`PinHasher`, 10k iterations) for both Owner PINs and Staff passwords. Live store auto-opens `OwnerDashboardScreen` without PIN; Setup Hub requires Owner PIN. Staff get auto-generated `staff_code` (`S-01`, `S-02`, ...). Go Live requires zero blocking readiness errors + valid owner PIN.
- **Presence & ETA (`QueueEngine`):** `isStaffPresent()` enforces `isActive`, `attendanceStatus == 'in'`, business `offDays`, and overnight shifts (`shiftStart > shiftEnd`). Tokens partition by local `service_date` (`YYYY-MM-DD`). Greedy assignment by `[worstEnd, bestEnd]`. `startCustomer()` enforces `firstWaitingForStaff(staffId)?.id == customerId`.

## Code Map (`lib/` & `test/`)
| Path | Responsibility |
|---|---|
| `pubspec.yaml`, `.github/workflows/flutter_ci.yml` | Minimal deps (`crypto`, `shared_preferences`, `image_picker`, `http`) & CI-only build/test/analyze |
| `lib/main.dart`, `lib/app/{app,routes}.dart` | Boot (auto-opens Dashboard when live), Material 3 offline theme, `AppScope`, routes including `/dashboard`, `/kiosk`, `/staff-login` |
| `lib/core/db/{app,local}_database.dart` | `AppDatabase` (`v1.2` contract + queue tables) + `InMemoryDatabase` + `shared_preferences` adapter |
| `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart` | PIN hashing/verify, phone/PIN/email/HH:MM/shift validators |
| `lib/domain/models/models.dart` | Business, Owner, Staff, ServiceNode, ServiceNodeImage, DailyCounter, QueueCustomer, QueueEstimate, QueueSnapshot |
| `lib/domain/services/{auth,business,service_tree,staff,readiness,image_cache}_service.dart` | Domain CRUD, inheritance, image caching, active-queue delete guards (`E-007b`), readiness checks |
| `lib/domain/services/queue_engine.dart` | `isStaffPresent` (off-days/overnight), `computeSnapshot` (greedy ETA, positions, badges, late flags), `registerCustomer`, `changeService`, `startCustomer`, `completeCustomer`, `markLeft`, `setStaffAttendance` |
| `lib/domain/services/app_controller.dart` | App-wide `ChangeNotifier`, `goLive()` PIN gate, queue mutations, `queueSnapshot()` |
| `lib/presentation/welcome/welcome_screen.dart` | Register/Login + `Customer Kiosk` shortcut when `isLive` |
| `lib/presentation/auth/admin_{register,login}_screen.dart` | Admin & co-owner registration and PIN login |
| `lib/presentation/setup/*.dart` | Setup Hub (with Live Dashboard/Kiosk tiles), Business, Service Tree/Form, Staff/Link, Co-Owners, Preview + Go Live PIN gate |
| `lib/presentation/widgets/service_image_thumbnail.dart` | Offline-first thumbnail widget (`cachedBase64` preferred) |
| `lib/presentation/kiosk/customer_kiosk_screen.dart` | Name input (`E-002`), Service Tree drill-down with thumbnails, optional preferred staff, `T-XXX` ticket, Change Service (`E-004`) |
| `lib/presentation/dashboard/owner_dashboard_screen.dart` | Top rounded Queue List panel, live counts, `New Customer` + `Staff Login` buttons, PIN-gated Setup Hub icon, 2-column Staff Status grid (toggles locked unless Owner signed in) |
| `lib/presentation/staff/staff_{login,status}_screen.dart` | Offline Staff ID + password login and self-service `in` / `break` / `leave` status screen |
| `test/*_test.dart` (8 files) | `pin_hasher`, `auth_service`, `service_tree_service`, `staff_permissions`, `staff_auth`, `readiness_service`, `image_cache_service`, `queue_engine` |

## Session Memory (Rolling, max 5 bullets)
- `2026-12-20`: Implemented Phase 2 (`SC-009`): Go Live PIN gate, `QueueEngine`, Customer Kiosk, Owner Dashboard, and `test/queue_engine_test.dart`.
- `2026-12-20`: Closed `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`–`E-012` in `ERRORS_FIXED.md`.
- `2026-12-20`: Verified Phase 2 (`SC-009`) green in CI run `50584281778` (`ea8888c`, `releasev0.001.06`).
- `2026-12-21`: Wired & pushed Owner Dashboard `New Customer` shortcut (`SC-010`, `58e14e1`).
- `2026-12-21`: Fixed `E-014` & `E-015` (`f029a40`): owner `staff_code` generation + legacy backfill, `AdminLoginScreen(returnToCaller: true)`, Dashboard `Owner Unlock`, `StaffLoginScreen` Owner PIN link, + 2 unit tests. CI run `50853944559` passed (rerun after transient Maven 429). Kept open awaiting user manual check.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata in g:\My Drive\Kiosk.
Follow AGENTS.md strictly:
1. Read ONLY docs/CACHE.md first (do NOT read KioskKhata.html or append-only logs in full).
2. Read specific lib/ or docs/ files only as needed.
3. Flutter + Flutter Web builds, tests, `pub get`, `analyze`, and SDK installs run ONLY in GitHub Actions (never on my laptop).
4. Log any concept/workflow/DB change in docs/STRUCTURAL_CHANGES.md, docs/UPDATES.md, and refresh docs/CACHE.md.
5. Warn me and stop when this chat grows large (~15+ heavy turns or after a milestone).

Task: E-014 & E-015 are patched in f029a40 and CI-verified (run 50853944559). Confirm manual check result; if confirmed, move them to ERRORS_FIXED.md / FIXES_APPLIED.md and plan Phase 3 / polish.
```
