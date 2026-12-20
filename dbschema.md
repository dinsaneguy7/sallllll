# KioskKhata — Database Schema (`dbschema.md`)

> **Schema Version:** `v1.1` (`1.1.0`) | **Last Updated:** 2026-12-20
> **Source of Truth:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (`v1.0`), [lib/core/db/app_database.dart](lib/core/db/app_database.dart), [lib/core/db/local_database.dart](lib/core/db/local_database.dart), [lib/domain/models/models.dart](lib/domain/models/models.dart).

---

## 1. Storage Architecture

KioskKhata is **100% offline-first** on a single shop device with zero network/cloud dependency.

| Layer / Adapter | File | Backing Store | Scope |
|---|---|---|---|
| **Contract** | `lib/core/db/app_database.dart` | `abstract class AppDatabase` | Decouples domain services from storage engine |
| **Phase 1 Production Adapter** | `lib/core/db/local_database.dart` | `shared_preferences` JSON tables (Android SharedPreferences / Web `localStorage`) | Active in Phase 1 (zero WASM/FFI setup in CI) |
| **Test Adapter** | `lib/core/db/app_database.dart` | `InMemoryDatabase` (in-memory maps/lists) | Fast unit & widget tests |
| **Canonical Relational Target** | SQLite (`drift` / `sqflite`) + IndexedDB/SQLite WASM | `PRAGMA foreign_keys = ON;` | Planned swap behind `AppDatabase` (Phase 2+) |

### Phase 1 `SharedPreferences` Storage Keys
| Key | Table | Shape |
|---|---|---|
| `kk_schema_version` | `schema_migrations` | Plain string (`"1.1.0"`) |
| `kk_businesses` | `businesses` | Single JSON object |
| `kk_owners` | `owners` | JSON array of row objects |
| `kk_staff` | `staff` | JSON array of row objects |
| `kk_service_nodes` | `service_nodes` | JSON array of row objects |
| `kk_service_node_images` | `service_node_images` | JSON array of row objects (`v1.1`) |
| `kk_staff_service_permissions` | `staff_service_permissions` | JSON array of row objects |
| _(Phase 2)_ | `daily_counters` | Reserved; not yet written in Phase 1 |
| _(Phase 2)_ | `queue_customers` | Reserved; not yet written in Phase 1 |

---

## 2. Table Status Overview

| Table | Status | Primary Key | Purpose |
|---|---|---|---|
| `schema_migrations` | Active (v1.0) | `version` | Tracks applied schema version |
| `businesses` | Active (Phase 1) | `id` | Shop profile, hours, weekly off-days, live flag |
| `owners` | Active (Phase 1) | `id` | Admin/co-owner accounts & salted hashed PINs |
| `staff` | Active (Phase 1) | `id` | Staff roster, optional custom shift, `provides_all`, attendance (no login accounts) |
| `service_nodes` | Active (Phase 1 / `v1.1`) | `id` | Unlimited-depth adjacency-list tree of categories (branches) and bookable services (leaves), with `same_price` and `same_visuals` inheritance |
| `service_node_images` | Active (`v1.1`) | `id` | Multi-image visuals per service node (uploads + URLs cached locally as base64 for offline display) |
| `staff_service_permissions` | Active (Phase 1) | `(staff_id, service_node_id)` | Strict leaf-only staff eligibility pairs |
| `daily_counters` | Reserved (Phase 2) | `(business_id, service_date)` | Per-day sequential token counter (`T-001`, `T-002`, ...) |
| `queue_customers` | Reserved (Phase 2) | `id` | Walk-in customer tickets & lifecycle timestamps |

---

## 3. Entity-Relationship Diagram (`v1.0`)

