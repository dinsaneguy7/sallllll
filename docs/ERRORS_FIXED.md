# KioskKhata — Errors Fixed (`ERRORS_FIXED.md`)

> Append-only archive of resolved bugs moved from [ERRORS_REMAINING.md](ERRORS_REMAINING.md).
> **Do not read in full at startup** — only append or search by ID.

| ID | Date | Severity | File / Lines | Root Cause | Fix Summary | Verified By |
|---|---|---|---|---|---|---|
| `E-001` | 2026-12-20 | P0 | `lib/domain/services/auth_service.dart`, `readiness_service.dart` | Legacy prototype had simulated face-scan flows and readiness check. | Removed completely in Phase 1 Flutter; auth is Owner PIN only and readiness checks contain zero face-scan logic. | Phase 1 audit + CI run `50567614857` |
| `E-003` | 2026-12-20 | P0 | `lib/core/security/pin_hasher.dart`, `lib/domain/services/auth_service.dart` | Legacy prototype stored plaintext PIN and skipped PIN verification. | Implemented salted iterated HMAC-SHA256 (10k iterations) + constant-time verify and 5-attempt/30s cooldown on login. | Phase 1 audit + CI run `50567614857` |
| `E-006` | 2026-12-20 | P1 | `pubspec.yaml`, `lib/app/app.dart` | Legacy prototype loaded Google Fonts from external HTTPS CDN. | Zero CDN/font URLs in Flutter app; uses offline packages (`crypto`, `shared_preferences`) and system Material 3 fonts. | Phase 1 audit + CI run `50567614857` |
| `E-007` | 2026-12-20 | P1 | `lib/domain/services/service_tree_service.dart`, `staff_service.dart` | Legacy prototype wiped child nodes silently with no soft-delete or orphan cleanup. | Phase 1 blocks switching branch-with-children to leaf, soft-deletes subtrees/staff (`isActive: false`), and clears orphan permissions. (Active-queue guard tracked as Phase 2 `E-007b`.) | Phase 1 audit + CI run `50567614857` |
| `E-008` | 2026-12-20 | P1 | `lib/core/validation/validators.dart:75-90` | Legacy prototype allowed partial shift (`start` without `end` or vice versa). | `Validators.staffShift()` requires both blank (business hours) or both valid non-equal `HH:MM`. | Phase 1 audit + CI run `50567614857` |
| `E-013` | 2026-12-20 | P2 | `lib/domain/services/staff_service.dart:37-52, 95-97` | Legacy prototype snapshotted leaf IDs when `provides_all = true`. | `effectiveLeafIdsForStaff()` dynamically returns all active leaf IDs when `providesAll == true`, and `saveStaff()` clears stale explicit rows. | Phase 1 audit + CI run `50567614857` |
