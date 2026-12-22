# KioskKhata — System Architecture & Database Schema (`ARCHITECTURE.md`)

> **Schema Version:** `v1.2` | **Last Updated:** 2026-12-21
> When concepts or workflows change, update this file, bump the schema version, and log the change in [STRUCTURAL_CHANGES.md](STRUCTURAL_CHANGES.md).

---

## 1. Architectural Overview
KioskKhata is a **local-first, single-device modular monolith**. All UI views, business rules, queue estimation, and persistence live directly on the shop device with **zero network dependency**.

### Recommended Runtime Layers
- **Platform Target:** **Flutter App (Android/mobile) + Flutter Web** (offline-first).
- **CI/CD & Build Boundary:** All Flutter SDK installation, `pub get`, `analyze`, `test`, APK/AAB, and Web builds run **exclusively in GitHub Actions** (zero local compilation/SDK install on the low-resource laptop).
1. **Presentation Layer:** Two role-focused interfaces on the same device (or local LAN later if desired):
   - **Customer Kiosk UI:** Touch-friendly self-service registration (Name → Service Tree → Optional Staff → Token Ticket) + "Change Service" for waiting customers.
   - **Owner Dashboard UI:** Phone-first live floor monitor, queue controls (`Start`, `Done`, `Left`), attendance toggles, and Setup Wizard.
2. **Application / Domain Layer:** Pure, deterministic Dart services (mirroring the `v0.1` JS prototype logic):
   - `ServiceTreeService` (CRUD, sibling uniqueness, price inheritance, leaf resolution)
   - `PermissionService` (leaf-only persistence, tri-state branch aggregation)
   - `AuthService` (PIN hashing/verification using salted PBKDF2/SHA-256 offline)
   - `QueueEngine` (presence check, eligibility filter, greedy ETA calculator, running-late detector)
3. **Persistence Layer:**
   - **Canonical Target:** Embedded **SQLite** (e.g., `drift` / `sqflite` on mobile) with foreign keys enabled (`PRAGMA foreign_keys = ON;`).
   - **Flutter Web Adapter:** **IndexedDB / SQLite WASM** (1:1 stores matching the canonical tables below) — replacing the current `localStorage['kk']` single-blob prototype.

---

## 2. System Context Diagram

```mermaid
flowchart TB
    subgraph Users["Shop People"]
        Owner["Owner / Admin (PIN)"]
        Staff["Staff Member"]
        Customer["Walk-in Customer"]
    end

    subgraph Device["Shop Device (100% Offline, On-Site)"]
        subgraph UI["Interfaces"]
            SetupUI["Setup Wizard & Config UI"]
            KioskUI["Self-Service Kiosk UI"]
            DashUI["Owner Live Dashboard"]
        end

        subgraph Core["Domain Core"]
            Auth["PIN Auth & Session"]
            Tree["Service Tree & Permission Engine"]
            Queue["Queue & ETA Engine"]
        end

        DB[("Local Database (SQLite / IndexedDB)")]
    end

    Owner -->|"4-6 digit PIN"| Auth
    Owner -->|"Configure business, tree, staff"| SetupUI
    Owner -->|"Attendance, Start, Done, Left"| DashUI
    Staff -.->|"Served status / shift info (via Owner)"| DashUI
    Customer -->|"Name, service, preferred staff"| KioskUI
    Customer -->|"Change service while waiting"| KioskUI

    SetupUI --> Tree
    KioskUI --> Tree
    KioskUI --> Queue
    DashUI --> Queue
    Auth --> DB
    Tree --> DB
    Queue --> DB
    Queue -->|"Derived counts, ETAs, late flags"| DashUI
    Queue -->|"Token + expected turn"| KioskUI
```

---

## 3. Core Workflow Diagrams

### 3.1 Entry → Setup → Readiness → Go Live
> **Phase 1 execution boundary:** Phase 1 implements `Welcome (Register / Login)` through `5. Preview & Readiness Check` (no staff login accounts, no customer kiosk/queue yet). See [PHASE_1.md](PHASE_1.md). **No schema DDL change needed** — `v1.0` already models all Phase 1 tables; `queue_customers` & `daily_counters` remain idle until Phase 2.

```mermaid
flowchart LR
    W["0. Welcome (Register | Login)"] --> S2["1. Owner & PIN (optional Staff)"]
    S2 --> S1["2. Business Hours & Off-Days"]
    S1 --> S3["3. Service Tree (Prices & Times)"]
    S3 --> S4["4. Staff Shifts & Leaf Permissions"]
    S4 --> S5["5. Preview & Readiness Check"]
    S5 -->|"Phase 2: Blocking red errors = 0"| S6["6. Owner PIN Confirm → Go Live"]
    S5 -.->|"Fix errors"| S3
```