```mermaid
erDiagram
    businesses ||--o{ owners : "has"
    businesses ||--o{ staff : "employs"
    businesses ||--o{ service_nodes : "offers"
    businesses ||--o{ daily_counters : "tracks"
    businesses ||--o{ queue_customers : "serves"

    owners |o--o| staff : "optionally linked as"
    service_nodes |o--o{ service_nodes : "parent of"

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
        text name
        text phone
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
        text time_type
        integer duration_min
        integer min_min
        integer max_min
        integer buffer_min
        integer sort_order
        integer is_active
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

## 4. Detailed Table Definitions

### 4.1 `schema_migrations`
Tracks the applied local schema version. In Phase 1 `LocalDatabase`, stored as string key `kk_schema_version = "1.0.0"`.

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `version` | `TEXT` | NO | — | `PK`, e.g. `'1.0.0'` |
| `note` | `TEXT` | NO | — | Description of migration |
| `applied_at` | `TEXT` | NO | — | ISO-8601 UTC timestamp |

---

### 4.2 `businesses`
Dart model: `Business` (`lib/domain/models/models.dart`).

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` |
| `name` | `TEXT` | NO | — | `CHECK (length(trim(name)) > 0)` |
| `location` | `TEXT` | NO | — | `CHECK (length(trim(location)) > 0)` |
| `phone` | `TEXT` | NO | — | Exact 10 numeric digits (`GLOB '[0-9]...'`) |
| `open_time` | `TEXT` | NO | — | 24h local `'HH:MM'`; `open_time < close_time` |
| `close_time` | `TEXT` | NO | — | 24h local `'HH:MM'` |
| `off_days_json` | `TEXT` | NO | `'[]'` | JSON array of weekday labels, e.g. `'["Sat"]'` (`Business.offDays`) |
| `is_live` | `INTEGER` | NO | `0` | Boolean `0`/`1` (`Business.isLive`) |
| `created_at` | `TEXT` | NO | — | ISO-8601 UTC |
| `updated_at` | `TEXT` | NO | — | ISO-8601 UTC |

---

### 4.3 `owners`
Dart model: `Owner` (`lib/domain/models/models.dart`).  
Plaintext PINs are **never** stored. Auth uses salted iterated HMAC-SHA256 (10,000 iterations) via `PinHasher`.

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` (prefix `own_`) |
| `business_id` | `TEXT` | NO | — | `FK -> businesses(id) ON DELETE CASCADE` |
| `name` | `TEXT` | NO | — | `CHECK (length(trim(name)) > 0)` |
| `phone` | `TEXT` | NO | — | Exact 10 numeric digits |
| `email` | `TEXT` | YES | `NULL` | Optional email |
| `address` | `TEXT` | NO | — | `CHECK (length(trim(address)) > 0)` |
| `pin_hash` | `TEXT` | NO | — | Salted iterated HMAC-SHA256 hash |
| `pin_salt` | `TEXT` | NO | — | Per-owner random salt |
| `is_primary` | `INTEGER` | NO | `0` | Boolean `0`/`1` (first registered owner = `1`) |
| `serves_customers` | `INTEGER` | NO | `0` | Boolean `0`/`1` |
| `staff_id` | `TEXT` | YES | `NULL` | `UNIQUE FK -> staff(id) ON DELETE SET NULL` (set when `serves_customers = 1`) |
| `created_at` | `TEXT` | NO | — | ISO-8601 UTC |

---

### 4.4 `staff`
Dart model: `Staff` (`lib/domain/models/models.dart`). Staff do **not** have login accounts.

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` (prefix `stf_`) |
| `business_id` | `TEXT` | NO | — | `FK -> businesses(id) ON DELETE CASCADE` |
| `name` | `TEXT` | NO | — | `CHECK (length(trim(name)) > 0)` |
| `phone` | `TEXT` | NO | — | Exact 10 numeric digits |
| `shift_start` | `TEXT` | YES | `NULL` | `'HH:MM'`; `NULL` means use `businesses.open_time` |
| `shift_end` | `TEXT` | YES | `NULL` | `'HH:MM'`; `NULL` means use `businesses.close_time` |
| `provides_all` | `INTEGER` | NO | `0` | Boolean `0`/`1`; if `1`, dynamically eligible for all active leaves |
| `attendance_status` | `TEXT` | NO | `'in'` | `IN ('in', 'break', 'leave')` |
| `is_active` | `INTEGER` | NO | `1` | Boolean `0`/`1` (soft delete flag) |
| `created_at` | `TEXT` | NO | — | ISO-8601 UTC |
| `updated_at` | `TEXT` | NO | — | ISO-8601 UTC |

