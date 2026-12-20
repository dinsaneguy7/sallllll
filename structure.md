# KioskKhata — Codebase Structure Reference (`structure.md`)

> Comprehensive index of Phase 1 architecture, data structures, classes, functions, methods, variables, paradigms, and patterns.
> Source of truth for `lib/` and `test/` as of Phase 1 (`schema v1.0`).

---

## 1. Directory Layout & Layered Architecture

KioskKhata follows a **4-layer offline-first architecture** where dependencies point strictly inward toward `domain/` and `core/`:

```text
Kiosk/
├── pubspec.yaml                       # Minimal offline deps: crypto, shared_preferences, flutter_lints
├── analysis_options.yaml              # Lint rules (flutter_lints + relaxed const rules)
├── .github/workflows/flutter_ci.yml   # CI-only build/test/analyze (Web release + Debug APK)
├── docs/                              # Spec, architecture, rolling CACHE.md, change logs
├── lib/
│   ├── main.dart                      # Entry point & dependency bootstrap
│   ├── app/
│   │   ├── app.dart                   # Root MaterialApp, Material 3 theme, AppScope (InheritedNotifier)
│   │   └── routes.dart                # Named routes & Route generator
│   ├── core/
│   │   ├── db/
│   │   │   ├── app_database.dart      # Abstract storage contract + InMemoryDatabase (tests)
│   │   │   └── local_database.dart    # SharedPreferences JSON-table adapter (Android/Web)
│   │   ├── security/
│   │   │   └── pin_hasher.dart        # Offline salted HMAC-SHA256 PIN hashing
│   │   └── validation/
│   │       └── validators.dart        # Shared pure form & domain validators
│   ├── domain/
│   │   ├── models/
│   │   │   └── models.dart            # Immutable entities, enums, value objects, JSON mappers
│   │   └── services/
│   │       ├── app_controller.dart    # App-wide ChangeNotifier & in-memory session
│   │       ├── auth_service.dart      # Owner registration, PIN login, 5-attempt cooldown
│   │       ├── business_service.dart  # Store details validation & persistence
│   │       ├── service_tree_service.dart # Unlimited-depth tree CRUD, price/duration helpers
│   │       ├── staff_service.dart     # Staff CRUD, leaf-only permissions, tri-state logic
│   │       └── readiness_service.dart # Live blocking-error & warning evaluator
│   └── presentation/
│       ├── welcome/welcome_screen.dart
│       ├── auth/
│       │   ├── admin_register_screen.dart
│       │   └── admin_login_screen.dart
│       └── setup/
│           ├── setup_hub_screen.dart
│           ├── business_form_screen.dart
│           ├── co_owners_screen.dart
│           ├── service_tree_screen.dart
│           ├── service_node_form_screen.dart
│           ├── staff_list_screen.dart
│           ├── staff_form_screen.dart
│           ├── staff_service_link_screen.dart
│           └── setup_preview_screen.dart
└── test/
    ├── pin_hasher_test.dart
    ├── auth_service_test.dart
    ├── service_tree_service_test.dart
    ├── staff_permissions_test.dart
    └── readiness_service_test.dart
```

---

## 2. Programming Paradigms

