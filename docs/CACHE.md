# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** **Phase 4 Pay & Complete (`SC-018` / `v1.8`) implemented locally** — pending commit, push & CI build/test verification. Combined customer-level checkout (single bill for all services per customer) with No Discount / Fixed Off / % Off / Custom Total, payment methods (`Cash`, `QR / Online`, `Card`, `Other`), optional note, auto-open when last service finishes, `Ready to Pay` section, and `Paid today` summary footer. Built on `39dd4cf` (CI `52652198359`, `releasev0.001.22`, `No issues found!`). **0 open bugs.**
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (`.github/workflows/flutter_ci.yml`), auto-deploying free preview to `https://latest--merry-monstera-aee433.netlify.app` (`--alias=latest`).
- **Schema Version:** `v1.8` (`AppDatabase` contract via `LocalDatabase` `shared_preferences` JSON tables; adds optional `queue_customers` payment snapshot fields: `payment_status`, `subtotal_amount`, `discount_type`, `discount_value`, `discount_amount`, `final_amount`, `payment_method`, `payment_note`, `paid_at` — legacy `done` rows default to `paid`).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, legacy single-file reference).
- **Codebase Reference:** [structure.md](../structure.md) | [dbschema.md](../dbschema.md) | [features.md](../features.md).
- **Deferred Scope:** Staff payments/payroll, commissions, formal receipts, revenue reports/charts, cloud sync, face scan/camera.
- **Errors Status:** **0 open bugs.** `E-016`, `E-017` (`FIX-006` / `1eaf1fe`), and `E-018` (`FIX-007` / `39dd4cf`, pending live user re-test on Netlify) recorded in [ERRORS_FIXED.md](ERRORS_FIXED.md).
- **Next Step:** Commit & push `SC-018` (`v1.8`), verify green in GitHub Actions CI (`flutter analyze`, `flutter test`, Web + APK), then test Pay & Complete on Netlify preview (`https://latest--merry-monstera-aee433.netlify.app`).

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
| `lib/core/db/{app,local}_database.dart` | `AppDatabase` (`v1.3` contract + queue tables) + `InMemoryDatabase` + `shared_preferences` adapter |
| `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart` | PIN hashing/verify, phone/PIN/email/HH:MM/shift validators |
| `lib/domain/models/models.dart` | Business, Owner, Staff, ServiceNode, ServiceNodeImage, DailyCounter, QueueCustomer, QueueEstimate, QueueSnapshot |
| `lib/domain/services/{auth,business,service_tree,staff,readiness,image_cache}_service.dart` | Domain CRUD, inheritance, image caching, active-queue delete guards (`E-007b`), readiness checks |
| `lib/domain/services/queue_engine.dart` | `isStaffPresent` (off-days/overnight), `computeSnapshot` (greedy ETA, positions, badges, late flags), `registerCustomer`, `changeService`, `startCustomer`, `completeCustomer`, `markLeft`, `setStaffAttendance` |
| `lib/domain/services/app_controller.dart` | App-wide `ChangeNotifier`, `goLive()` PIN gate, queue mutations, `queueSnapshot()` |
| `lib/presentation/welcome/welcome_screen.dart` | Register/Login + `Customer Kiosk` shortcut when `isLive` |
| `lib/presentation/auth/admin_{register,login}_screen.dart` | Admin & co-owner registration and PIN login |
| `lib/presentation/setup/*.dart` | Setup Hub (with Live Dashboard/Kiosk tiles), Business, Service Tree/Form, Staff/Link, Co-Owners, Preview + Go Live PIN gate |
| `lib/presentation/widgets/service_image_thumbnail.dart` | Offline-first thumbnail widget (`cachedBase64` preferred) |
| `lib/presentation/kiosk/customer_kiosk_screen.dart` | Name input (`E-002`), multi-service selection with per-service staff picker (live busy/min-wait/queue-# preview), `T-XXX` ticket, full Edit Booking mode (`SC-012`) |
| `lib/presentation/dashboard/owner_dashboard_screen.dart` | Top rounded Queue List panel (all service/staff lines + `Edit` button), live counts, `New Customer` + `Staff Login` buttons, PIN-gated Setup Hub icon, 2-column Staff Status grid (toggles locked unless Owner signed in) |
| `lib/presentation/staff/staff_{login,status}_screen.dart` | Offline Staff ID + password login and self-service `in` / `break` / `leave` status screen |
| `test/*_test.dart` (8 files) | `pin_hasher`, `auth_service`, `service_tree_service`, `staff_permissions`, `staff_auth`, `readiness_service`, `image_cache_service`, `queue_engine` |

## Session Memory (Rolling, max 5 bullets)
- `2026-12-22`: Verified **`SC-017` (`v1.7` / `3701e46`, CI `50956879691`, `releasev0.001.20`)** green (32 tests passed, Netlify live): same hands-on staff can start multiple services on the same customer.
- `2026-12-22`: Migrated 20 files to `material_ui: ^1.14.0` (`1eaf1fe`, CI `50963038001`, `releasev0.001.21`, `E-017` / `FIX-006`) — **`No issues found!`** in `flutter analyze`.
- `2026-12-30`: Fixed 6 premature dialog `TextEditingController.dispose()` calls + 4 `DropdownButtonFormField` `isExpanded: true` guards (`39dd4cf`, CI `52652198359`, `releasev0.001.22`, `E-018` / `FIX-007`) — pending user re-test on Netlify.
- `2026-12-30`: Updated `ERRORS_FIXED.md`, `FIXES_APPLIED.md`, `ERRORS_REMAINING.md`, and `CACHE.md` with `E-017` & `E-018` (**0 open bugs**).
- `2026-12-30`: Implemented **`SC-018` (`v1.8`)** combined customer **Pay & Complete** (single bill per customer, No Discount / Fixed Off / % Off / Custom Total, payment method, note, Ready to Pay section, Paid today summary) + unit tests.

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
- `main` HEAD is `f47eabf` (built on `39dd4cf` / CI `52652198359` / `releasev0.001.22`, green, `No issues found!`, live on https://latest--merry-monstera-aee433.netlify.app).
- `f47eabf` is committed locally (NOT pushed yet): records `E-017`/`FIX-006` (`material_ui` migration) & `E-018`/`FIX-007` (6 StatefulWidget dialogs + 4 `isExpanded: true` dropdowns) and syncs `LocalDatabase._kSchemaVersion` from `'1.5.0'` to `'1.7.0'`.
- 0 open bugs in docs/ERRORS_REMAINING.md. Untracked `db/schema.sql` left untouched.

Task: Push `f47eabf` if desired, confirm whether the E-018 Web blank/revert glitch is resolved on Netlify (hard refresh Ctrl+Shift+R; if it still happens, inspect exact screen/console error & check `localStorage` quota), and start Phase 3 widget tests / polish.
```
