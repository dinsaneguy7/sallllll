# KioskKhata — Phase 1 Specification & Blueprint (`PHASE_1.md`)

> **Phase:** 1 of N (Foundation: Welcome, Admin Auth, Store Setup, Service Tree, Staff & Service Linking)
> **Schema Version:** `v1.0` (no DDL changes required — uses `businesses`, `owners`, `staff`, `service_nodes`, `staff_service_permissions`)
> **Platform & CI Rule:** Flutter (Mobile + Web), offline-first. **All Flutter/SDK setup, `pub get`, `analyze`, `test`, and builds run strictly in GitHub Actions.**

---

## 1. Phase 1 Goal & Scope Boundary

Deliver a working, offline-first **Admin onboarding & configuration flow** starting from a simple opening screen.

### In Scope (Phase 1)
1. **Simple Opening Welcome Screen** with **Register** and **Login**.
2. **Admin Registration & Login:**
   - Primary Owner/Admin registration (with salted, hashed 4–6 digit PIN — never plaintext).
   - Optional additional co-owners (added from inside the logged-in Admin area).
   - Returning Admin login via 4–6 digit PIN (selecting an owner if more than one exists).
   - Optional "Also serves customers?" toggle on an owner (auto-creates/links a `staff` record).
3. **Store / Business Details Setup:**
   - Name, location, 10-digit phone, opening/closing hours (`HH:MM`), weekly off-days.
4. **Service Tree Setup:**
   - Unlimited-depth category/subcategory tree.
   - Branch (`has_children = 1`, `same_price` common price or mixed) vs Leaf (`has_children = 0`, own price if not inherited, `fixed` or `dynamic` time rule).
   - Add, edit, and soft-delete (`is_active = 0`) nodes with sibling uniqueness enforced.
5. **Staff Creation & Service Linking (NO staff login accounts):**
   - Admin creates staff records: name, 10-digit mobile, optional shift start/end (blank = business hours), `provides_all` toggle.
   - Link staff to **leaf services only** via a tri-state tree picker (`checked` / `unchecked` / `mixed`).
   - Persist strictly as `(staff_id, service_node_id)` leaf pairs.
6. **Setup Summary & Readiness Check:**
   - Read-only overview of Store, Admins, Service Tree (leaves with effective price & duration), Staff ↔ Services mapping, and readiness checks (red blocking errors vs amber warnings).
7. **Minimal Flutter Scaffold + GitHub Actions CI:**
   - Clean folder layout and workflows for `flutter analyze`, `flutter test`, Android APK, and Flutter Web build.

### Out of Scope (Deferred to Phase 2+)
- **Staff login accounts / staff PINs / staff-facing portal** (explicitly NOT created in Phase 1).
- Walk-in Customer self-service kiosk registration & token generation.
- Live Queue & ETA Engine UI, Owner Dashboard floor monitor, Running-late alerts.
- Payments, commissions, billing, receipts, revenue reports, charts.
- Cloud sync, online auth, external CDN fonts/assets, face/biometric scan.

---

## 2. Screen Map & Navigation Flow

```mermaid
flowchart TD
    W["Welcome Screen\n(Register | Login)"]
    R["1. Admin Register\n(Name, Phone, Email?, Address,\nAlso Serves?, 4-6 Digit PIN)"]
    L["Admin Login\n(Select Admin if >1 + 4-6 Digit PIN)"]
    HOME["Admin Setup Hub\n(Checklist & Progress)"]
    BIZ["2. Store Details\n(Name, Location, Phone, Hours, Off-Days)"]
    SVC["3. Service Tree Manager\n(Branches, Leaves, Price & Time Rules)"]
    STF["4. Staff Manager\n(Create/Edit Staff + Optional Shift)"]
    LINK["4b. Link Staff to Services\n(All Services or Tri-State Tree Picker)"]
    PREV["5. Setup Preview & Readiness\n(Staff↔Service Matrix, Errors & Warnings)"]
    OWN["Co-Owners Manager\n(Optional: Add Another Admin)"]

    W -->|"Register (first-time setup)"| R
    W -->|"Login (if >=1 admin exists)"| L
    R -->|"Save & Sign In"| BIZ
    L -->|"Valid PIN"| HOME
    BIZ -->|"Save & Continue"| SVC
    SVC -->|"Continue"| STF
    STF -->|"Assign Services"| LINK
    LINK -->|"Save Links"| STF
    STF -->|"Continue"| PREV
    PREV -->|"Edit any section"| HOME
    HOME --> BIZ
    HOME --> SVC
    HOME --> STF
    HOME --> OWN
    HOME --> PREV
    HOME -->|"Logout"| W
```

### Welcome Screen Behavior (`first-run` vs `returning`)
- **No owner in DB yet:** `Register` is primary; `Login` is shown disabled (or explains *"No admin registered yet"*).
- **At least 1 owner exists:** `Login` is primary; `Register` either shows a clear message (*"Store already set up — please Login to add another admin"*) OR opens a PIN-gated co-owner registration flow. This prevents unauthorized strangers from creating an admin on a live shop device.