| Paradigm | Where & How Applied |
|---|---|
| **Object-Oriented (OOP)** | Strongly typed entity classes (`Business`, `Owner`, `Staff`, `ServiceNode`), service classes encapsulating business rules, custom domain exceptions, Flutter `Widget` hierarchy. |
| **Functional / Pure Static Helpers** | Side-effect-free `static` functions in `Validators`, `PinHasher`, `ServiceTreeService` (`childrenOf`, `descendantLeaves`, `allLeaves`, `inheritedPriceAncestor`, `effectivePrice`, `durationRange`, `fullPath`), `StaffService` (`nodeTriState`, `effectiveLeafIdsForStaff`), and `ReadinessService.evaluate`. |
| **Immutable Data Modeling** | All domain models use `const` constructors, `final` fields, and `copyWith(...)` with explicit `clear*` boolean flags (`clearShift`, `clearCommonPrice`, `clearOwnPrice`, `clearTimeRule`) for nulling optional fields safely. |
| **Reactive / Declarative UI** | Widgets declare UI as a function of `AppController` state via `AppScope.of(context)` (`InheritedNotifier`). Calling `notifyListeners()` rebuilds subscribed screens automatically. |
| **Asynchronous Programming** | Storage I/O and service mutations use `Future<T>` with `async`/`await`. UI forms guard submission with `_saving` / `_submitting` flags. |
| **Typed Contract-Based Design** | `AppDatabase` defines an abstract interface decoupling all services from concrete storage backends. |

---

## 3. Design Patterns & Architectural Idioms

| Pattern | Implementation | Benefit |
|---|---|---|
| **Repository / Port & Adapter** | `AppDatabase` (port) with `LocalDatabase` (SharedPreferences JSON adapter) and `InMemoryDatabase` (test double). | Enables zero-rewrite swap to SQLite/Drift later and fast unit tests without platform plugins. |
| **Service Layer** | `AuthService`, `BusinessService`, `ServiceTreeService`, `StaffService`, `ReadinessService`. | Keeps validation, invariants, and persistence orchestration out of UI widgets. |
| **Facade / App Controller** | `AppController extends ChangeNotifier` owns all services, caches live lists, holds `currentOwnerId`, and calls `refresh()` + `notifyListeners()`. | Single state entry point for screens; all counts and readiness checks are derived, never duplicated. |
| **Inherited Dependency Injection** | `AppScope extends InheritedNotifier<AppController>` exposes `of(context)` (subscribing) and `read(context)` (non-subscribing). | Zero third-party state/DI packages required. |
| **Private Named Constructor + Async Factory** | `LocalDatabase._(this._prefs)` + `LocalDatabase.open()`, `AppController._(this.db)` + `AppController.initialize(db)`. | Guarantees initialized dependencies before any object instance can exist. |
| **Serialization Factory (`toJson` / `fromJson`)** | Every persistent model implements `Map<String, dynamic> toJson()` and `factory Model.fromJson(...)` matching schema `v1.0` snake_case column names. | 1:1 parity with SQLite DDL (`is_live`, `has_children`, `same_price`, `off_days_json`, etc.). |
| **Strategy / Discriminated Union (Enum)** | `ServiceTimeType { fixed, dynamicRange }` drives validation, persistence fields, and `[bestMin, worstMin]` calculation in `durationRange`. | Clean branching between fixed-duration and range+buffer services. |
| **Composite Tree (Flat Adjacency List)** | `ServiceNode` references `parentId` to represent unlimited-depth categories and bookable leaves in a flat list/table. | Simple storage serialization, easy iterative traversal with explicit `stack` (avoids recursion overflow). |
| **Soft Delete with Cascade Cleanup** | `ServiceTreeService.softDeleteSubtree` marks `isActive: false` across descendants and removes stale permission rows; `StaffService.deactivateStaff` sets `isActive: false` and clears permissions. | Preserves historical references while keeping active views clean. |
| **Derived Tri-State View Model** | Only `(staffId, leafNodeId)` pairs are persisted; `StaffService.nodeTriState` derives `unchecked` / `mixed` / `checked` for branches on demand. | Prevents inconsistent branch/leaf permission drift. |
| **Brute-Force Guard (Cooldown State)** | `AuthService` tracks `_consecutiveFailures` and `_cooldownUntil` (5 failures → 30s lock). | Lightweight offline PIN protection. |
| **Constant-Time Comparison** | `PinHasher._constantTimeEquals` XOR-accumulates byte differences before returning. | Mitigates timing side-channels on hash verification. |
| **Typed Domain Exceptions** | `AuthException`, `BusinessValidationException`, `ServiceTreeException`, `StaffException`. | Consistent, user-readable error messages caught by UI forms. |
| **Static Route Registry** | `AppRoutes` holds string route constants and `onGenerateRoute`. | Centralized navigation mapping with typed `fromRegister` wizard flag. |