**Shift invariant:** Both `shift_start` and `shift_end` must be `NULL` (uses store hours) **or** both non-`NULL` and unequal (`shift_start <> shift_end`, permitting overnight shifts in Phase 2).

---

### 4.5 `service_nodes`
Dart model: `ServiceNode` (`lib/domain/models/models.dart`).  
Adjacency-list tree supporting **unlimited depth**. Branch nodes (`has_children = 1`) organize categories; leaf nodes (`has_children = 0`) are bookable services with duration rules.

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` (prefix `svc_`) |
| `business_id` | `TEXT` | NO | — | `FK -> businesses(id) ON DELETE CASCADE` |
| `parent_id` | `TEXT` | YES | `NULL` | `FK -> service_nodes(id) ON DELETE CASCADE` (`NULL` = root) |
| `name` | `TEXT` | NO | — | Unique per sibling among active nodes (case-insensitive) |
| `has_children` | `INTEGER` | NO | — | `1` = branch (category), `0` = leaf (bookable service) |
| `same_price` | `INTEGER` | YES | `0` | Used on branches; if `1`, descendants inherit `common_price` |
| `same_visuals` | `INTEGER` | NO | `0` | (`v1.1`) Used on branches; if `1`, descendants inherit this branch's images |
| `common_price` | `INTEGER` | YES | `NULL` | `> 0`; integer minor/base units when `same_price = 1` |
| `own_price` | `INTEGER` | YES | `NULL` | `> 0`; used on leaves without a `same_price = 1` ancestor |
| `time_type` | `TEXT` | YES | `NULL` | `'fixed'` or `'dynamic'` (required on leaves; Dart `ServiceTimeType.dynamicRange` serializes as `'dynamic'`) |
| `duration_min` | `INTEGER` | YES | `NULL` | `> 0`; required when `time_type = 'fixed'` |
| `min_min` | `INTEGER` | YES | `NULL` | `> 0`; required when `time_type = 'dynamic'` |
| `max_min` | `INTEGER` | YES | `NULL` | `>= min_min`; required when `time_type = 'dynamic'` |
| `buffer_min` | `INTEGER` | NO | `0` | `>= 0`; added to `max_min` for worst-case ETA |
| `sort_order` | `INTEGER` | NO | `0` | Display ordering among siblings |
| `is_active` | `INTEGER` | NO | `1` | Boolean `0`/`1` (soft delete flag) |

**Pricing, Visuals & Duration rules:**
- `effectivePrice(leaf) = nearestAncestorWithSamePrice?.commonPrice ?? leaf.ownPrice`
- `effectiveImages(node) = nearestAncestorWithSameVisuals?.images ?? node.ownImages` (`v1.1`)
- `fixed` duration → `[duration_min, duration_min]`
- `dynamic` duration → `[min_min, max_min + buffer_min]`

---

### 4.5b `service_node_images` (`v1.1`)
Dart model: `ServiceNodeImage` (`lib/domain/models/models.dart`).

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` (prefix `img_`) |
| `service_node_id` | `TEXT` | NO | — | `FK -> service_nodes(id) ON DELETE CASCADE` |
| `source_type` | `TEXT` | NO | `'upload'` | `IN ('upload', 'url')` |
| `source_url` | `TEXT` | YES | `NULL` | Original URL when `source_type = 'url'` |
| `cached_base64` | `TEXT` | YES | `NULL` | Locally stored image bytes (max 2 MB raw) for 100% offline display |
| `cache_status` | `TEXT` | NO | `'cached'` | `IN ('cached', 'pending_cache', 'failed')` |
| `mime_type` | `TEXT` | YES | `NULL` | e.g. `'image/jpeg'`, `'image/png'`, `'image/webp'` |
| `sort_order` | `INTEGER` | NO | `0` | Gallery display order |
| `created_at` | `TEXT` | NO | — | ISO-8601 UTC |

---