### 3.2 Walk-in Registration & Live Recalculation Loop
```mermaid
sequenceDiagram
    actor C as Walk-in Customer
    participant K as Kiosk UI
    participant Q as Queue & ETA Engine
    participant DB as Local DB
    actor O as Owner Dashboard

    C->>K: Tap start & enter name
    K->>DB: Load service tree (branches & leaves)
    C->>K: Drill down to final item (leaf)
    K->>Q: Query present eligible staff for leaf
    Q-->>K: Eligible staff list (or empty)
    C->>K: Choose preferred staff or "Anyone"
    K->>DB: Increment daily_counters & insert queue_customers (status='waiting')
    Q->>DB: Load active + waiting + present staff
    Q->>Q: Run computeQueueEstimates(now)
    Q-->>K: Return token (T-004) + relative & clock range
    Q-->>O: Refresh floor list, counts, next customer

    Note over O,Q: Any event (start, done, left, change service, attendance toggle, clock tick) re-runs computeQueueEstimates(now)
```

---

## 4. Database Entity-Relationship Diagram (`v1.2`)

```mermaid
erDiagram
    businesses ||--o{ owners : "has"
    businesses ||--o{ staff : "employs"
    businesses ||--o{ service_nodes : "offers"
    businesses ||--o{ daily_counters : "tracks"
    businesses ||--o{ queue_customers : "serves"

    owners |o--o| staff : "optionally linked as"
    service_nodes |o--o{ service_nodes : "parent of"
    service_nodes ||--o{ service_node_images : "displays"

    staff ||--o{ staff_service_permissions : "can perform"
    service_nodes ||--o{ staff_service_permissions : "leaf item assigned"

    service_nodes ||--o{ queue_customers : "requested final item"
    staff |o--o{ queue_customers : "preferred_staff_id"
    staff |o--o{ queue_customers : "assigned_staff_id"

    businesses {
        text id PK
        text name
        text location
        text phone
        text open_time
        text close_time
        text off_days_json
        integer is_live
        text created_at
        text updated_at
    }

    owners {
        text id PK
        text business_id FK
        text name
        text phone
        text email
        text address
        text pin_hash
        text pin_salt
        integer is_primary
        integer serves_customers
        text staff_id FK
        text created_at
    }

    staff {
        text id PK
        text business_id FK
        text staff_code
        text name
        text phone
        text password_hash
        text password_salt
        text shift_start
        text shift_end
        integer provides_all
        text attendance_status
        integer is_active
        text created_at
        text updated_at
    }

    service_nodes {
        text id PK
        text business_id FK
        text parent_id FK
        text name
        integer has_children
        integer same_price
        integer common_price
        integer own_price
        integer same_visuals
        text time_type
        integer duration_min
        integer min_min
        integer max_min
        integer buffer_min
        integer sort_order
        integer is_active
    }

    service_node_images {
        text id PK
        text service_node_id FK
        text source_type
        text source_url
        text cached_base64
        integer sort_order
        text created_at
    }

    staff_service_permissions {
        text staff_id PK_FK
        text service_node_id PK_FK
        text created_at
    }

    daily_counters {
        text business_id PK_FK
        text service_date PK
        integer last_token_number
    }

    queue_customers {
        text id PK
        text business_id FK
        text service_date
        integer token_number
        text token_code
        text name
        text service_node_id FK
        text preferred_staff_id FK
        text assigned_staff_id FK
        text status
        text registered_at
        text started_at
        text completed_at
        text left_at
        text updated_at
    }
```

---

## 5. Canonical SQLite Schema DDL (`v1.2`)

