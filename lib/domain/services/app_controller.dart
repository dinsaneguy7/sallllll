import 'package:flutter/foundation.dart';

import '../../core/db/app_database.dart';
import '../../core/security/pin_hasher.dart';
import '../../core/sync/supabase_build_config.dart';
import '../../core/sync/supabase_rest_client.dart';
import '../../core/sync/sync_config.dart';
import '../../core/sync/sync_engine.dart';
import '../models/models.dart';
import 'auth_service.dart';
import 'business_service.dart';
import 'image_cache_service.dart';
import 'queue_engine.dart';
import 'readiness_service.dart';
import 'service_tree_service.dart';
import 'staff_service.dart';

/// App-wide state controller for Phase 1 & Phase 2.
/// Keeps session strictly in-memory (`currentOwnerId`) and derives all counts,
/// ETAs, and readiness checks directly from live records.
class AppController extends ChangeNotifier {
  AppController._(this.db)
      : authService = AuthService(db),
        businessService = BusinessService(db),
        treeService = ServiceTreeService(db),
        staffService = StaffService(db),
        imageCacheService = ImageCacheService(),
        queueEngine = QueueEngine(db) {
    syncEngine = SyncEngine(
      db: db,
      onStatusChanged: (_) => notifyListeners(),
      onRemoteDataPulled: () => refresh(triggerSync: false),
    );
  }

  final AppDatabase db;
  final AuthService authService;
  final BusinessService businessService;
  final ServiceTreeService treeService;
  final StaffService staffService;
  final ImageCacheService imageCacheService;
  final QueueEngine queueEngine;
  late final SyncEngine syncEngine;

  String _pendingBusinessId = 'biz_default';
  Business? business;
  List<Owner> owners = [];
  List<Staff> staffList = [];
  List<ServiceNode> serviceNodes = [];
  List<ServiceNodeImage> serviceNodeImages = [];
  List<StaffServicePermission> permissions = [];
  List<QueueCustomer> queueCustomers = [];
  List<AttendanceLog> attendanceLogs = [];
  SyncConfig syncConfig = const SyncConfig();
  String? currentOwnerId;

  SyncStatusSnapshot get syncStatus => syncEngine.status;

  Map<String, List<Staff>> get duplicateStaffCodes =>
      StaffService.findDuplicateStaffCodes(staffList);

  String get businessId => business?.id ?? _pendingBusinessId;
  bool get hasOwners => owners.isNotEmpty;
  bool get isLoggedIn => currentOwnerId != null;

  Owner? get currentOwner {
    if (currentOwnerId == null) return null;
    for (final o in owners) {
      if (o.id == currentOwnerId) return o;
    }
    return null;
  }

  List<ServiceNode> get activeLeaves =>
      ServiceTreeService.allLeaves(serviceNodes);

  ReadinessReport get readiness => ReadinessService.evaluate(
        business: business,
        owners: owners,
        nodes: serviceNodes,
        staffList: staffList,
        permissions: permissions,
      );

  QueueSnapshot queueSnapshot([DateTime? now]) => QueueEngine.computeSnapshot(
        business: business,
        staffList: staffList,
        nodes: serviceNodes,
        permissions: permissions,
        customers: queueCustomers,
        now: now ?? DateTime.now(),
      );

  bool get isLive => business?.isLive ?? false;

  static Future<AppController> initialize(AppDatabase db) async {
    final controller = AppController._(db);
    final storedConfig = await db.getSyncConfig();
    controller.syncConfig = SupabaseBuildConfig.applyDefaults(storedConfig);
    await controller.refresh(triggerSync: false);
    await controller.syncEngine.configure(controller.syncConfig);
    return controller;
  }

  Future<void> saveSyncConfig(SyncConfig config) async {
    syncConfig = config;
    await db.saveSyncConfig(config);
    await syncEngine.configure(config);
    notifyListeners();
  }

  Future<SyncStatusSnapshot> syncNow() async {
    final status = await syncEngine.syncNow();
    syncConfig = syncEngine.config;
    notifyListeners();
    return status;
  }