### 4.6 `staff_service_permissions`
Dart model: `StaffServicePermission` (`lib/domain/models/models.dart`).

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `staff_id` | `TEXT` | NO | — | `PK, FK -> staff(id) ON DELETE CASCADE` |
| `service_node_id` | `TEXT` | NO | — | `PK, FK -> service_nodes(id) ON DELETE CASCADE` |
| `created_at` | `TEXT` | NO | — | ISO-8601 UTC |

**Leaf-only invariant:** `StaffService.saveLeafPermissions()` persists **only** active leaf IDs (`has_children = 0`). Branch checkbox states (`unchecked` / `mixed` / `checked`) are always derived. When `staff.provides_all = 1`, explicit rows are cleared and eligibility is evaluated dynamically.

---

### 4.7 `daily_counters` _(Reserved — Phase 2)_

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `business_id` | `TEXT` | NO | — | `PK, FK -> businesses(id) ON DELETE CASCADE` |
| `service_date` | `TEXT` | NO | — | `PK`, local shop date `'YYYY-MM-DD'` |
| `last_token_number` | `INTEGER` | NO | `0` | `CHECK (last_token_number >= 0)` |

---

### 4.8 `queue_customers` _(Reserved — Phase 2)_

| Column | Type | Nullable | Default | Constraints / Notes |
|---|---|---|---|---|
| `id` | `TEXT` | NO | — | `PK` |
| `business_id` | `TEXT` | NO | — | `FK -> businesses(id) ON DELETE CASCADE` |
| `service_date` | `TEXT` | NO | — | Local shop date `'YYYY-MM-DD'` |
| `token_number` | `INTEGER` | NO | — | `> 0`; unique with `(business_id, service_date)` |
| `token_code` | `TEXT` | NO | — | Formatted token, e.g. `'T-004'` |
| `name` | `TEXT` | NO | — | Required walk-in customer name (no customer face scan) |
| `service_node_id` | `TEXT` | NO | — | `FK -> service_nodes(id) ON DELETE RESTRICT` |
| `preferred_staff_id` | `TEXT` | YES | `NULL` | `FK -> staff(id) ON DELETE SET NULL` |
| `assigned_staff_id` | `TEXT` | YES | `NULL` | `FK -> staff(id) ON DELETE SET NULL` |
| `status` | `TEXT` | NO | — | `IN ('waiting', 'active', 'done', 'left')` |
| `registered_at` | `TEXT` | NO | — | ISO-8601 |
| `started_at` | `TEXT` | YES | `NULL` | Set when `status -> 'active'` |
| `completed_at` | `TEXT` | YES | `NULL` | Set when `status -> 'done'` |
| `left_at` | `TEXT` | YES | `NULL` | Set when `status -> 'left'` |
| `updated_at` | `TEXT` | NO | — | ISO-8601 |

---

## 5. Canonical SQLite DDL (`v1.0`)

