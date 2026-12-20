import '../../core/db/app_database.dart';
import '../../core/validation/validators.dart';
import '../models/models.dart';
import 'service_tree_service.dart';

class StaffException implements Exception {
  StaffException(this.message);
  final String message;

  @override
  String toString() => message;
}

class StaffService {
  StaffService(this._db);

  final AppDatabase _db;

  /// Derives tri-state checkbox value for any node given selected leaf IDs.
  static TriState nodeTriState({
    required List<ServiceNode> allNodes,
    required String nodeId,
    required Set<String> selectedLeafIds,
  }) {
    final leaves = ServiceTreeService.descendantLeaves(allNodes, nodeId);
    if (leaves.isEmpty) return TriState.unchecked;
    var checkedCount = 0;
    for (final leaf in leaves) {
      if (selectedLeafIds.contains(leaf.id)) checkedCount++;
    }
    if (checkedCount == 0) return TriState.unchecked;
    if (checkedCount == leaves.length) return TriState.checked;
    return TriState.mixed;
  }

  /// Returns eligible active leaf IDs for a staff member.
  static Set<String> effectiveLeafIdsForStaff({
    required Staff staff,
    required List<ServiceNode> allNodes,
    required List<StaffServicePermission> allPermissions,
  }) {
    final activeLeafIds = ServiceTreeService.allLeaves(allNodes)
        .map((l) => l.id)
        .toSet();
    if (staff.providesAll) return activeLeafIds;
    return allPermissions
        .where(
          (p) => p.staffId == staff.id && activeLeafIds.contains(p.serviceNodeId),
        )
        .map((p) => p.serviceNodeId)
        .toSet();
  }

  Future<Staff> saveStaff({
    String? existingId,
    required String businessId,
    required String name,
    required String phone,
    String? shiftStart,
    String? shiftEnd,
    required bool providesAll,
  }) async {
    final nameErr = Validators.requiredText(name, 'Staff name');
    if (nameErr != null) throw StaffException(nameErr);

    final phoneErr = Validators.phone10(phone, label: 'Mobile number');
    if (phoneErr != null) throw StaffException(phoneErr);

    final shiftErr = Validators.staffShift(shiftStart, shiftEnd);
    if (shiftErr != null) throw StaffException(shiftErr);

    final existingList = await _db.getStaff(includeInactive: true);
    final existing = existingId == null
        ? null
        : existingList.where((s) => s.id == existingId).firstOrNull;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final sStart = (shiftStart ?? '').trim();
    final sEnd = (shiftEnd ?? '').trim();

    final staff = Staff(
      id: existingId ?? 'stf_${DateTime.now().microsecondsSinceEpoch}',
      businessId: businessId,
      name: name.trim(),
      phone: phone.trim(),
      shiftStart: sStart.isEmpty ? null : sStart,
      shiftEnd: sEnd.isEmpty ? null : sEnd,
      providesAll: providesAll,
      attendanceStatus: existing?.attendanceStatus ?? 'in',
      isActive: true,
      createdAt: existing?.createdAt ?? nowIso,
      updatedAt: nowIso,
    );

    await _db.saveStaff(staff);
    if (providesAll) {
      await _db.replaceStaffPermissions(staff.id, const []);
    }
    return staff;
  }

  /// Strictly persists `(staff_id, leaf_node_id)` pairs only.
  /// Any branch/inactive ID passed in [selectedNodeIds] is ignored/filtered.
  Future<void> saveLeafPermissions({
    required String staffId,
    required Set<String> selectedNodeIds,
  }) async {
    final activeNodes = await _db.getServiceNodes();
    final validLeafIds = ServiceTreeService.allLeaves(activeNodes)
        .map((n) => n.id)
        .toSet();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final rows = selectedNodeIds
        .where(validLeafIds.contains)
        .map(
          (leafId) => StaffServicePermission(
            staffId: staffId,
            serviceNodeId: leafId,
            createdAt: nowIso,
          ),
        )
        .toList();

    await _db.replaceStaffPermissions(staffId, rows);
  }

  Future<void> deactivateStaff(String staffId) async {
    final list = await _db.getStaff(includeInactive: true);
    final target = list.where((s) => s.id == staffId).firstOrNull;
    if (target == null) return;

    // E-007b: block deactivating staff referenced by waiting/active queue rows.
    final queue = await _db.getQueueCustomers();
    final inUse = queue.any(
      (c) =>
          (c.status == QueueStatus.waiting || c.status == QueueStatus.active) &&
          (c.assignedStaffId == staffId || c.preferredStaffId == staffId),
    );
    if (inUse) {
      throw StaffException(
        'Cannot remove staff while assigned to or preferred by an active or waiting customer.',
      );
    }

    await _db.saveStaff(
      target.copyWith(
        isActive: false,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    await _db.replaceStaffPermissions(staffId, const []);
  }
}