```sql
PRAGMA foreign_keys = ON;

CREATE TABLE schema_migrations (
    version     TEXT PRIMARY KEY,          -- e.g. '1.0.0'
    note        TEXT NOT NULL,
    applied_at  TEXT NOT NULL              -- ISO-8601 UTC timestamp
);

CREATE TABLE businesses (
    id            TEXT PRIMARY KEY,
    name          TEXT NOT NULL CHECK (length(trim(name)) > 0),
    location      TEXT NOT NULL CHECK (length(trim(location)) > 0),
    phone         TEXT NOT NULL CHECK (phone GLOB '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    open_time     TEXT NOT NULL,           -- 'HH:MM' 24h local
    close_time    TEXT NOT NULL,           -- 'HH:MM' 24h local
    off_days_json TEXT NOT NULL DEFAULT '[]', -- JSON array e.g. '["Sat"]'
    is_live       INTEGER NOT NULL DEFAULT 0 CHECK (is_live IN (0, 1)),
    created_at    TEXT NOT NULL,
    updated_at    TEXT NOT NULL,
    CHECK (open_time < close_time)
);

CREATE TABLE staff (
    id                TEXT PRIMARY KEY,
    business_id       TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    staff_code        TEXT,                -- auto-generated e.g. 'S-01' (v1.2, nullable for legacy rows)
    name              TEXT NOT NULL CHECK (length(trim(name)) > 0),
    phone             TEXT NOT NULL CHECK (phone GLOB '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    password_hash     TEXT,                -- salted HMAC-SHA256 hash (v1.2, nullable)
    password_salt     TEXT,                -- salt for password_hash (v1.2, nullable)
    shift_start       TEXT,                -- NULL = business open_time
    shift_end         TEXT,                -- NULL = business close_time
    provides_all      INTEGER NOT NULL DEFAULT 0 CHECK (provides_all IN (0, 1)),
    attendance_status TEXT NOT NULL DEFAULT 'in' CHECK (attendance_status IN ('in', 'break', 'leave')),
    is_active         INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    created_at        TEXT NOT NULL,
    updated_at        TEXT NOT NULL,
    CHECK (
        (shift_start IS NULL AND shift_end IS NULL)
        OR (shift_start IS NOT NULL AND shift_end IS NOT NULL AND shift_start <> shift_end)
    )
);

CREATE TABLE owners (
    id               TEXT PRIMARY KEY,
    business_id      TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    name             TEXT NOT NULL CHECK (length(trim(name)) > 0),
    phone            TEXT NOT NULL CHECK (phone GLOB '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    email            TEXT,
    address          TEXT NOT NULL CHECK (length(trim(address)) > 0),
    pin_hash         TEXT NOT NULL,        -- salted PBKDF2 / SHA-256 hash; never plaintext
    pin_salt         TEXT NOT NULL,
    is_primary       INTEGER NOT NULL DEFAULT 0 CHECK (is_primary IN (0, 1)),
    serves_customers INTEGER NOT NULL DEFAULT 0 CHECK (serves_customers IN (0, 1)),
    staff_id         TEXT UNIQUE REFERENCES staff(id) ON DELETE SET NULL,
    created_at       TEXT NOT NULL
);

CREATE TABLE service_nodes (
    id            TEXT PRIMARY KEY,
    business_id   TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    parent_id     TEXT REFERENCES service_nodes(id) ON DELETE CASCADE,
    name          TEXT NOT NULL CHECK (length(trim(name)) > 0),
    has_children  INTEGER NOT NULL CHECK (has_children IN (0, 1)),
    same_price    INTEGER CHECK (same_price IN (0, 1)),          -- used when has_children = 1
    common_price  INTEGER CHECK (common_price IS NULL OR common_price > 0), -- integer minor/base units
    own_price     INTEGER CHECK (own_price IS NULL OR own_price > 0),
    same_visuals  INTEGER NOT NULL DEFAULT 0 CHECK (same_visuals IN (0, 1)), -- v1.1 visual inheritance
    time_type     TEXT CHECK (time_type IN ('fixed', 'dynamic')), -- required when has_children = 0
    duration_min  INTEGER CHECK (duration_min IS NULL OR duration_min > 0),
    min_min       INTEGER CHECK (min_min IS NULL OR min_min > 0),
    max_min       INTEGER CHECK (max_min IS NULL OR max_min >= min_min),
    buffer_min    INTEGER NOT NULL DEFAULT 0 CHECK (buffer_min >= 0),
    sort_order    INTEGER NOT NULL DEFAULT 0,
    is_active     INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),

    -- Structural invariants
    CHECK (
        (has_children = 1 AND same_price IS NOT NULL AND (same_price = 0 OR common_price IS NOT NULL))
        OR (has_children = 0 AND time_type IS NOT NULL)
    ),
    CHECK (
        has_children = 1
        OR (time_type = 'fixed' AND duration_min IS NOT NULL)
        OR (time_type = 'dynamic' AND min_min IS NOT NULL AND max_min IS NOT NULL)
    )
);

-- Sibling names must be unique (case-insensitive) among active nodes under the same parent
CREATE UNIQUE INDEX idx_service_nodes_unique_sibling
    ON service_nodes (business_id, COALESCE(parent_id, '__ROOT__'), lower(trim(name)))
    WHERE is_active = 1;

CREATE TABLE staff_service_permissions (
    staff_id        TEXT NOT NULL REFERENCES staff(id) ON DELETE CASCADE,
    service_node_id TEXT NOT NULL REFERENCES service_nodes(id) ON DELETE CASCADE,
    created_at      TEXT NOT NULL,
    PRIMARY KEY (staff_id, service_node_id)
);
-- Note: Application layer & trigger enforce that service_node_id points to a node with has_children = 0.

CREATE TABLE service_node_images (
    id              TEXT PRIMARY KEY,
    service_node_id TEXT NOT NULL REFERENCES service_nodes(id) ON DELETE CASCADE,
    source_type     TEXT NOT NULL CHECK (source_type IN ('upload', 'url')),
    source_url      TEXT,
    cached_base64   TEXT,
    sort_order      INTEGER NOT NULL DEFAULT 0,
    created_at      TEXT NOT NULL
);

CREATE TABLE daily_counters (
    business_id       TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    service_date      TEXT NOT NULL,       -- 'YYYY-MM-DD' local shop date
    last_token_number INTEGER NOT NULL DEFAULT 0 CHECK (last_token_number >= 0),
    PRIMARY KEY (business_id, service_date)
);

CREATE TABLE queue_customers (
    id                 TEXT PRIMARY KEY,
    business_id        TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    service_date       TEXT NOT NULL,      -- 'YYYY-MM-DD' local shop date
    token_number       INTEGER NOT NULL CHECK (token_number > 0),
    token_code         TEXT NOT NULL,      -- formatted e.g. 'T-004'
    name               TEXT NOT NULL CHECK (length(trim(name)) > 0),
    service_node_id    TEXT NOT NULL REFERENCES service_nodes(id) ON DELETE RESTRICT,
    preferred_staff_id TEXT REFERENCES staff(id) ON DELETE SET NULL,
    assigned_staff_id  TEXT REFERENCES staff(id) ON DELETE SET NULL,
    status             TEXT NOT NULL CHECK (status IN ('waiting', 'active', 'done', 'left')),
    registered_at      TEXT NOT NULL,      -- ISO-8601
    started_at         TEXT,               -- set when status -> 'active'
    completed_at       TEXT,               -- set when status -> 'done'
    left_at            TEXT,               -- set when status -> 'left'
    updated_at         TEXT NOT NULL,
    UNIQUE (business_id, service_date, token_number)
);

-- Hot indexes for live dashboard & queue engine
CREATE INDEX idx_queue_active_date ON queue_customers (business_id, service_date, status, token_number);
CREATE INDEX idx_staff_business    ON staff (business_id, is_active, attendance_status);
CREATE INDEX idx_perm_service      ON staff_service_permissions (service_node_id);
```

