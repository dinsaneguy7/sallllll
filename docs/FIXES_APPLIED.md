# KioskKhata — Fixes Applied (`FIXES_APPLIED.md`)

> Append-only patch-level log of code/config fixes applied (linked to [ERRORS_FIXED.md](ERRORS_FIXED.md)).
> **Do not read in full at startup** — only append or search by Error ID.

| Date | Fix ID | Error ID | Files Changed | Line Range | Patch Summary |
|---|---|---|---|---|---|
| 2026-12-20 | `FIX-001` | `E-001, E-003, E-006, E-007, E-008, E-013` | `lib/core/security/pin_hasher.dart`, `lib/core/validation/validators.dart`, `lib/app/app.dart`, `lib/domain/services/{auth,service_tree,staff,readiness}_service.dart`, `pubspec.yaml` | Verified in Phase 1 Flutter (`6a93aa2`) | Audited Phase 1 Flutter against legacy `ERRORS_REMAINING.md`; confirmed 6 items resolved in Flutter and moved them to `ERRORS_FIXED.md`. Split active-queue delete guard into Phase 2 `E-007b`. |
| 2026-12-20 | `FIX-002` | `E-002, E-004, E-005, E-007b, E-009, E-010, E-011, E-012` | `lib/domain/models/models.dart`, `lib/core/db/{app,local}_database.dart`, `lib/domain/services/{queue_engine,app_controller,service_tree_service,staff_service}.dart`, `lib/app/routes.dart`, `lib/presentation/setup/setup_{preview,hub}_screen.dart`, `lib/presentation/welcome/welcome_screen.dart`, `lib/presentation/kiosk/customer_kiosk_screen.dart`, `lib/presentation/dashboard/owner_dashboard_screen.dart`, `test/queue_engine_test.dart` | Phase 2 implementation | Implemented Go Live PIN gate, `QueueEngine` (off-days, overnight shifts, greedy ETA, daily partitioning, start guard, change service), active-queue delete guards, Customer Kiosk with `ServiceImageThumbnail`, mockup-inspired Owner Dashboard (no dummy data, placeholder `New Customer` button, 2-column Staff Status grid), and `queue_engine_test.dart`. |
