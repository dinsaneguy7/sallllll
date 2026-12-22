# KioskKhata — Project Context & Domain Spec (`CONTEXT.md`)

> **Schema Version:** `v1.4` | **Last Updated:** 2026-12-22

## 1. Overview
**KioskKhata** is an on-site, **100% offline** walk-in queue and staff management system for service businesses such as salons, grooming shops, and clinics. Everything runs locally on a single shop device with no cloud server or internet requirement.

The owner configures the business, services, and staff once. Walk-in customers then self-register at the kiosk, receive a queue token (e.g., `T-004`), and see their estimated turn. The shop dashboard shows in real time who is working, who is free, who is waiting, and when each customer will be served.

## 2. Core Principles
- **Offline-first & on-site:** Zero external APIs, cloud sync, or CDN dependencies.
- **Minimal customer identity:** Customers are identified strictly by **name** and **queue token**. No phone number, email, account, or face scan.
- **Non-technical UX:** Clear, readable on a phone or tablet without training.
- **Leaf-level truth:** Only final (leaf) service items are booked, priced, timed, and assigned in staff permissions.
- **Calculated dashboard:** Every metric and estimate is derived from live customer and staff records — never manually entered.

## 3. Users & Roles
| Role | Responsibilities | Auth / Identity |
|---|---|---|
| **Owner / Admin** (1 or more) | Sets up business, services, staff; activates live mode; monitors dashboard; sets staff attendance; marks services started/completed/left. Can optionally also be a serving staff member. | 4–6 digit PIN (stored hashed) |
| **Staff** | Performs assigned final service items during configured shifts. Attendance status: `in` (present), `break`, or `leave`. Can sign in offline with auto-generated Staff ID (`S-01`, `S-02`, ...) and password to update their own status (`v1.2`). | Auto-generated `staff_code` + hashed password, name, 10-digit mobile, optional shift |
| **Walk-in Customer** | Self-registers at the kiosk; picks service & optional preferred staff; receives token & wait estimate; may change requested service while waiting. | Name + daily token (e.g., `T-004`) |

## 4. Setup Flow (Entry & Phase 1 Scope)
> **Phase 1 blueprint:** See [PHASE_1.md](PHASE_1.md) for the exact Phase 1 screen specs, validations, and Flutter folder plan.

0. **Welcome Screen (Entry):** Simple opening screen with **Register** (first-time Admin + store setup) and **Login** (returning Admin via 4–6 digit PIN). Once at least one owner exists, adding co-owners requires an authenticated Admin session. **No staff login accounts are created in Phase 1.**
1. **Business:** Name, location, 10-digit phone, opening/closing hours, weekly off-days (optional).
2. **Owner:** Name, 10-digit mobile, optional email, address, "also serves customers?" toggle (auto-creates linked staff record if yes), 4–6 digit Admin PIN. Co-owners allowed.
3. **Service Tree:** Unlimited-depth tree of categories, subcategories, prices, and time rules.
4. **Staff:** Name, 10-digit mobile, optional shift start/end (blank = business hours), and service permissions (`all` or custom tree selection).
5. **Preview & Readiness Check:**
   - Each staff member with their assigned services.
   - Each final service item with the staff members who can perform it.
   - Readiness checks (blocking red errors vs amber warnings, e.g., uncovered services, shifts outside opening hours).
6. **Go Live (`v1.2`):** Confirm with Owner PIN. Once live (`is_live = 1`), the app opens directly into the **Owner Dashboard** without requiring a PIN; accessing **Setup Hub** requires the Owner PIN. Staff can sign in via **Staff Login** (`staff_code` + password) to change their own `in` / `break` / `leave` status.

## 5. Service Tree Rules
Every node answers two questions:
1. **Does it have subcategories?**
   - **No** → **Final item (leaf):** priced, timed, and bookable.
   - **Yes** → **Branch:** display-only container; triggers question 2.
2. **Do all its subcategories have the same price?**
   - **Yes** → One `common_price` applies to all its descendants.
   - **No** → Each child manages its own pricing and answers the same two questions independently.

Additional rules:
- Unlimited nesting depth; siblings can terminate at completely different depths.
- Sibling names must be unique (case-insensitive).
- **Time rule** (final items only):
  - **Fixed:** single `duration_min`.
  - **Dynamic:** `min_min`, `max_min`, and `buffer_min`.