---

## 4. Runtime Data Flow

```text
main()
  └─ LocalDatabase.open() ──────────────────────────► AppDatabase
       └─ AppController.initialize(database) ───────► loads Business, Owners, Staff, ServiceNodes, Permissions
            └─ KioskKhataApp -> AppScope -> MaterialApp (AppRoutes)
                 └─ Screen reads AppScope.of(context) / calls AppScope.read(context)
                      └─ AppController method
                           └─ Domain Service (validates via Validators / PinHasher)
                                └─ AppDatabase (LocalDatabase or InMemoryDatabase)
                                     └─ refresh() -> notifyListeners() -> UI rebuilds
```

---

## 5. Entry Point, App Shell & Routing (`lib/main.dart`, `lib/app/`)

### `lib/main.dart`
- `Future<void> main()`: calls `WidgetsFlutterBinding.ensureInitialized()`, opens `LocalDatabase`, initializes `AppController`, launches `KioskKhataApp`.

### `lib/app/app.dart`
- **`KioskKhataApp`** (`StatelessWidget`)
  - Field: `final AppController controller`
  - Configures offline Material 3 light theme (`seedColor: 0xFF0F766E`, `scaffoldBackgroundColor: 0xFFF6F8F7`, `CardThemeData`, `AppBarTheme`, `InputDecorationTheme`).
- **`AppScope`** (`InheritedNotifier<AppController>`)
  - `static AppController of(BuildContext context)` — subscribes widget to `AppController` updates.
  - `static AppController read(BuildContext context)` — reads controller without triggering rebuilds (used inside callbacks/handlers).

### `lib/app/routes.dart`
- **`AppRoutes`**
  - Route constants:
    - `welcome = '/'`
    - `register = '/register'`
    - `login = '/login'`
    - `setupHub = '/setup'`
    - `business = '/setup/business'`
    - `services = '/setup/services'`
    - `staff = '/setup/staff'`
    - `coOwners = '/setup/co-owners'`
    - `preview = '/setup/preview'`
  - Method: `static Route<dynamic> onGenerateRoute(RouteSettings settings, {required AppController controller})` — reads optional `args['fromRegister'] == true` to launch `BusinessFormScreen(wizardMode: fromRegister)`.

---

## 6. Core Utilities (`lib/core/`)

### `lib/core/security/pin_hasher.dart` — `PinHasher`
- Constants: `_iterations = 10000`, `_saltBytes = 16`.
- Methods:
  - `static String generateSalt()` — generates 16 cryptographically random bytes (`Random.secure()`), Base64URL-encoded.
  - `static String hashPin(String pin, String salt)` — iterated HMAC-SHA256 (PBKDF2-like XOR accumulation), Base64URL-encoded.
  - `static bool verifyPin(String pin, String salt, String expectedHash)` — recomputes hash and compares in constant time.
  - `static bool _constantTimeEquals(String a, String b)` — byte-wise XOR diff check.

### `lib/core/validation/validators.dart` — `Validators`
- Constants / Regex:
  - `_phoneRegex = ^[0-9]{10}$`
  - `_pinRegex = ^[0-9]{4,6}$`
  - `_timeRegex = ^([01][0-9]|2[0-3]):[0-5][0-9]$`
  - `_emailRegex = ^[^@\s]+@[^@\s]+\.[^@\s]+$`
  - `weekDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']`