  /// Signs in a shop owner using the auto-generated Shop ID (email) and
  /// password, automatically binds this device to their tenant & branch, and
  /// pulls their store data. Never exposes technical details in errors.
  Future<({bool needsLocalPinSetup, bool isLive})> signInShopAccount({
    required String loginId,
    required String password,
  }) async {
    final cfg = SupabaseBuildConfig.applyDefaults(syncConfig);
    if (!cfg.hasCredentials) {
      throw AuthException(
        'This device is not ready for online sign-in yet. Please contact support.',
      );
    }
    final email = loginId.trim();
    if (email.isEmpty || password.isEmpty) {
      throw AuthException('Please enter your Shop ID and password.');
    }

    final anonClient = SupabaseRestClient(
      supabaseUrl: cfg.supabaseUrl!,
      anonKey: cfg.supabaseAnonKey!,
    );
    try {
      final session = await anonClient.signInWithPasswordSession(
        email: email,
        password: password,
      );
      final authed = SupabaseRestClient(
        supabaseUrl: cfg.supabaseUrl!,
        anonKey: cfg.supabaseAnonKey!,
        accessToken: session.accessToken,
      );
      try {
        final memberships = await authed.selectRows(
          'tenant_memberships',
          filters: {
            'user_id': 'eq.${session.userId}',
            'is_active': 'eq.true',
          },
          orderBy: 'created_at.asc',
        );
        if (memberships.isEmpty) {
          throw AuthException(
            'No active shop is linked to this account yet. Please contact support.',
          );
        }
        final membership = memberships.first;
        final tenantId = membership['tenant_id']?.toString() ?? '';
        var branchId = membership['branch_id']?.toString() ?? '';
        var syncMode = cfg.mode;

        if (branchId.isEmpty) {
          final branches = await authed.selectRows(
            'branches',
            filters: {'tenant_id': 'eq.$tenantId'},
            orderBy: 'created_at.asc',
          );
          if (branches.isEmpty) {
            throw AuthException(
              'No branch is set up for this shop yet. Please contact support.',
            );
          }
          branchId = branches.first['id']?.toString() ?? '';
          syncMode = SyncModeCodec.fromDb(
            branches.first['sync_mode_default']?.toString(),
          );
        } else {
          final branches = await authed.selectRows(
            'branches',
            filters: {'id': 'eq.$branchId'},
          );
          if (branches.isNotEmpty) {
            syncMode = SyncModeCodec.fromDb(
              branches.first['sync_mode_default']?.toString(),
            );
          }
        }

        final nextConfig = cfg.copyWith(
          mode: syncMode,
          tenantId: tenantId,
          branchId: branchId,
          deviceId: cfg.deviceId ?? 'dev_${DateTime.now().millisecondsSinceEpoch}',
          deviceName: cfg.deviceName ?? 'Shop Device',
          deviceRole: DeviceRole.owner,
        );
        syncEngine.setAccessToken(session.accessToken);
        await saveSyncConfig(nextConfig);
        await syncNow();
        await refresh(triggerSync: false);

        if (owners.isNotEmpty) {
          currentOwnerId = owners.first.id;
          notifyListeners();
          return (needsLocalPinSetup: false, isLive: isLive);
        }
        return (needsLocalPinSetup: true, isLive: false);
      } finally {
        authed.dispose();
      }
    } on SyncException catch (e) {
      if (e.isOffline) {
        throw AuthException(
          'Unable to connect right now. Check your internet and try again.',
        );
      }
      throw AuthException('Incorrect Shop ID or password.');
    } finally {
      anonClient.dispose();
    }
  }

  Future<void> refresh({bool triggerSync = true}) async {
    business = await db.getBusiness();
    if (business != null) {
      _pendingBusinessId = business!.id;
    }
    owners = await db.getOwners();
    final allStaff = await db.getStaff(includeInactive: true);
    final mutableAll = List<Staff>.from(allStaff);
    for (var i = 0; i < mutableAll.length; i++) {
      final s = mutableAll[i];
      if ((s.staffCode ?? '').trim().isEmpty) {
        final code = StaffService.nextStaffCode(mutableAll);
        final updated = s.copyWith(
          staffCode: code,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        );
        await db.saveStaff(updated);
        mutableAll[i] = updated;
      }
    }
    staffList = await db.getStaff();
    serviceNodes = await db.getServiceNodes();
    serviceNodeImages = await db.getServiceNodeImages();
    permissions = await db.getPermissions();
    queueCustomers = await db.getQueueCustomers();
    attendanceLogs = await db.getAttendanceLogs();
    syncConfig = await db.getSyncConfig();
    notifyListeners();
    if (triggerSync) {
      syncEngine.schedulePush();
    }
  }

