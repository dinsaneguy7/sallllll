# KioskKhata — Errors & Spec Gaps Remaining (`ERRORS_REMAINING.md`)

> Prioritized backlog audited against [KioskKhata.html](../KioskKhata.html) (v0.1 prototype) and [CONTEXT.md](CONTEXT.md) / [ARCHITECTURE.md](ARCHITECTURE.md) (`v1.0`).
> When fixed, move the item to [ERRORS_FIXED.md](ERRORS_FIXED.md) and log the patch in [FIXES_APPLIED.md](FIXES_APPLIED.md).

## P0 — Critical / Spec Blockers
| ID | Area | File / Lines | Issue | Target Fix |
|---|---|---|---|---|
| `E-001` | Deprecated Feature | `KioskKhata.html:92-93, 102, 138, 180-182, 186` | Simulated **face scan** flows remain for owner, staff, and walk-in customers, plus readiness check `'Staff faces registered'` (`L74`). Spec removes face scanning completely. | Remove face-scan views/actions/checks; keep Owner PIN auth & Customer Name registration. |
| `E-002` | Customer Identity & Token | `KioskKhata.html:122, 131-132, 137-140` | Customer registration never asks for the customer's **name** and displays `#1` instead of formatted `T-001` token. | Add required name input in kiosk flow; store `token_number` + `token_code` (`T-XXX`). |
| `E-003` | Security / Auth | `KioskKhata.html:87, 102, 158, 165` | Owner PINs (`od.pin`, `od.pin2`) are stored in **plaintext** in `localStorage['kk']`, and `ER.live` (`L87`) returns `''` so go-live **does not verify the entered PIN**. | Hash PIN with salted WebCrypto (`pin_hash` + `pin_salt`); verify PIN in `ER.live` / `next()`. |

## P1 — Functional & Offline Integrity
| ID | Area | File / Lines | Issue | Target Fix |
|---|---|---|---|---|
| `E-004` | Waiting Queue Action | `KioskKhata.html:132, 154-198` | Missing ability for a waiting customer to **change their requested service** (spec §6.7). | Add `changeService` flow on waiting rows; re-run `est()` and clear `preferred_staff_id` if no longer eligible. |
| `E-005` | Shift / Off-Day Logic | `KioskKhata.html:120` | `here()` ignores business weekly off-days (`S.biz.wk`) and cannot handle overnight shifts (`shift_start > shift_end`). | Implement `isStaffPresent()` logic from `ARCHITECTURE.md §7`. |
| `E-006` | Offline-First Violation | `KioskKhata.html:5` | Loads Google Fonts over HTTPS (`fonts.googleapis.com`), violating strict offline-only requirement. | Remove external CDN link; use local bundled font or system font stack. |
| `E-007` | Tree & Staff Safety | `KioskKhata.html:155, 167-177` | No delete/remove action for services, subcategories, or staff. Toggling `N.has` from `true` to `false` (`L155`) silently wipes `c = []` without warning or cleaning orphan IDs in `staff.sel` / waiting customers. | Use soft delete (`is_active = 0`), block deletion if referenced by active/waiting customers, and clean orphan permissions. |
| `E-008` | Validation Edge Case | `KioskKhata.html:84` | `sform` allows entering only `shift_start` OR only `shift_end` without requiring both. | Require both blank (business hours) or both set. |

## P2 — Queue Accuracy, UX & Polish
| ID | Area | File / Lines | Issue | Target Fix |
|---|---|---|---|---|
| `E-009` | Daily Reset | `KioskKhata.html:122, 130` | `S.q`, `done`, and `left` counts accumulate indefinitely with no `service_date` partitioning. | Partition tokens & counts by local `service_date` (`YYYY-MM-DD`). |
| `E-010` | Waiting Row Metadata | `KioskKhata.html:132` | Waiting queue rows omit explicit **queue position** (`#1 in queue`) and clear **status badge** (e.g., `No eligible staff`, `Ready now`, `Waiting`). | Render position index + concise status badge on every row. |
| `E-011` | Start Guard | `KioskKhata.html:132, 191` | `start()` checks `c.eta.b <= S.en && !act({id:c.eta.sid})`, without explicitly verifying `c` is **first in that assigned staff member's line**. | Explicitly check `firstWaitingForStaff(c.eta.sid)?.id === c.id`. |
| `E-012` | Demo Seed | `KioskKhata.html:196` | `demo()` creates 4 customers without realistic names. | Assign sample names when seeding demo walk-ins. |
| `E-013` | `provides_all` Sync | `KioskKhata.html:162` | When `provides_all = true`, prototype snapshots current leaf IDs into `s.sel`. Adding a new service later does not auto-assign it to that staff member. | Honor `provides_all` dynamically in eligibility checks (and sync permissions on save). |