- Methods:
  - `requiredText(String? value, String label)` → `String?`
  - `phone10(String? value, {String label = 'Mobile number'})` → `String?`
  - `optionalEmail(String? value)` → `String?`
  - `pin(String? value)` → `String?`
  - `timeHHMM(String? value, String label)` → `String?`
  - `parseMinutes(String? hhmm)` → `int?`
  - `businessHours(String openTime, String closeTime)` → `String?`
  - `staffShift(String? start, String? end)` → `String?`
  - `positiveInt(String? value, String label)` → `String?`
  - `nonNegativeInt(String? value, String label)` → `String?`
  - `normalizeName(String value)` → `String` (`trim().toLowerCase()`)

### `lib/core/db/app_database.dart`
- **`abstract class AppDatabase`**
  - `getBusiness()`, `saveBusiness(Business)`
  - `getOwners()`, `saveOwner(Owner)`
  - `getStaff({bool includeInactive = false})`, `saveStaff(Staff)`
  - `getServiceNodes({bool includeInactive = false})`, `saveServiceNode(ServiceNode)`, `saveServiceNodes(List<ServiceNode>)`
  - `getPermissions({String? staffId})`, `replaceStaffPermissions(String staffId, List<StaffServicePermission>)`, `removePermissionsForNodes(Set<String> nodeIds)`
  - `clearAll()`
- **`class InMemoryDatabase implements AppDatabase`**
  - Private stores: `_business`, `_owners` (`Map<String, Owner>`), `_staff` (`Map<String, Staff>`), `_nodes` (`Map<String, ServiceNode>`), `_permissions` (`List<StaffServicePermission>`).

### `lib/core/db/local_database.dart` — `LocalDatabase implements AppDatabase`
- Private field: `final SharedPreferences _prefs`
- Storage keys:
  - `_kSchemaVersion = 'kk_schema_version'` (initialized to `'1.0.0'`)
  - `_kBusiness = 'kk_businesses'`
  - `_kOwners = 'kk_owners'`
  - `_kStaff = 'kk_staff'`
  - `_kServiceNodes = 'kk_service_nodes'`
  - `_kPermissions = 'kk_staff_service_permissions'`
- Factory: `static Future<LocalDatabase> open()`
- Internal helpers: `_readList(String key)`, `_writeList(String key, List<Map<String, dynamic>> rows)`
- Implements all `AppDatabase` methods via JSON array upsert/filter/sort.

---

## 7. Domain Models & Enums (`lib/domain/models/models.dart`)

| Type | Kind | Fields | Getters / Methods |
|---|---|---|---|
| `Business` | Entity | `id`, `name`, `location`, `phone`, `openTime`, `closeTime`, `offDays` (`List<String>`), `isLive` (`bool`), `createdAt`, `updatedAt` | `copyWith`, `toJson`, `fromJson` |
| `Owner` | Entity | `id`, `businessId`, `name`, `phone`, `email?`, `address`, `pinHash`, `pinSalt`, `isPrimary`, `servesCustomers`, `staffId?`, `createdAt` | `copyWith`, `toJson`, `fromJson` |
| `Staff` | Entity | `id`, `businessId`, `name`, `phone`, `shiftStart?`, `shiftEnd?`, `providesAll`, `attendanceStatus` (default `'in'`), `isActive` (default `true`), `createdAt`, `updatedAt` | `usesBusinessHours`, `copyWith` (`clearShift`), `toJson`, `fromJson` |
| `ServiceTimeType` | Enum | `fixed`, `dynamicRange` | Serialized as `'fixed'` / `'dynamic'` |
| `ServiceNode` | Entity | `id`, `businessId`, `parentId?`, `name`, `hasChildren`, `samePrice`, `commonPrice?`, `ownPrice?`, `timeType?`, `durationMin?`, `minMin?`, `maxMin?`, `bufferMin`, `sortOrder`, `isActive` | `isLeaf` (`!hasChildren`), `copyWith` (`clearCommonPrice`, `clearOwnPrice`, `clearTimeRule`), `toJson`, `fromJson` |
| `StaffServicePermission` | Join Entity | `staffId`, `serviceNodeId`, `createdAt` | `toJson`, `fromJson` |
| `TriState` | Enum | `unchecked`, `mixed`, `checked` | Derived checkbox state for branch nodes |
| `ReadinessIssue` | Value Object | `message`, `section?` | — |
| `ReadinessReport` | Value Object | `errors` (`List<ReadinessIssue>`), `warnings` (`List<ReadinessIssue>`) | `isReady` (`errors.isEmpty`) |
| `DurationRange` | Value Object | `bestMin`, `worstMin` | `formatLabel()` (`"X min"` or `"X–Y min"`) |