Examples:
- *Haircut* (branch, same price = 500) → *Men's*, *Women's*, *Children's*.
- *Facial Treatment* (branch, mixed) → *Basic Facial* (own price) + *Advanced Facial* (same price) → *Gold*, *Pearl*, *Herbal*.
- *Beauty Package* → 4+ levels deep with mixed pricing.

## 6. Staff Permissions
- Every staff member has: name, 10-digit mobile, optional shift (`start`, `end`), and `provides_all` flag.
- If `provides_all = true`, all current (and future) final items are assigned automatically.
- If `provides_all = false`, the owner selects via the service tree UI:
  - Checking a branch selects all its descendant leaves.
  - Unchecking a branch clears all its descendant leaves.
  - A branch renders **mixed/partial** when only some descendants are selected.
- **Storage rule:** Only `(staff_id, final_item_id)` pairs are stored. Branch states are always computed. Assigning one nested item never grants its siblings.

Supported assignment cases: all services, one service, multiple whole services, one nested item, one whole branch, cherry-picked items across branches, different shifts per person.

## 7. Customer Journey (Self-Service Kiosk, `v1.3`)
1. Customer taps **New Customer**.
2. Enters **name**.
3. Adds **one or more final services** from the service tree.
4. Selects **staff per service** (or leaves as **"Anyone (Fastest)"**), seeing live availability directly on each option (Free now vs Busy + minimum wait minutes + projected queue number in that staff member's line).
5. Receives **queue token** (e.g., `T-004`) + per-service staff summary + expected turn.
6. Waits for their turn.
7. While `waiting`, may tap **Edit** to update name, **add/remove services**, or **switch preferred staff per service** (triggers immediate ETA recalculation).
8. Shop side records individual service `Start` (choosing which free eligible staff serves it), individual `Done`, and `Left` (**only while `waiting`** — once started, a customer cannot be marked `Left`). When all services on a ticket are `Done`, the ticket auto-completes.

## 8. Queue & Estimate Rules
- **Present staff:** `attendance == 'in'` AND today is not a weekly off-day AND `shift_start <= now < shift_end` (blank shift defaults to business hours). Break, leave, off-shift, or absent staff are never assigned.
- **Eligible staff:** present staff who have the customer's final item in their permissions (restricted to `preferred_staff_id` if selected).
- **Assignment order:** Greedy in token order — assign each waiting customer to the eligible staff member who becomes free soonest, then advance that staff member's availability by that customer's duration `[best, worst]`.
- **Duration bounds:**
  - Fixed: `[duration_min, duration_min]`.
  - Dynamic: `[min_min, max_min + buffer_min]`.
- **Expected turn display:** Relative range (`"after 15 to 35 min"`) + clock range (`"10:15 to 10:35 AM"`), or a single value when best == worst.
- **No eligible staff:** Clearly marked as `"No eligible staff present"`.
- **Start rule:** Only when assigned staff is free AND customer is first in that staff member's line.
- **Running late:** Active service where `now > started_at + worst_duration`.
- **Recalculation triggers:** registration, service start, service finish, customer leaves, customer changes service, staff attendance/shift change, or clock advancing.

## 9. Dashboard Requirements
Quick to read on a phone. **No charts, no revenue, no reports.**
- **Counts:** Active, Present staff, Busy, Free (`present == busy + free`). Separate today counts for Waiting, Completed, Left (zero double-counting).
- **Per present staff member:**
  - Busy: token, customer name, full service path (`A › B › C`), start time, best/worst end times, running-late flag, waiting count for this staff.
  - Free: list of services they can perform, waiting count for this staff.
  - Non-present staff (break/leave/off-shift) are hidden from the floor list.
- **Waiting queue:** Next customer prominent, next few below, toggle for full queue. Each row shows token, name, full service path, preferred staff (if any), queue position, expected turn (relative + clock), and status.
- **Controls:** Owner mode unlocks staff attendance toggles (`in`, `break`, `leave`) and Setup Hub (PIN-gated). When not signed in as Owner, direct dashboard staff toggles are locked; staff update their own status via `Staff Login` (`v1.2`). `New Customer` opens the Customer Kiosk (`SC-010`).

## 10. Deferred / Out of Scope (v1.4)
The following are intentionally **not** designed yet and must not be added to v1.0 schema/UI until explicitly requested:
- Staff payments, salaries, and commission rules
- Customer billing, discounts, taxes, and receipts
- Revenue analytics, charts, and historical reports
- Cloud sync, multi-branch support, and online booking
- Biometric / face recognition (deprecated from the v0.1 prototype)