### Note on Runtime Adapter (`v1.4`)
- Live Flutter runtime uses `LocalDatabase` (`shared_preferences` JSON tables matching `v1.4` including `kk_service_node_images`, `kk_daily_counters`, `kk_queue_customers` with `service_selections_json` holding per-service `status`/`assigned_staff_id`/`started_at`/`completed_at`, and nullable `staff_code`/`password_hash`/`password_salt` on `staff`).
- `QueueCustomer.fromJson` auto-hydrates legacy `v1.2`/`v1.3` rows safely (zero breaking migration).
- Started (`active`) customers cannot be marked `Left`. Each service inside a multi-service ticket can be started/completed independently by its chosen staff.

### Mapping from Prototype `localStorage['kk']` → Relational `v1.2`
| Prototype Key (`KioskKhata.html`) | Normalized Table / Column | Notes |
|---|---|---|
| `S.biz` (`name, loc, tel, open, close, wk`) | `businesses` | `wk` → `off_days_json` |
| `S.owners[]` (`pin, pin2, face, st`) | `owners` | Drop `pin2` & `face`; replace `pin` with `pin_hash` + `pin_salt` |
| `S.staff[]` (`st, en, all, face, oid`) | `staff` | Drop `face`; `oid` inverted to `owners.staff_id` |
| `S.pres[staffId]` | `staff.attendance_status` | Default `'in'` |
| `S.tree[]` (nested `c[]`) | `service_nodes` (adjacency list) | `parent_id` replaces nested arrays; add `is_active` for soft deletes |
| `S.staff[i].sel[]` | `staff_service_permissions` | Strict `(staff_id, leaf_id)` pairs |
| `S.cu[]` (`q, leaf, pref, st, sid, start`) | `queue_customers` | Add `name`, `service_date`, `token_code`, lifecycle timestamps |
| `S.q` | `daily_counters.last_token_number` | Resets cleanly per `service_date` |
| `S.n`, `S.step`, `S.edit`, `S.sf`, `S.op`, `S.reg` | Ephemeral UI state | Not persisted in DB |