---

## 8. Domain Services (`lib/domain/services/`)

### `auth_service.dart`
- **`AuthException implements Exception`** (`final String message`)
- **`AuthService`**
  - Constants: `maxFailedAttempts = 5`, `cooldownDuration = Duration(seconds: 30)`.
  - Fields: `final AppDatabase _db`, `int _consecutiveFailures`, `DateTime? _cooldownUntil`.
  - Getter: `Duration? get remainingCooldown` (auto-resets expired cooldown).
  - Methods:
    - `registerOwner({businessId, name, phone, email, address, pin, confirmPin, servesCustomers, allowAdditionalOwner = false})` → `Future<Owner>` (hashes PIN, creates linked `Staff` when `servesCustomers` is true, blocks unauthenticated second owner).
    - `login({ownerId, pin})` → `Future<Owner>` (checks cooldown, validates PIN format, verifies hash, increments failures or resets on success).
    - `static String _newId(String prefix)` — timestamp-based ID (`prefix_<microseconds>`).

### `business_service.dart`
- **`BusinessValidationException implements Exception`** (`final String message`)
- **`BusinessService`**
  - Field: `final AppDatabase _db`.
  - Method: `saveBusiness({businessId, name, location, phone, openTime, closeTime, offDays})` → `Future<Business>` (sanitizes `offDays` against `Validators.weekDays`, preserves existing `id`, `isLive`, `createdAt`).

### `service_tree_service.dart`
- **`ServiceTreeException implements Exception`** (`final String message`)
- **`ServiceTreeService`**
  - Field: `final AppDatabase _db`.
  - Pure static helpers:
    - `childrenOf(nodes, parentId)` → sorted active direct children.
    - `descendantLeaves(nodes, nodeId)` → iterative stack DFS returning active descendant leaves (or `[node]` if already leaf).
    - `allLeaves(nodes)` → all active leaf nodes.
    - `inheritedPriceAncestor(nodes, parentId)` → nearest active ancestor branch with `samePrice && commonPrice != null`.
    - `effectivePrice(nodes, node)` → inherited `commonPrice` or node's own price.
    - `durationRange(leaf)` → `DurationRange(d, d)` for `fixed`, `DurationRange(min, max + buffer)` for `dynamicRange`.
    - `fullPath(nodes, nodeId)` → breadcrumb string (`A › B › C`).
  - Instance async methods:
    - `saveNode({existingId, businessId, parentId, name, hasChildren, samePrice, commonPrice, ownPrice, timeType, durationMin, minMin, maxMin, bufferMin = 0})` → enforces case-insensitive sibling uniqueness, prevents branch→leaf switch with active children, validates price/time rules.
    - `softDeleteSubtree(nodeId)` → iterative DFS marks subtree `isActive: false` and calls `removePermissionsForNodes`.

### `staff_service.dart`
- **`StaffException implements Exception`** (`final String message`)
- **`StaffService`**
  - Field: `final AppDatabase _db`.
  - Pure static helpers:
    - `nodeTriState({allNodes, nodeId, selectedLeafIds})` → `TriState` (`unchecked`, `mixed`, `checked`).
    - `effectiveLeafIdsForStaff({staff, allNodes, allPermissions})` → returns all active leaves if `staff.providesAll`, else filtered active permission leaf IDs.
  - Instance async methods:
    - `saveStaff({existingId, businessId, name, phone, shiftStart, shiftEnd, providesAll})` → clears explicit permissions when `providesAll == true`.
    - `saveLeafPermissions({staffId, selectedNodeIds})` → filters strictly to valid active leaf IDs before persisting.
    - `deactivateStaff(staffId)` → soft-deletes staff (`isActive: false`) and clears their permissions.

