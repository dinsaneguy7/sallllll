import 'package:flutter/foundation.dart';

import '../../core/db/app_database.dart';
import '../models/models.dart';
import 'auth_service.dart';
import 'business_service.dart';
import 'image_cache_service.dart';
import 'readiness_service.dart';
import 'service_tree_service.dart';
import 'staff_service.dart';

/// App-wide state controller for Phase 1.
/// Keeps session strictly in-memory (`currentOwnerId`) and derives all counts
/// and readiness checks directly from live records.
class AppController extends ChangeNotifier {
  AppController._(this.db)
      : authService = AuthService(db),
        businessService = BusinessService(db),
        treeService = ServiceTreeService(db),
        staffService = StaffService(db),
        imageCacheService = ImageCacheService();

  final AppDatabase db;
  final AuthService authService;
  final BusinessService businessService;
  final ServiceTreeService treeService;
  final StaffService staffService;
  final ImageCacheService imageCacheService;

  String _pendingBusinessId = 'biz_default';
  Business? business;
  List<Owner> owners = [];
  List<Staff> staffList = [];
  List<ServiceNode> serviceNodes = [];
  List<ServiceNodeImage> serviceNodeImages = [];
  List<StaffServicePermission> permissions = [];
  String? currentOwnerId;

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

  static Future<AppController> initialize(AppDatabase db) async {
    final controller = AppController._(db);
    await controller.refresh();
    return controller;
  }

  Future<void> refresh() async {
    business = await db.getBusiness();
    if (business != null) {
      _pendingBusinessId = business!.id;
    }
    owners = await db.getOwners();
    staffList = await db.getStaff();
    serviceNodes = await db.getServiceNodes();
    serviceNodeImages = await db.getServiceNodeImages();
    permissions = await db.getPermissions();
    notifyListeners();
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
  }) async {
    final saved = await businessService.saveBusiness(
      businessId: businessId,
      name: name,
      location: location,
      phone: phone,
      openTime: openTime,
      closeTime: closeTime,
      offDays: offDays,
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
    String? shiftStart,
    String? shiftEnd,
    required bool providesAll,
  }) async {
    final saved = await staffService.saveStaff(
      existingId: existingId,
      businessId: businessId,
      name: name,
      phone: phone,
      shiftStart: shiftStart,
      shiftEnd: shiftEnd,
      providesAll: providesAll,
    );
    await refresh();
    return saved;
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
}
