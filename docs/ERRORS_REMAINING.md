# KioskKhata — Errors & Spec Gaps Remaining (`ERRORS_REMAINING.md`)

> Prioritized backlog audited against Phase 2 (`SC-009`–`SC-011`, `v1.2`) Flutter implementation and [CONTEXT.md](CONTEXT.md) / [ARCHITECTURE.md](ARCHITECTURE.md) (`v1.2`).
> **2 open bugs** (reported after `SC-011` / `v1.2`, CI run `50847142665` passed build/tests).
> - Phase 1 resolved: `E-001`, `E-003`, `E-006`, `E-007`, `E-008`, `E-013` (in [ERRORS_FIXED.md](ERRORS_FIXED.md)).
> - Phase 2 resolved: `E-002`, `E-004`, `E-005`, `E-007b`, `E-009`, `E-010`, `E-011`, `E-012` (in [ERRORS_FIXED.md](ERRORS_FIXED.md)).

## Open Errors (`v1.2`)

### `E-014` — Owner-linked staff record has no `staff_code` (ID not shown) and no password (`High`)
- **Reported:** 2026-12-21 (post-`SC-011`)
- **Symptom:** On the live Owner Dashboard, the owner's staff card does not display a Staff ID (`S-01`, etc.), and the owner cannot sign in via `StaffLoginScreen` to update their own status (`in` / `break` / `leave`).
- **Root Cause:** `AuthService.registerOwner()` (`lib/domain/services/auth_service.dart:77-92`) creates the owner-linked `Staff` record directly without calling `StaffService.nextStaffCode()` and without setting `passwordHash` / `passwordSalt`. Consequently `staff.staffCode` is `null`, so `OwnerDashboardScreen` (`:682`) and `StaffListScreen` (`:82`) hide the ID badge, and `StaffService.authenticateStaff()` cannot match the owner's record.
- **Suggested Fix:**
  1. In `AuthService.registerOwner()`, auto-generate `staffCode` via `StaffService.nextStaffCode(existingStaff)` when creating the linked `Staff` record (and optionally allow setting/reusing a staff password or authenticating the owner-linked staff with Owner PIN).
  2. Backfill missing `staffCode` on existing active `Staff` rows (including legacy `v1.1` / owner-linked rows) on app startup or in `StaffService`.
  3. Add a unit test verifying owner-linked staff receives a `staff_code` and can update attendance status.

### `E-015` — Owner cannot directly update staff status from Dashboard / login flow gap (`High`)
- **Reported:** 2026-12-21 (post-`SC-011`)
- **Symptom:** Users cannot update staff status from the Dashboard lock button, and logging in as Owner via the top-right lock icon redirects away to `SetupHub` instead of unlocking the Dashboard toggles in place.
- **Root Cause:**
  1. `OwnerDashboardScreen` (`:202-213`) always sends `!controller.isLoggedIn` taps on `Login to update` to `StaffLoginScreen` (Staff ID + password only), even on the owner's card or when the owner wants to unlock all toggles.
  2. `AdminLoginScreen` (`lib/presentation/auth/admin_login_screen.dart:48-52`) unconditionally navigates to `AppRoutes.setupHub` after login instead of supporting a return-to-dashboard mode to unlock staff status toggles.
  3. If a staff member (or owner-linked staff) has no password set yet, `StaffLoginScreen` shows no fallback option to unlock with Owner PIN.
- **Suggested Fix:**
  1. Support Owner PIN unlock directly from `Login to update` (e.g., owner card opens Owner PIN dialog/login and stays on `OwnerDashboardScreen` with toggles unlocked; or add an "Owner PIN Login" tab/button on `StaffLoginScreen`).
  2. Pass a target/return mode to `AdminLoginScreen` so unlocking from the Dashboard returns to the Dashboard instead of jumping to `SetupHub`.
  3. Ensure `setStaffAttendance()` UI feedback clearly confirms updates or displays any `QueueException`.