```sql
PRAGMA foreign_keys = ON;

CREATE TABLE schema_migrations (
    version     TEXT PRIMARY KEY,
    note        TEXT NOT NULL,
    applied_at  TEXT NOT NULL
);

CREATE TABLE businesses (
    id            TEXT PRIMARY KEY,
    name          TEXT NOT NULL CHECK (length(trim(name)) > 0),
    location      TEXT NOT NULL CHECK (length(trim(location)) > 0),
    phone         TEXT NOT NULL CHECK (phone GLOB '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    open_time     TEXT NOT NULL,
    close_time    TEXT NOT NULL,
    off_days_json TEXT NOT NULL DEFAULT '[]',
    is_live       INTEGER NOT NULL DEFAULT 0 CHECK (is_live IN (0, 1)),
    created_at    TEXT NOT NULL,
    updated_at    TEXT NOT NULL,
    CHECK (open_time < close_time)
);

CREATE TABLE staff (
    id                TEXT PRIMARY KEY,
    business_id       TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    name              TEXT NOT NULL CHECK (length(trim(name)) > 0),
    phone             TEXT NOT NULL CHECK (phone GLOB '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    shift_start       TEXT,
    shift_end         TEXT,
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
    pin_hash         TEXT NOT NULL,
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
    same_price    INTEGER CHECK (same_price IN (0, 1)),
    common_price  INTEGER CHECK (common_price IS NULL OR common_price > 0),
    own_price     INTEGER CHECK (own_price IS NULL OR own_price > 0),
    time_type     TEXT CHECK (time_type IN ('fixed', 'dynamic')),
    duration_min  INTEGER CHECK (duration_min IS NULL OR duration_min > 0),
    min_min       INTEGER CHECK (min_min IS NULL OR min_min > 0),
    max_min       INTEGER CHECK (max_min IS NULL OR max_min >= min_min),
    buffer_min    INTEGER NOT NULL DEFAULT 0 CHECK (buffer_min >= 0),
    sort_order    INTEGER NOT NULL DEFAULT 0,
    is_active     INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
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

CREATE UNIQUE INDEX idx_service_nodes_unique_sibling
    ON service_nodes (business_id, COALESCE(parent_id, '__ROOT__'), lower(trim(name)))
    WHERE is_active = 1;

CREATE TABLE staff_service_permissions (
    staff_id        TEXT NOT NULL REFERENCES staff(id) ON DELETE CASCADE,
    service_node_id TEXT NOT NULL REFERENCES service_nodes(id) ON DELETE CASCADE,
    created_at      TEXT NOT NULL,
    PRIMARY KEY (staff_id, service_node_id)
);

CREATE TABLE daily_counters (
    business_id       TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    service_date      TEXT NOT NULL,
    last_token_number INTEGER NOT NULL DEFAULT 0 CHECK (last_token_number >= 0),
    PRIMARY KEY (business_id, service_date)
);

CREATE TABLE queue_customers (
    id                 TEXT PRIMARY KEY,
    business_id        TEXT NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
    service_date       TEXT NOT NULL,
    token_number       INTEGER NOT NULL CHECK (token_number > 0),
    token_code         TEXT NOT NULL,
    name               TEXT NOT NULL CHECK (length(trim(name)) > 0),
    service_node_id    TEXT NOT NULL REFERENCES service_nodes(id) ON DELETE RESTRICT,
    preferred_staff_id TEXT REFERENCES staff(id) ON DELETE SET NULL,
    assigned_staff_id  TEXT REFERENCES staff(id) ON DELETE SET NULL,
    status             TEXT NOT NULL CHECK (status IN ('waiting', 'active', 'done', 'left')),
    registered_at      TEXT NOT NULL,
    started_at         TEXT,
    completed_at       TEXT,
    left_at            TEXT,
    updated_at         TEXT NOT NULL,
    UNIQUE (business_id, service_date, token_number)
);

CREATE INDEX idx_queue_active_date ON queue_customers (business_id, service_date, status, token_number);
CREATE INDEX idx_staff_business    ON staff (business_id, is_active, attendance_status);
CREATE INDEX idx_perm_service      ON staff_service_permissions (service_node_id);
```

---

## 6. Derived (Non-Persisted) State

Never store these values in the database — always compute from live rows:
- **Present / Busy / Free staff** (`isStaffPresent(staff, now, biz)` + active queue check)
- **Dashboard counts** (`active`, `waiting`, `done`, `left` via `COUNT(*)` for today's `service_date`)
- **Branch permission tri-state** (`unchecked` / `mixed` / `checked` from descendant leaves)
- **Effective service price** (inherited from nearest `same_price = 1` ancestor, else `own_price`)
- **ETA range & assigned staff** (recomputed greedily by `[worstEnd, bestEnd]` on every state change)
- **Running-late flag** (`status == 'active' AND now > started_at + worstDurationMs`)
- **Queue position** (1-based index of `waiting` rows sorted by `token_number`)

---

## 7. Future Extension Hooks (`v2.x`, Not Yet Built)

- **Staff Payments / Commissions:** Separate `service_completions` / `staff_payout_ledger` referencing `queue_customers.id`, `staff.id`, and snapshotted `price_charged`.
- **Customer Billing / Receipts:** Snapshot `effective_price` onto `queue_customers` or an `invoices` table at completion time.
- **Audit Log:** Optional append-only `queue_events` table for service changes, cancellations, and attendance toggles.