### `readiness_service.dart`
- **`ReadinessService`**
  - `static ReadinessReport evaluate({business, owners, nodes, staffList, permissions})`
    - **Blocking errors:** missing business, no owner with valid hash+salt, zero active leaves, any empty branch category, zero active staff.
    - **Warnings:** non-`providesAll` staff with zero assigned services, staff shift extending outside business hours, active leaf with zero eligible staff.

### `app_controller.dart` — `AppController extends ChangeNotifier`
- Public dependencies: `db`, `authService`, `businessService`, `treeService`, `staffService`.
- In-memory state: `_pendingBusinessId = 'biz_default'`, `business`, `owners`, `staffList`, `serviceNodes`, `permissions`, `currentOwnerId` (never persisted to disk).
- Computed getters: `businessId`, `hasOwners`, `isLoggedIn`, `currentOwner`, `activeLeaves`, `readiness`.
- Lifecycle & actions:
  - `static Future<AppController> initialize(AppDatabase db)`
  - `refresh()` — reloads all tables from `db` and notifies listeners.
  - `registerOwner(...)`, `login(...)`, `logout()`
  - `saveBusiness(...)`, `saveServiceNode(...)`, `deleteServiceSubtree(nodeId)`
  - `saveStaff(...)`, `saveStaffLeafPermissions(...)`, `deactivateStaff(staffId)`
  - `isOwnerStaff(String staffId)` → `bool`

---

## 9. Presentation Layer (`lib/presentation/`)

| Screen / Widget | Type | Key Fields / State | Key Methods / Behavior |
|---|---|---|---|
| `WelcomeScreen` | `StatelessWidget` | — | Adapts primary CTA between first-run (`Register`) and returning (`Login`). |
| `AdminRegisterScreen` | `StatefulWidget` | `isCoOwnerMode`, `_formKey`, `_nameCtrl`, `_phoneCtrl`, `_emailCtrl`, `_addressCtrl`, `_pinCtrl`, `_confirmPinCtrl`, `_servesCustomers`, `_saving`, `_error` | `_submit()`, `dispose()`. Shared for primary admin and co-owner creation. |
| `AdminLoginScreen` | `StatefulWidget` | `_formKey`, `_pinCtrl`, `_selectedOwnerId`, `_submitting`, `_error` | `_submit()`, `dispose()`. Shows owner selector cards when `owners.length > 1`. |
| `SetupHubScreen` | `StatelessWidget` | — | Checklist dashboard with live derived badges, logout action. |
| `_HubTile` | `StatelessWidget` | `icon`, `title`, `subtitle`, `badgeText`, `badgeColor`, `onTap` | Private card row widget for `SetupHubScreen`. |
| `BusinessFormScreen` | `StatefulWidget` | `wizardMode`, `_formKey`, `_nameCtrl`, `_locationCtrl`, `_phoneCtrl`, `_openCtrl` (`'09:00'`), `_closeCtrl` (`'20:00'`), `_offDays` (`Set<String>`), `_initialized`, `_saving`, `_error` | `didChangeDependencies()`, `_pickTime()`, `_save()`, `dispose()`. |
| `CoOwnersScreen` | `StatelessWidget` | — | Lists existing owners and navigates to `AdminRegisterScreen(isCoOwnerMode: true)`. |
| `ServiceTreeScreen` | `StatefulWidget` | `_pathIds` (`List<String>`) | `_confirmDelete()`. Breadcrumb drill-down over unlimited-depth tree. |
| `_BreadcrumbBar` | `StatelessWidget` | `allNodes`, `pathIds`, `onNavigate` | Private breadcrumb bar widget. |
| `_ServiceNodeTile` | `StatelessWidget` | `node`, `allNodes`, `onOpen`, `onEdit`, `onDelete` | Private list tile displaying price/duration/branch metadata. |
| `ServiceNodeFormScreen` | `StatefulWidget` | `parentId`, `existingNode`, `_formKey`, `_nameCtrl`, `_commonPriceCtrl`, `_ownPriceCtrl`, `_durationCtrl`, `_minCtrl`, `_maxCtrl`, `_bufferCtrl` (`'0'`), `_hasChildren`, `_samePrice`, `_initialized`, `_saving`, `_error` | `didChangeDependencies()`, `_save()`, `dispose()`. Shows inherited price readout & `ChoiceChip` time rule. |
| `StaffListScreen` | `StatelessWidget` | — | `_confirmRemove()`. Lists active staff with `(Owner)` badge and shift summary. |
| `StaffFormScreen` | `StatefulWidget` | `existingStaff`, `_formKey`, `_nameCtrl`, `_phoneCtrl`, `_shiftStartCtrl`, `_shiftEndCtrl`, `_providesAll`, `_saving`, `_error` | `initState()`, `_pickTime()`, `_save()`, `dispose()`. Notes no staff login accounts. |
| `StaffServiceLinkScreen` | `StatefulWidget` | `staff`, `_selectedLeafIds` (`Set<String>`), `_initialized`, `_saving` | `didChangeDependencies()`, `_toggleNode()`, `_save()`. Recursive tri-state `CheckboxListTile` tree; persists leaf IDs only. |
| `SetupPreviewScreen` | `StatefulWidget` | `_tabIndex` (`0 = By Staff`, `1 = By Service`) | Toggle via `ChoiceChip`, readiness errors/warnings banner. |