---

## 3. Screen-by-Screen Specification

### 3.1 Welcome Screen
- **Elements:** App title (**KioskKhata**), short 1-line tagline (*Offline walk-in queue & staff setup*), **Register** button, **Login** button.
- **Keep it simple:** No clutter, no marketing carousel, no online links/images.

### 3.2 Admin Register Screen
| Field | Required | Validation / Notes |
|---|---|---|
| Full Name | Yes | Non-empty trimmed text |
| Mobile Number | Yes | Exactly 10 digits (`[0-9]{10}`) |
| Email | No | Valid email format if provided |
| Address | Yes | Non-empty trimmed text |
| Also serves customers? | Yes (toggle) | Default `false`. If `true`, creates a linked `staff` row (`owners.staff_id = staff.id`) so they can be assigned services in Step 4. |
| Admin PIN | Yes | 4–6 numeric digits |
| Confirm PIN | Yes | Must match Admin PIN; **not stored** |
- **Security:** Generate random `pin_salt` per owner; store only `pin_hash` (salted PBKDF2 or SHA-256). Clear plaintext PIN from memory immediately after hashing.
- **First owner:** Automatically marked `is_primary = 1`.
- **Tables written:** `owners` (and `staff` if `serves_customers = true`).

### 3.3 Admin Login Screen
- **Elements:**
  - Owner selector (hidden or auto-selected when only 1 owner exists; dropdown/list when >1 owners exist).
  - 4–6 digit PIN input (obscured numeric keypad).
  - **Login** button + **Back to Welcome**.
- **Behavior:** Verify entered PIN against stored `pin_salt` + `pin_hash`. On success, start in-memory session (`currentOwnerId`). No auto-login bypass.
- **Brute-force hygiene (lightweight, offline):** Optional short cooldown after 5 consecutive wrong PIN attempts (in-memory).

### 3.4 Admin Setup Hub
- Displays completion status badges (derived from live DB records, never hardcoded):
  - **Store Details:** Complete / Incomplete
  - **Services:** Count of active leaf items (`N items`)
  - **Staff:** Count of active staff (`N staff`) + warning if any staff has 0 linked services
  - **Admins:** Count of owners + button to add Co-Owner
  - **Preview & Readiness:** Ready / `X` errors, `Y` warnings
- Actions: Open any section, **Logout** (clears in-memory `currentOwnerId` and returns to Welcome).

### 3.5 Store / Business Details Screen
| Field | Required | Validation / Notes |
|---|---|---|
| Store / Business Name | Yes | Non-empty trimmed text |
| Location / Address | Yes | Non-empty trimmed text |
| Shop Phone | Yes | Exactly 10 digits |
| Opening Time | Yes | `HH:MM` 24-hour local |
| Closing Time | Yes | `HH:MM` 24-hour local (`open_time < close_time`) |
| Weekly Off-Days | No | Multi-select chips (`Sun`..`Sat`), stored as JSON array |
- **Table written:** `businesses` (`is_live` stays `0` in Phase 1).

### 3.6 Service Tree Manager Screen
- **Display:** Indented tree / breadcrumb drill-down showing branches and leaves, effective price, and time rule summary.
- **Add / Edit Node Form:**
  1. Name — required; unique among active siblings (case-insensitive).
  2. *"Does this have subcategories?"* (`has_children`):
     - **Yes (Branch):** ask *"Do all subcategories have the same price?"* (`same_price`). If `true`, require `common_price > 0` (inherited by descendants). If `false`, children define their own pricing.
     - **No (Final Item / Leaf):**
       - Require `own_price > 0` **only if** no ancestor branch has `same_price = 1` (if inherited, show read-only inherited price).
       - Time rule (`time_type`):
         - **Fixed:** require `duration_min > 0`.
         - **Dynamic:** require `min_min > 0`, `max_min >= min_min`, `buffer_min >= 0` (default `0`).
- **Delete:** Soft-delete (`is_active = 0`) node and its descendants; clean up any stale `staff_service_permissions` references (or exclude inactive leaves from queries).
- **Table written:** `service_nodes`.

### 3.7 Staff Manager & Service Linking Screens
- **Staff Form** (Admin creates record; **no login account / no PIN**):
  | Field | Required | Validation / Notes |
  |---|---|---|
  | Name | Yes | Non-empty trimmed text |
  | Mobile Number | Yes | Exactly 10 digits |
  | Shift Start / End | No | Both blank (= business hours) OR both set and `shift_start != shift_end` |
  | Provides all services? | Yes (toggle) | If `true`, staff automatically covers every active leaf item (no manual tree selection needed) |
