# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **Phase 4 Attendance Punch Logs (`SC-028` / `v1.10`)** on top of `SC-027` (`eeac3d0`, CI `52678457047` green). **0 open bugs.**
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`), auto-deploying free preview to `https://latest--merry-monstera-aee433.netlify.app` (`--alias=latest`).
- **Schema Version:** `v1.10` (`AppDatabase` contract via `LocalDatabase` `shared_preferences` JSON tables; adds `kk_attendance_logs` on top of `v1.9`).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) | [dbschema.md](../dbschema.md) | [features.md](../features.md).
- **Deferred Scope:** Staff payments/payroll, commissions, formal receipts, cloud sync, face recognition/biometrics. (Admin revenue/staff analytics implemented in `SC-025`.)
- **Errors Status:** **0 open bugs.** `E-016`, `E-017` (`FIX-006` / `1eaf1fe`), and `E-018` (`FIX-007` / `39dd4cf`, pending live user re-test on Netlify) recorded in [ERRORS_FIXED.md](ERRORS_FIXED.md).
- **Next Step:** Commit & push `SC-028`, verify CI green, then align on **Online Cloud Sync** architecture (Supabase vs Firebase vs custom API) per user answer.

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
| `pubspec.yaml`, `.github/workflows/flutter_ci.yml` | Minimal deps (`camera`, `crypto`, `shared_preferences`, `image_picker`, `http`) & CI-only build/test/analyze |
| `lib/main.dart`, `lib/app/{app,routes}.dart` | Boot (auto-opens Dashboard when live), Material 3 offline theme, `AppScope`, routes including `/dashboard`, `/kiosk`, `/staff-login` |
| `lib/core/db/{app,local}_database.dart` | `AppDatabase` (`v1.3` contract + queue tables) + `InMemoryDatabase` + `shared_preferences` adapter |
| `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart` | PIN hashing/verify, phone/PIN/email/HH:MM/shift validators |
| `lib/domain/models/models.dart` | Business, Owner, Staff, ServiceNode, ServiceNodeImage, DailyCounter, QueueCustomer, QueueEstimate, QueueSnapshot |
| `lib/domain/services/{auth,business,service_tree,staff,readiness,image_cache}_service.dart` | Domain CRUD, inheritance, image caching, active-queue delete guards (`E-007b`), readiness checks |
| `lib/domain/services/queue_engine.dart` | `isStaffPresent` (off-days/overnight), `computeSnapshot` (greedy ETA, positions, badges, late flags), `registerCustomer`, `changeService`, `startCustomer`, `completeCustomer`, `markLeft`, `setStaffAttendance` |
| `lib/domain/services/app_controller.dart` | App-wide `ChangeNotifier`, `goLive()` PIN gate, queue mutations, `queueSnapshot()` |
| `lib/presentation/welcome/welcome_screen.dart` | Register/Login + `Customer Kiosk` shortcut when `isLive` |
| `lib/presentation/auth/admin_{register,login}_screen.dart` | Admin & co-owner registration and PIN login |
| `lib/presentation/setup/*.dart` | Setup Hub (with Live Dashboard/Kiosk tiles), Business, Service Tree/Form, Staff/Link, Co-Owners, Preview + Go Live PIN gate |
| `lib/presentation/widgets/service_image_thumbnail.dart`, `customer_avatar.dart` | Offline-first thumbnail widget (`cachedBase64` preferred) & tappable-to-zoom guest photo avatar (`v1.9`) |
| `lib/presentation/kiosk/customer_kiosk_screen.dart` | Name input (`E-002`), multi-service selection with per-service staff picker (live busy/min-wait/queue-# preview), `T-XXX` ticket, full Edit Booking mode (`SC-012`) |
| `lib/domain/services/analytics_service.dart` | Pure offline analytics engine (`SC-025`): revenue, trends, payment shares, prorated staff revenue, actual vs expected time, Performer of the Day (0–100 score) |
| `lib/presentation/analytics/admin_analytics_screen.dart` | Owner PIN-gated Admin Analytics dashboard (`/analytics`): KPIs, Performer card, trend bar chart, payment breakdown, staff leaderboard, top services, operational insights |
| `lib/presentation/dashboard/owner_dashboard_screen.dart` | Top rounded Queue List panel (all service/staff lines + `Edit` button), live counts, `New Customer` + `Staff Login` buttons, PIN-gated Analytics & Setup Hub icons, 2-column Staff Status grid |
| `lib/presentation/staff/staff_{login,status}_screen.dart` | Offline Staff ID + password login and self-service `in` / `break` / `leave` status screen |
| `test/*_test.dart` (10 files) | `pin_hasher`, `auth_service`, `service_tree_service`, `staff_permissions`, `staff_auth`, `readiness_service`, `image_cache_service`, `queue_engine`, `analytics_service`, `attendance_log` |

## Session Memory (Rolling, max 5 bullets)
- `2026-12-22`: Verified **`SC-017` (`v1.7` / `3701e46`, CI `50956879691`, `releasev0.001.20`)** green (32 tests passed, Netlify live): same hands-on staff can start multiple services on the same customer.
- `2026-12-22`: Migrated 20 files to `material_ui: ^1.14.0` (`1eaf1fe`, CI `50963038001`, `releasev0.001.21`, `E-017` / `FIX-006`) — **`No issues found!`** in `flutter analyze`.
- `2026-12-30`: Fixed 6 premature dialog `TextEditingController.dispose()` calls + 4 `DropdownButtonFormField` `isExpanded: true` guards (`39dd4cf`, CI `52652198359`, `releasev0.001.22`, `E-018` / `FIX-007`) — pending user re-test on Netlify.
- `2026-12-30`: Updated `ERRORS_FIXED.md`, `FIXES_APPLIED.md`, `ERRORS_REMAINING.md`, and `CACHE.md` with `E-017` & `E-018` (**0 open bugs**).
- `2026-12-30`: Implemented & verified **`SC-018` (`v1.8` / `3585cba`, CI `52657701906`, `releasev0.001.23`, 5m23s)** green (`No issues found!`, Web + APK + Netlify live) + created `features.md`.
- `2026-12-30`: Verified **`SC-019`–`SC-021` (`8fc05ff`, CI `52665789036`)** green on Netlify.
- `2026-12-30`: Implemented **`SC-023`**: Kiosk ticket card shows itemized service prices + **Total Price** with **Edit Services** & **Done** (goes directly to Dashboard). CI `52672204858` green.
- `2026-12-30`: Verified **`SC-024` (`cc7d2d5`, CI `52673507831`)** green: checkout charges **only completed (`done`) services** (`completedOnly: true`) + **`Cancel Remaining`** dialog.
- `2026-12-30`: Implemented & verified **`SC-025` (`8dac990`, CI `52676905692`)** green: offline-first **Admin Analytics Dashboard** (`/analytics`).
- `2026-12-30`: Implemented **`SC-026` (`22549e2`)** micro-level tables & graphs.
- `2026-12-30`: Verified **`SC-027` (`eeac3d0`, CI `52678457047`)** green: 6 analytics headers (**Overview**, **Revenue**, **Staff**, **Attendance**, **Services**, **Micro**).
- `2026-12-30`: Implemented **`SC-028` (`v1.10`)**: Historical **Attendance Punch Logs** (`kk_attendance_logs`) with true Clock In / Break Total / Last Leave / Punch Log table & `test/attendance_log_test.dart`.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata in g:\My Drive\Kiosk.
Follow AGENTS.md strictly:
1. Read ONLY docs/CACHE.md first (do NOT read KioskKhata.html or append-only logs in full).
2. Read specific lib/ or docs/ files only as needed.
3. Flutter + Flutter Web builds, tests, `pub get`, `analyze`, and SDK installs run ONLY in GitHub Actions (never on my laptop).
4. Log any concept/workflow/DB change in docs/STRUCTURAL_CHANGES.md, docs/UPDATES.md, and refresh docs/CACHE.md.
5. Warn me and stop when this chat grows large (~15+ heavy turns or after a milestone).

Current state:
- `main` HEAD is `8fc05ff` (CI `52665789036` building `SC-019` + `SC-020` + `SC-021`; Netlify preview: https://latest--merry-monstera-aee433.netlify.app).
- `SC-018` (`v1.8` / `3585cba`) combined Pay & Complete checkout deployed & green.
- `SC-019` (`ed013db`): pinned Dashboard `New Customer`/`Staff Login`, wide split-view + mobile staff strip/`Queue`/`Staff` tabs, collapsible >3 service rows, sticky Kiosk confirm bar.
- `SC-020` (`c882776`): direct staff-picker bottom sheet on tapping `+` in Kiosk + compact Section 2 summary.
- `SC-021` (`8fc05ff`): tap-to-minimize customer cards + `Minimize all` / `Expand all` in `Queue List` header.
- 0 open bugs in docs/ERRORS_REMAINING.md. Untracked `db/schema.sql` left untouched.

Task: Verify CI `52665789036` is green, hard-refresh Netlify (Ctrl+Shift+R), test `SC-018`–`SC-021`, and continue with polish / bug fixes / widget tests.
```