---

## 10. Test Suite (`test/`)

| File | Group | Verified Behaviors |
|---|---|---|
| `pin_hasher_test.dart` | `PinHasher` | Deterministic hashing for same PIN+salt; distinct hashes for different salts; verifies matching PIN and rejects wrong PIN. |
| `auth_service_test.dart` | `AuthService` | Registers primary owner with hashed PIN & optional linked staff; blocks second unauthenticated owner; valid login + 5-fail cooldown lock. |
| `service_tree_service_test.dart` | `ServiceTreeService` | Case-insensitive sibling uniqueness; inherited common price & duration ranges; soft delete cascade + stale permission cleanup. |
| `staff_permissions_test.dart` | `StaffService permissions` | Persists leaf IDs only and derives tri-state branch values. |
| `readiness_service_test.dart` | `ReadinessService` | Flags missing store/owner/leaves/staff as blocking errors; returns ready with warning when shift exceeds store hours. |

> Note: Per workspace rules (`AGENTS.md`), all Flutter commands (`pub get`, `analyze`, `test`, `build`) run in **GitHub Actions** (`.github/workflows/flutter_ci.yml`), not locally.

---

## 11. Non-Negotiable Architectural Invariants

1. **100% Offline-First:** Zero cloud APIs, zero CDN fonts/assets.
2. **No Plaintext PINs:** Always salted iterated HMAC-SHA256 (`PinHasher`); `currentOwnerId` session stays strictly in-memory.
3. **No Staff Login Accounts (Phase 1):** Staff rows hold contact/shift/eligibility only.
4. **Leaf-Only Eligibility:** Permissions stored strictly as `(staff_id, leaf_node_id)`; branch checkboxes are always derived (`TriState`).
5. **Derived Counts & Readiness:** Dashboard badges and readiness issues are always computed live from records, never stored manually.
6. **Flutter Version Compatibility:** Uses `CardThemeData`, `ChoiceChip`/cards, and explicit hex colors (avoiding deprecated `Radio.groupValue`, `DropdownButtonFormField.value`, and `withOpacity`/`withValues`).
