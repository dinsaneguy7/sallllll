# KioskKhata — Fixes Applied (`FIXES_APPLIED.md`)

> Append-only patch-level log of code/config fixes applied (linked to [ERRORS_FIXED.md](ERRORS_FIXED.md)).
> **Do not read in full at startup** — only append or search by Error ID.

| Date | Fix ID | Error ID | Files Changed | Line Range | Patch Summary |
|---|---|---|---|---|---|
| 2026-12-20 | `FIX-001` | `E-001, E-003, E-006, E-007, E-008, E-013` | `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart`, `lib/app/app.dart`, `lib/domain/services/{auth,service_tree,staff,readiness}_service.dart`, `pubspec.yaml` | Verified in Phase 1 Flutter (`6a93aa2`) | Audited Phase 1 Flutter against legacy `ERRORS_REMAINING.md`; confirmed 6 items resolved in Flutter and moved them to `ERRORS_FIXED.md`. Split active-queue delete guard into Phase 2 `E-007b`. |