  Future<Owner> registerOwner({
    required String name,
    required String phone,
    String? email,
    required String address,
    required String pin,
    required String confirmPin,
    required bool servesCustomers,
    bool allowAdditionalOwner = false,
  }) async {
    final owner = await authService.registerOwner(
      businessId: businessId,
      name: name,
      phone: phone,
      email: email,
      address: address,
      pin: pin,
      confirmPin: confirmPin,
      servesCustomers: servesCustomers,
      allowAdditionalOwner: allowAdditionalOwner,
    );
    if (!allowAdditionalOwner) {
      currentOwnerId = owner.id;
    }
    await refresh();
    return owner;
  }

  Future<Owner> login({
    required String ownerId,
    required String pin,
  }) async {
    final owner = await authService.login(ownerId: ownerId, pin: pin);
    currentOwnerId = owner.id;
    notifyListeners();
    return owner;
  }

  void logout() {
    currentOwnerId = null;
    notifyListeners();
  }

  Future<Business> saveBusiness({
    required String name,
    required String location,
    required String phone,
    required String openTime,
    required String closeTime,
    required List<String> offDays,
    double? latitude,
    double? longitude,
    bool clearGpsLocation = false,
    int? geofenceRadiusM,
  }) async {
    final saved = await businessService.saveBusiness(
      businessId: businessId,
      name: name,
      location: location,
      phone: phone,
      openTime: openTime,
      closeTime: closeTime,
      offDays: offDays,
      latitude: latitude,
      longitude: longitude,
      clearGpsLocation: clearGpsLocation,
      geofenceRadiusM: geofenceRadiusM,
    );
    await refresh();
    return saved;
  }

  Future<ServiceNode> saveServiceNode({
    String? existingId,
    required String? parentId,
    required String name,
    required bool hasChildren,
    required bool samePrice,
    bool sameVisuals = false,
    int? commonPrice,
    int? ownPrice,
    ServiceTimeType? timeType,
    int? durationMin,
    int? minMin,
    int? maxMin,
    int bufferMin = 0,
    List<ServiceNodeImage>? images,
  }) async {
    final saved = await treeService.saveNode(
      existingId: existingId,
      businessId: businessId,
      parentId: parentId,
      name: name,
      hasChildren: hasChildren,
      samePrice: samePrice,
      sameVisuals: sameVisuals,
      commonPrice: commonPrice,
      ownPrice: ownPrice,
      timeType: timeType,
      durationMin: durationMin,
      minMin: minMin,
      maxMin: maxMin,
      bufferMin: bufferMin,
    );
    if (images != null) {
      final normalized = [
        for (var i = 0; i < images.length; i++)
          images[i].copyWith(serviceNodeId: saved.id, sortOrder: i),
      ];
      await db.replaceServiceNodeImages(saved.id, normalized);
    }
    await refresh();
    return saved;
  }

  Future<void> replaceServiceNodeImages(
    String nodeId,
    List<ServiceNodeImage> images,
  ) async {
    final normalized = [
      for (var i = 0; i < images.length; i++)
        images[i].copyWith(serviceNodeId: nodeId, sortOrder: i),
    ];
    await db.replaceServiceNodeImages(nodeId, normalized);
    await refresh();
  }

  Future<void> deleteServiceSubtree(String nodeId) async {
    await treeService.softDeleteSubtree(nodeId);
    await refresh();
  }

  Future<Staff> saveStaff({
    String? existingId,
    required String name,
    required String phone,
    String? staffCode,
    String? password,
    String? shiftStart,
    String? shiftEnd,
    required bool providesAll,
  }) async {
    final saved = await staffService.saveStaff(
      existingId: existingId,
      businessId: businessId,
      name: name,
      phone: phone,
      staffCode: staffCode,
      password: password,
      shiftStart: shiftStart,
      shiftEnd: shiftEnd,
      providesAll: providesAll,
    );
    await refresh();
    return saved;
  }