---

## 6. Derived State vs Persisted State

| Metric / Field | Stored? | Source / Formula |
|---|---|---|
| Present staff list | **No** | `staff` filtered by `isPresent(staff, now, biz)` |
| Busy staff / Free staff | **No** | `present` partitioned by existence of `queue_customers` with `status='active'` & `assigned_staff_id = s.id` |
| Active / Waiting / Done / Left counts | **No** | `COUNT(*)` grouped by `status` for `service_date = today` |
| Staff branch permission checkbox | **No** | Derived from descendant leaves: none=`false`, all=`true`, some=`mixed` |
| Effective service price | **No** | Inherited from nearest `same_price = 1` parent, else `own_price` |
| Expected turn (`eta_best`, `eta_worst`, `eta_staff_id`) | **No** | Recomputed on every state change by `computeQueueEstimates(now)` |
| Running-late flag | **No** | `status == 'active' AND now > started_at + worstDurationMs` |
| Queue position | **No** | 1-based index of `waiting` customers sorted by `token_number` |

---

## 7. Queue & ETA Algorithm (Pseudocode)

```text
function isStaffPresent(staff, now, biz):
  if not staff.is_active: return false
  if staff.attendance_status != 'in': return false
  if dayOfWeek(now) in biz.off_days: return false
  s = staff.shift_start ?? biz.open_time
  e = staff.shift_end   ?? biz.close_time
  t = formatHHMM(now)
  if s < e: return (t >= s and t < e)
  else:     return (t >= s or  t < e)   // handles overnight shifts

function durationBoundsMin(leaf):
  if leaf.time_type == 'dynamic':
    return [leaf.min_min, leaf.max_min + leaf.buffer_min]
  return [leaf.duration_min, leaf.duration_min]

function computeQueueEstimates(now):
  present = staff.filter(s => isStaffPresent(s, now, biz))
  avail   = {}  // staffId -> [bestMs, worstMs]

  for s in present:
    activeCust = queue.find(c => c.status == 'active' and c.assigned_staff_id == s.id)
    if activeCust:
      [b, w] = durationBoundsMin(node(activeCust.service_node_id))
      avail[s.id] = [max(now, activeCust.started_at + b*60000),
                     max(now, activeCust.started_at + w*60000)]
    else:
      avail[s.id] = [now, now]

  waiting = queue.filter(c => c.status == 'waiting').sortBy(token_number ASC)
  for c in waiting:
    eligible = present.filter(s =>
      (s.provides_all or hasPerm(s.id, c.service_node_id))
      and (c.preferred_staff_id == null or c.preferred_staff_id == s.id)
    )
    if eligible is empty:
      c.eta = { status: 'no_eligible_staff' }
      continue

    // Earliest worst-case finish, tie-break by best-case finish
    chosen = eligible.sortBy(s => (avail[s.id][1], avail[s.id][0]))[0]
    [b, w] = durationBoundsMin(node(c.service_node_id))
    [startB, startW] = avail[chosen.id]
    c.eta = { status: 'estimated', staff_id: chosen.id, best_ms: startB, worst_ms: startW }
    avail[chosen.id] = [startB + b*60000, startW + w*60000]

  // Eligibility to start:
  // Customer c can start iff c.eta.status == 'estimated',
  // assigned staff has no active customer, AND c is the first waiting customer for that staff.
```

---

## 8. Future Extension Hooks (Reserved, Not Built)
To keep v1.0 clean without blocking future work:
- **Staff Payments / Commissions (future `v2.x`):** Will attach via a separate `service_completions` / `staff_payout_ledger` table referencing `queue_customers.id`, `staff.id`, and snapshotted `price_charged` (so later service price edits never alter history).
- **Customer Billing / Receipts (future `v2.x`):** Will snapshot `effective_price` onto `queue_customers` (or an `invoices` table) at completion time.
- **Audit Events (future):** Optional `queue_events` append-only table for service changes, cancellations, and attendance timestamps.
- **`v1.5` (`SC-014`) Runtime Note:** `QueueServiceSelection` supports `status: buffering` (`buffer_started_at`), `override_reason`, and `override_original_staff_id`; `Business` stores editable `override_reasons_json` (offline default seed list). Hands-on `active` services lock both the customer to that serving staff and that staff to that customer; `buffering` frees the staff immediately to serve the same or another customer. Fixed-time services also support optional `bufferMin`.
