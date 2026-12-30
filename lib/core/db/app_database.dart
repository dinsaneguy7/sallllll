import '../../domain/models/models.dart';
import '../sync/sync_config.dart';

/// Storage contract aligned 1:1 with canonical schema v1.0 tables.
/// Allows swapping the underlying engine (e.g. SQLite/Drift) without touching
/// domain services or UI screens.
abstract class AppDatabase {
  Future<Business?> getBusiness();
  Future<void> saveBusiness(Business business);

  Future<List<Owner>> getOwners();
  Future<void> saveOwner(Owner owner);

  Future<List<Staff>> getStaff({bool includeInactive = false});
  Future<void> saveStaff(Staff staff);

  Future<List<ServiceNode>> getServiceNodes({bool includeInactive = false});
  Future<void> saveServiceNode(ServiceNode node);
  Future<void> saveServiceNodes(List<ServiceNode> nodes);

  Future<List<ServiceNodeImage>> getServiceNodeImages({String? serviceNodeId});
  Future<void> replaceServiceNodeImages(
    String serviceNodeId,
    List<ServiceNodeImage> images,
  );
  Future<void> removeImagesForNodes(Set<String> nodeIds);

  Future<List<StaffServicePermission>> getPermissions({String? staffId});
  Future<void> replaceStaffPermissions(
    String staffId,
    List<StaffServicePermission> permissions,
  );
  Future<void> removePermissionsForNodes(Set<String> nodeIds);

  Future<DailyCounter?> getDailyCounter(String businessId, String serviceDate);
  Future<void> saveDailyCounter(DailyCounter counter);

  Future<List<QueueCustomer>> getQueueCustomers({String? serviceDate});
  Future<void> saveQueueCustomer(QueueCustomer customer);
  Future<void> saveQueueCustomers(List<QueueCustomer> customers);

  Future<List<AttendanceLog>> getAttendanceLogs({
    String? staffId,
    String? serviceDate,
  });
  Future<void> saveAttendanceLog(AttendanceLog log);

  Future<SyncConfig> getSyncConfig();
  Future<void> saveSyncConfig(SyncConfig config);

  Future<void> clearAll();
}

/// Pure in-memory implementation used for fast unit/widget tests.
class InMemoryDatabase implements AppDatabase {
  Business? _business;
  final Map<String, Owner> _owners = {};
  final Map<String, Staff> _staff = {};
  final Map<String, ServiceNode> _nodes = {};
  final List<ServiceNodeImage> _images = [];
  final List<StaffServicePermission> _permissions = [];
  final Map<String, DailyCounter> _dailyCounters = {};
  final Map<String, QueueCustomer> _queueCustomers = {};
  final List<AttendanceLog> _attendanceLogs = [];
  SyncConfig _syncConfig = const SyncConfig();

  @override
  Future<Business?> getBusiness() async => _business;

  @override
  Future<void> saveBusiness(Business business) async {
    _business = business;
  }

  @override
  Future<List<Owner>> getOwners() async =>
      _owners.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<void> saveOwner(Owner owner) async {
    _owners[owner.id] = owner;
  }

  @override
  Future<List<Staff>> getStaff({bool includeInactive = false}) async {
    final list = _staff.values
        .where((s) => includeInactive || s.isActive)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<void> saveStaff(Staff staff) async {
    _staff[staff.id] = staff;
  }

  @override
  Future<List<ServiceNode>> getServiceNodes({bool includeInactive = false}) async {
    final list = _nodes.values
        .where((n) => includeInactive || n.isActive)
        .toList()
      ..sort((a, b) {
        final order = a.sortOrder.compareTo(b.sortOrder);
        return order != 0 ? order : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return list;
  }

  @override
  Future<void> saveServiceNode(ServiceNode node) async {
    _nodes[node.id] = node;
  }

  @override
  Future<void> saveServiceNodes(List<ServiceNode> nodes) async {
    for (final node in nodes) {
      _nodes[node.id] = node;
    }
  }

  @override
  Future<List<ServiceNodeImage>> getServiceNodeImages({
    String? serviceNodeId,
  }) async {
    final list = _images
        .where((i) => serviceNodeId == null || i.serviceNodeId == serviceNodeId)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  @override
  Future<void> replaceServiceNodeImages(
    String serviceNodeId,
    List<ServiceNodeImage> images,
  ) async {
    _images.removeWhere((i) => i.serviceNodeId == serviceNodeId);
    _images.addAll(images);
  }

  @override
  Future<void> removeImagesForNodes(Set<String> nodeIds) async {
    _images.removeWhere((i) => nodeIds.contains(i.serviceNodeId));
  }

  @override
  Future<List<StaffServicePermission>> getPermissions({String? staffId}) async {
    if (staffId == null) return List.unmodifiable(_permissions);
    return _permissions.where((p) => p.staffId == staffId).toList();
  }

  @override
  Future<void> replaceStaffPermissions(
    String staffId,
    List<StaffServicePermission> permissions,
  ) async {
    _permissions.removeWhere((p) => p.staffId == staffId);
    _permissions.addAll(permissions);
  }

  @override
  Future<void> removePermissionsForNodes(Set<String> nodeIds) async {
    _permissions.removeWhere((p) => nodeIds.contains(p.serviceNodeId));
  }

  String _counterKey(String businessId, String serviceDate) =>
      '$businessId::$serviceDate';

  @override
  Future<DailyCounter?> getDailyCounter(
    String businessId,
    String serviceDate,
  ) async {
    return _dailyCounters[_counterKey(businessId, serviceDate)];
  }

  @override
  Future<void> saveDailyCounter(DailyCounter counter) async {
    _dailyCounters[_counterKey(counter.businessId, counter.serviceDate)] =
        counter;
  }

  @override
  Future<List<QueueCustomer>> getQueueCustomers({String? serviceDate}) async {
    final list = _queueCustomers.values
        .where((c) => serviceDate == null || c.serviceDate == serviceDate)
        .toList()
      ..sort((a, b) {
        final d = a.serviceDate.compareTo(b.serviceDate);
        return d != 0 ? d : a.tokenNumber.compareTo(b.tokenNumber);
      });
    return list;
  }

  @override
  Future<void> saveQueueCustomer(QueueCustomer customer) async {
    _queueCustomers[customer.id] = customer;
  }

  @override
  Future<void> saveQueueCustomers(List<QueueCustomer> customers) async {
    for (final c in customers) {
      _queueCustomers[c.id] = c;
    }
  }

  @override
  Future<List<AttendanceLog>> getAttendanceLogs({
    String? staffId,
    String? serviceDate,
  }) async {
    final list = _attendanceLogs
        .where(
          (l) =>
              (staffId == null || l.staffId == staffId) &&
              (serviceDate == null || l.serviceDate == serviceDate),
        )
        .toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return list;
  }

  @override
  Future<void> saveAttendanceLog(AttendanceLog log) async {
    _attendanceLogs.removeWhere((l) => l.id == log.id);
    _attendanceLogs.add(log);
  }

  @override
  Future<SyncConfig> getSyncConfig() async => _syncConfig;

  @override
  Future<void> saveSyncConfig(SyncConfig config) async {
    _syncConfig = config;
  }

  @override
  Future<void> clearAll() async {
    _business = null;
    _owners.clear();
    _staff.clear();
    _nodes.clear();
    _images.clear();
    _permissions.clear();
    _dailyCounters.clear();
    _queueCustomers.clear();
    _attendanceLogs.clear();
  }
}