  Future<Staff> authenticateStaff({
    required String staffCode,
    required String password,
  }) {
    return staffService.authenticateStaff(
      staffCode: staffCode,
      password: password,
    );
  }

  Future<void> saveStaffLeafPermissions({
    required String staffId,
    required Set<String> selectedLeafIds,
  }) async {
    await staffService.saveLeafPermissions(
      staffId: staffId,
      selectedNodeIds: selectedLeafIds,
    );
    await refresh();
  }

  Future<void> deactivateStaff(String staffId) async {
    await staffService.deactivateStaff(staffId);
    await refresh();
  }

  bool isOwnerStaff(String staffId) => owners.any((o) => o.staffId == staffId);

  /// Phase 2 Go Live PIN gate: requires zero blocking readiness errors and a
  /// valid owner PIN before activating `business.isLive`.
  Future<Business> goLive({
    required String ownerId,
    required String pin,
  }) async {
    final report = readiness;
    if (!report.isReady || business == null) {
      throw QueueException(
        'Cannot Go Live until all blocking setup errors are fixed.',
      );
    }
    final owner = await authService.login(ownerId: ownerId, pin: pin);
    currentOwnerId = owner.id;
    final liveBiz = business!.copyWith(
      isLive: true,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await db.saveBusiness(liveBiz);
    await refresh();
    return liveBiz;
  }

  Future<QueueCustomer> registerCustomer({
    required String name,
    String? photoBase64,
    String? serviceNodeId,
    String? preferredStaffId,
    List<QueueServiceSelection>? serviceSelections,
    DateTime? now,
  }) async {
    final customer = await queueEngine.registerCustomer(
      businessId: businessId,
      name: name,
      photoBase64: photoBase64,
      serviceNodeId: serviceNodeId,
      preferredStaffId: preferredStaffId,
      serviceSelections: serviceSelections,
      now: now,
    );
    await refresh();
    return customer;
  }

  Future<QueueCustomer> updateCustomer({
    required String customerId,
    String? newName,
    String? photoBase64,
    bool clearPhoto = false,
    required List<QueueServiceSelection> newSelections,
    DateTime? now,
  }) async {
    final updated = await queueEngine.updateCustomer(
      customerId: customerId,
      newName: newName,
      photoBase64: photoBase64,
      clearPhoto: clearPhoto,
      newSelections: newSelections,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> changeCustomerService({
    required String customerId,
    required String newServiceNodeId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.changeService(
      customerId: customerId,
      newServiceNodeId: newServiceNodeId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> startServiceSelection({
    required String customerId,
    required int serviceIndex,
    required String staffId,
    String? overrideReason,
    DateTime? now,
  }) async {
    if (business == null) {
      throw QueueException('Store details must be configured first.');
    }
    final updated = await queueEngine.startServiceSelection(
      customerId: customerId,
      serviceIndex: serviceIndex,
      staffId: staffId,
      business: business!,
      overrideReason: overrideReason,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> startServiceBuffer({
    required String customerId,
    required int serviceIndex,
    DateTime? now,
  }) async {
    final updated = await queueEngine.startServiceBuffer(
      customerId: customerId,
      serviceIndex: serviceIndex,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> resumeServiceSelection({
    required String customerId,
    required int serviceIndex,
    DateTime? now,
  }) async {
    if (business == null) {
      throw QueueException('Store details must be configured first.');
    }
    final updated = await queueEngine.resumeServiceSelection(
      customerId: customerId,
      serviceIndex: serviceIndex,
      business: business!,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<void> updateOverrideReasons(List<String> reasons) async {
    if (business == null) return;
    final cleaned = reasons
        .map((r) => r.trim())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList();
    if (cleaned.isEmpty) {
      throw QueueException('Keep at least one override reason.');
    }
    final updated = business!.copyWith(
      overrideReasons: cleaned,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await db.saveBusiness(updated);
    await refresh();
  }

  Future<QueueCustomer> completeServiceSelection({
    required String customerId,
    required int serviceIndex,
    DateTime? now,
  }) async {
    final updated = await queueEngine.completeServiceSelection(
      customerId: customerId,
      serviceIndex: serviceIndex,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> startCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    if (business == null) {
      throw QueueException('Store details must be configured first.');
    }
    final updated = await queueEngine.startCustomer(
      customerId: customerId,
      business: business!,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> completeCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.completeCustomer(
      customerId: customerId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> payAndCompleteCustomer({
    required String customerId,
    DiscountType discountType = DiscountType.none,
    double discountValue = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? paymentNote,
    DateTime? now,
  }) async {
    final updated = await queueEngine.payAndCompleteCustomer(
      customerId: customerId,
      discountType: discountType,
      discountValue: discountValue,
      paymentMethod: paymentMethod,
      paymentNote: paymentNote,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> undoServiceStart({
    required String customerId,
    required int serviceIndex,
    required String reason,
    DateTime? now,
  }) async {
    final updated = await queueEngine.undoServiceStart(
      customerId: customerId,
      serviceIndex: serviceIndex,
      reason: reason,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> handoffServiceWithPin({
    required String customerId,
    required int serviceIndex,
    required String newStaffId,
    required String ownerPin,
    DateTime? now,
  }) async {
    if (business == null) {
      throw QueueException('Store details must be configured first.');
    }
    final trimmedPin = ownerPin.trim();
    final pinValid = owners.any(
      (o) => PinHasher.verifyPin(trimmedPin, o.pinSalt, o.pinHash),
    );
    if (!pinValid) {
      throw QueueException('Invalid Owner PIN.');
    }
    final updated = await queueEngine.handoffService(
      customerId: customerId,
      serviceIndex: serviceIndex,
      newStaffId: newStaffId,
      business: business!,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> addServiceToCustomer({
    required String customerId,
    required String serviceNodeId,
    String? preferredStaffId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.addServiceToCustomer(
      customerId: customerId,
      serviceNodeId: serviceNodeId,
      preferredStaffId: preferredStaffId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> cancelServiceSelectionWithPin({
    required String customerId,
    required int serviceIndex,
    required String reason,
    required String ownerPin,
    DateTime? now,
  }) async {
    if (reason.trim().isEmpty) {
      throw QueueException('Please provide a reason to cancel this service.');
    }
    final trimmedPin = ownerPin.trim();
    final pinValid = owners.any(
      (o) => PinHasher.verifyPin(trimmedPin, o.pinSalt, o.pinHash),
    );
    if (!pinValid) {
      throw QueueException('Invalid Owner PIN.');
    }
    final updated = await queueEngine.cancelServiceSelection(
      customerId: customerId,
      serviceIndex: serviceIndex,
      reason: reason,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> cancelRemainingServicesWithPin({
    required String customerId,
    required String reason,
    required String ownerPin,
    DateTime? now,
  }) async {
    if (reason.trim().isEmpty) {
      throw QueueException(
        'Please provide a reason to cancel remaining services.',
      );
    }
    final trimmedPin = ownerPin.trim();
    final pinValid = owners.any(
      (o) => PinHasher.verifyPin(trimmedPin, o.pinSalt, o.pinHash),
    );
    if (!pinValid) {
      throw QueueException('Invalid Owner PIN.');
    }
    final updated = await queueEngine.cancelRemainingServices(
      customerId: customerId,
      reason: reason,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> holdCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.holdCustomer(
      customerId: customerId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> resumeHeldCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.resumeHeldCustomer(
      customerId: customerId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<QueueCustomer> markCustomerLeft({
    required String customerId,
    DateTime? now,
  }) async {
    final updated = await queueEngine.markLeft(
      customerId: customerId,
      now: now,
    );
    await refresh();
    return updated;
  }

  Future<Staff> setStaffAttendance({
    required String staffId,
    required String status,
    String? source,
    String? note,
    DateTime? now,
  }) async {
    final updated = await queueEngine.setStaffAttendance(
      staffId: staffId,
      status: status,
      source: source ?? (currentOwnerId != null ? 'owner' : 'staff'),
      note: note,
      now: now,
    );
    await refresh();
    return updated;
  }

  void tickClock() => notifyListeners();
}
