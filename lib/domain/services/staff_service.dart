import '../../core/db/app_database.dart';
import '../../core/security/pin_hasher.dart';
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

  /// Finds active staff members sharing the same normalized `staffCode`.
  /// Protects against offline multi-device sync collisions where two devices
  /// independently generated e.g. `S-03`.
  static Map<String, List<Staff>> findDuplicateStaffCodes(
    List<Staff> staffList, {
    bool activeOnly = true,
  }) {
    final grouped = <String, List<Staff>>{};
    for (final s in staffList) {
      if (activeOnly && !s.isActive) continue;
      final code = (s.staffCode ?? '').trim().toUpperCase();
      if (code.isEmpty) continue;
      grouped.putIfAbsent(code, () => []).add(s);
    }
    return {
      for (final entry in grouped.entries)
        if (entry.value.length > 1) entry.key: entry.value,
    };
  }

  /// Generates the next sequential Staff ID like `S-01`, `S-02`, ...
  static String nextStaffCode(List<Staff> existingStaff) {
    var maxNum = 0;
    final used = <String>{};
    final pattern = RegExp(r'^S-(\d+)$', caseSensitive: false);
    for (final s in existingStaff) {
      final code = s.staffCode;
      if (code == null) continue;
      final norm = code.trim().toUpperCase();
      if (norm.isNotEmpty) used.add(norm);
      final match = pattern.firstMatch(norm);
      if (match != null) {
        final n = int.tryParse(match.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    var next = maxNum + 1;
    while (used.contains('S-${next.toString().padLeft(2, '0')}')) {
      next++;
    }
    return 'S-${next.toString().padLeft(2, '0')}';
  }

  Future<Staff> saveStaff({
    String? existingId,
    required String businessId,
    required String name,
    required String phone,
    String? staffCode,
    String? password,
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

    final trimmedPassword = (password ?? '').trim();
    if (trimmedPassword.isNotEmpty && trimmedPassword.length < 4) {
      throw StaffException('Staff password must be at least 4 characters.');
    }

    final existingList = await _db.getStaff(includeInactive: true);
    final existing = existingId == null
        ? null
        : existingList.where((s) => s.id == existingId).firstOrNull;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final sStart = (shiftStart ?? '').trim();
    final sEnd = (shiftEnd ?? '').trim();

    final requestedCode = (staffCode ?? '').trim().toUpperCase();
    final resolvedStaffCode = requestedCode.isNotEmpty
        ? requestedCode
        : ((existing?.staffCode != null &&
                existing!.staffCode!.trim().isNotEmpty)
            ? existing.staffCode!.trim().toUpperCase()
            : nextStaffCode(existingList));

    final conflict = existingList.where((s) {
      if (!s.isActive) return false;
      if (existingId != null && s.id == existingId) return false;
      return (s.staffCode ?? '').trim().toUpperCase() == resolvedStaffCode;
    }).firstOrNull;
    if (conflict != null) {
      throw StaffException(
        'Staff ID "$resolvedStaffCode" is already assigned to ${conflict.name}. Choose a different ID.',
      );
    }

    String? passwordHash = existing?.passwordHash;
    String? passwordSalt = existing?.passwordSalt;
    if (trimmedPassword.isNotEmpty) {
      passwordSalt = PinHasher.generateSalt();
      passwordHash = PinHasher.hashPin(trimmedPassword, passwordSalt);
    }

    final staff = Staff(
      id: existingId ?? 'stf_${DateTime.now().microsecondsSinceEpoch}',
      businessId: businessId,
      name: name.trim(),
      phone: phone.trim(),
      staffCode: resolvedStaffCode,
      passwordHash: passwordHash,
      passwordSalt: passwordSalt,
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

  Future<Staff> authenticateStaff({
    required String staffCode,
    required String password,
  }) async {
    final code = staffCode.trim().toUpperCase();
    final pwd = password.trim();
    if (code.isEmpty) {
      throw StaffException('Please enter your Staff ID (e.g. S-01).');
    }
    if (pwd.isEmpty) {
      throw StaffException('Please enter your password.');
    }

    final activeStaff = await _db.getStaff();
    final matches = activeStaff
        .where((s) => (s.staffCode ?? '').trim().toUpperCase() == code)
        .toList();
    if (matches.isEmpty) {
      throw StaffException('Staff ID "$code" not found.');
    }
    if (matches.length > 1) {
      throw StaffException(
        'Duplicate Staff ID "$code" detected on this device. Ask the store owner to resolve it in Staff Setup.',
      );
    }
    final staff = matches.first;
    if (!staff.hasPassword) {
      throw StaffException(
        'No password set for $code yet. Ask the owner to set one in Staff Setup.',
      );
    }
    if (!PinHasher.verifyPin(pwd, staff.passwordSalt!, staff.passwordHash!)) {
      throw StaffException('Incorrect password for $code.');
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
          c.referencesStaff(staffId),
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
