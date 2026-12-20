# KioskKhata — Errors & Spec Gaps Remaining (`ERRORS_REMAINING.md`)

> Prioritized backlog audited against Phase 1 Flutter (`lib/`, CI run `50567614857`) and [CONTEXT.md](CONTEXT.md) / [ARCHITECTURE.md](ARCHITECTURE.md) (`v1.0`).
> **Phase 1 Flutter has 0 open blockers.** All remaining items below belong to **Phase 2** (Customer Kiosk, Live Queue & ETA Engine, Owner Dashboard) — legacy `KioskKhata.html` references are kept for parity.
> When fixed, move the item to [ERRORS_FIXED.md](ERRORS_FIXED.md) and log the patch in [FIXES_APPLIED.md](FIXES_APPLIED.md).

## P0 — Critical / Phase 2 Core
| ID | Area | Legacy Ref | Issue | Target Fix (Phase 2 Flutter) |
|---|---|---|---|---|
| `E-002` | Customer Identity & Token | `KioskKhata.html:122, 131-132, 137-140` | Customer registration never asks for the customer's **name** and displays `#1` instead of formatted `T-001` token. | Add required name input in kiosk flow; store `token_number` + `token_code` (`T-XXX`). |

## P1 — Functional / Phase 2 Queue & Presence
| ID | Area | Legacy Ref | Issue | Target Fix (Phase 2 Flutter) |
|---|---|---|---|---|
| `E-004` | Waiting Queue Action | `KioskKhata.html:132, 154-198` | Missing ability for a waiting customer to **change their requested service** (spec §6.7). | Add `changeService` flow on waiting rows; re-run ETA engine and clear `preferred_staff_id` if no longer eligible. |
| `E-005` | Shift / Off-Day Logic | `KioskKhata.html:120` | `here()` ignores business weekly off-days (`S.biz.wk`) and cannot handle overnight shifts (`shift_start > shift_end`). | Implement `isStaffPresent()` logic from `ARCHITECTURE.md §7`. |
| `E-007b` | Tree & Staff Delete Guard | _Phase 2 companion to `E-007`_ | Soft-delete & orphan permission cleanup are done in Phase 1 (`E-007`), but blocking deletion of a service/staff currently referenced by active/waiting queue rows requires Phase 2 queue records. | Guard `softDeleteSubtree()` and `deactivateStaff()` against active/waiting queue references once Phase 2 queue tables exist. |

## P2 — Queue Accuracy, UX & Polish (Phase 2)
| ID | Area | Legacy Ref | Issue | Target Fix (Phase 2 Flutter) |
|---|---|---|---|---|
| `E-009` | Daily Reset | `KioskKhata.html:122, 130` | `S.q`, `done`, and `left` counts accumulate indefinitely with no `service_date` partitioning. | Partition tokens & counts by local `service_date` (`YYYY-MM-DD`). |
| `E-010` | Waiting Row Metadata | `KioskKhata.html:132` | Waiting queue rows omit explicit **queue position** (`#1 in queue`) and clear **status badge** (e.g., `No eligible staff`, `Ready now`, `Waiting`). | Render position index + concise status badge on every row. |
| `E-011` | Start Guard | `KioskKhata.html:132, 191` | `start()` checks `c.eta.b <= S.en && !act({id:c.eta.sid})`, without explicitly verifying `c` is **first in that assigned staff member's line**. | Explicitly check `firstWaitingForStaff(c.eta.sid)?.id === c.id`. |
| `E-012` | Demo Seed | `KioskKhata.html:196` | `demo()` creates 4 customers without realistic names. | Assign sample names when seeding demo walk-ins. |