- **Service Linking Picker** (shown when `provides_all = false`):
  - Renders active `service_nodes` as a tri-state checkbox tree:
    - Checking a branch selects **all** its descendant active leaves.
    - Unchecking a branch clears **all** its descendant active leaves.
    - Partial selection renders **indeterminate/mixed**.
  - On save: replace rows for `staff_id` in `staff_service_permissions` with **leaf `service_node_id`s only**.
- **Owner-as-Staff note:** If an owner toggled *"Also serves customers?"*, their linked `staff` row appears here clearly tagged `(Owner)` so the Admin can set their shift & services just like any staff member.
- **Tables written:** `staff`, `staff_service_permissions`.

### 3.8 Setup Preview & Readiness Screen
- **Two views (tab or toggle):**
  1. **By Staff:** Each active staff member → shift hours + list of assigned leaf service paths (`Branch › Leaf`).
  2. **By Service:** Each active leaf service → effective price, duration rule + list of eligible staff.
- **Readiness Checks (derived live):**
  - **Blocking (Red):**
    - No business details saved
    - No owner registered with valid PIN hash
    - Zero active leaf service items
    - Any incomplete branch (has `has_children = 1` but zero active children)
    - Zero active staff members
  - **Warnings (Amber):**
    - A leaf service has **zero** assigned staff
    - A staff member has **zero** assigned services (when `provides_all = false`)
    - A staff shift falls outside business opening/closing hours
- **Note:** Phase 1 ends cleanly at a validated **"Setup Complete — Ready for Phase 2 (Kiosk & Live Dashboard)"** state. (`businesses.is_live` flip can wait for Phase 2 or be gated here once queue exists.)

---

## 4. Target Flutter Structure (To Scaffold in Next Chat)

```text
lib/
  main.dart
  app/
    app.dart                  # MaterialApp, offline theme (system fonts, zero CDN)
    routes.dart               # Named routes / Navigator state for Phase 1 screens
  core/
    db/
      app_database.dart       # Abstract DB interface matching schema v1.0
      sqlite_database.dart    # Mobile/desktop SQLite implementation
      web_database.dart       # Flutter Web IndexedDB/WASM implementation
    security/
      pin_hasher.dart         # Salted PBKDF2 / SHA-256 PIN hashing & verification
    validation/
      validators.dart         # 10-digit phone, 4-6 digit PIN, HH:MM shift, sibling name
  domain/
    models/                   # Business, Owner, Staff, ServiceNode, ReadinessReport
    services/
      auth_service.dart       # Register, login, co-owner add, in-memory session
      business_service.dart   # Store details CRUD
      service_tree_service.dart # Unlimited-depth CRUD, price inheritance, leaf list
      staff_service.dart      # Staff CRUD, leaf-only permissions, tri-state calculator
      readiness_service.dart  # Live blocking errors & amber warnings
  presentation/
    welcome/welcome_screen.dart
    auth/admin_register_screen.dart
    auth/admin_login_screen.dart
    setup/setup_hub_screen.dart
    setup/business_form_screen.dart
    setup/service_tree_screen.dart
    setup/service_node_form_screen.dart
    setup/staff_list_screen.dart
    setup/staff_form_screen.dart
    setup/staff_service_link_screen.dart
    setup/co_owners_screen.dart
    setup/setup_preview_screen.dart
test/
  pin_hasher_test.dart
  service_tree_service_test.dart
  staff_permissions_test.dart
  readiness_service_test.dart
  auth_service_test.dart
.github/
  workflows/
    flutter_ci.yml            # analyze + test + web build + debug APK (GitHub Actions ONLY)
```

> **Reminder:** In the next chat, create code and workflow files locally, push to GitHub, and verify compilation/tests **exclusively via GitHub Actions** — never install or run Flutter locally.

---

## 5. Phase 1 Definition of Done (Acceptance Checklist)
- [ ] Opening screen shows **Welcome** with **Register** and **Login** (no extra clutter).
- [ ] First-time user can register an Admin with a hashed 4–6 digit PIN (no plaintext stored).
- [ ] Returning Admin can log in with PIN; co-owners can be added only from an authenticated Admin session.
- [ ] **No staff login accounts** or staff PINs exist anywhere in Phase 1 UI or flows.
- [ ] Admin can save/edit Store details (name, location, 10-digit phone, open/close hours, off-days).
- [ ] Admin can create multi-level Service Trees with both `same_price` (inherited) and mixed pricing, plus `fixed` and `dynamic` time rules; sibling uniqueness enforced.
- [ ] Admin can create Staff records (with optional shift and `provides_all`) and link custom leaf services via a tri-state tree picker; only `(staff_id, leaf_node_id)` rows are stored.
- [ ] Setup Preview accurately shows Staff ↔ Services matrices and live readiness checks (red errors / amber warnings).
- [ ] Zero external network/CDN dependencies (100% offline-first).
- [ ] GitHub Actions CI (`flutter analyze`, `flutter test`, Web build, Android APK build) passes green.
