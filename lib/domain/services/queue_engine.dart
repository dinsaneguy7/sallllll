import '../../core/db/app_database.dart';
import '../../core/validation/validators.dart';
import '../models/models.dart';
import 'service_tree_service.dart';
import 'staff_service.dart';

class QueueException implements Exception {
  QueueException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Pure deterministic queue & ETA engine aligned with ARCHITECTURE.md §7.
/// Closes E-002 (name + T-XXX token), E-004 (changeService),
/// E-005 (off-days + overnight shifts), E-009 (service_date partitioning),
/// E-010 (queue position + status badge), and E-011 (first-in-line start guard).
class QueueEngine {
  QueueEngine(this._db);

  final AppDatabase _db;

  static String formatServiceDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatTokenCode(int number) =>
      'T-${number.toString().padLeft(3, '0')}';

  static String formatHHMM(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String weekdayLabel(DateTime dt) => Validators.weekDays[dt.weekday % 7];

  /// Checks whether [staff] is currently present on [now], respecting:
  /// - active flag
  /// - attendance status (`'in'` only)
  /// - business weekly off-days (E-005)
  /// - normal and overnight shifts (`shiftStart > shiftEnd`, E-005)
  static bool isStaffPresent(Staff staff, DateTime now, Business biz) {
    if (!staff.isActive) return false;
    if (staff.attendanceStatus != 'in') return false;
    if (biz.offDays.contains(weekdayLabel(now))) return false;

    final start = (staff.shiftStart == null || staff.shiftStart!.isEmpty)
        ? biz.openTime
        : staff.shiftStart!;
    final end = (staff.shiftEnd == null || staff.shiftEnd!.isEmpty)
        ? biz.closeTime
        : staff.shiftEnd!;
    final t = formatHHMM(now);

    if (start.compareTo(end) < 0) {
      return t.compareTo(start) >= 0 && t.compareTo(end) < 0;
    }
    // Overnight shift (e.g., 22:00 to 06:00)
    return t.compareTo(start) >= 0 || t.compareTo(end) < 0;
  }

  static bool isStaffEligibleForLeaf({
    required Staff staff,
    required String leafNodeId,
    required List<ServiceNode> allNodes,
    required List<StaffServicePermission> allPermissions,
  }) {
    final leafIds = StaffService.effectiveLeafIdsForStaff(
      staff: staff,
      allNodes: allNodes,
      allPermissions: allPermissions,
    );
    return leafIds.contains(leafNodeId);
  }

  static List<Staff> eligiblePresentStaffForLeaf({
    required Business? business,
    required List<Staff> staffList,
    required List<ServiceNode> allNodes,
    required List<StaffServicePermission> allPermissions,
    required String leafNodeId,
    required DateTime now,
  }) {
    if (business == null) return const [];
    return staffList
        .where(
          (s) =>
              isStaffPresent(s, now, business) &&
              isStaffEligibleForLeaf(
                staff: s,
                leafNodeId: leafNodeId,
                allNodes: allNodes,
                allPermissions: allPermissions,
              ),
        )
        .toList();
  }

  /// Computes live derived counts, busy/free staff, running-late flags,
  /// queue positions, status badges, and greedy ETAs for [now]'s `serviceDate`.
  static QueueSnapshot computeSnapshot({
    required Business? business,
    required List<Staff> staffList,
    required List<ServiceNode> nodes,
    required List<StaffServicePermission> permissions,
    required List<QueueCustomer> customers,
    required DateTime now,
  }) {
    final serviceDate = formatServiceDate(now);
    final todayCustomers = customers
        .where((c) => c.serviceDate == serviceDate)
        .toList()
      ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

    final nodesById = {for (final n in nodes) n.id: n};

    var activeCount = 0;
    var waitingCount = 0;
    var doneCount = 0;
    var leftCount = 0;

    for (final c in todayCustomers) {
      switch (c.status) {
        case QueueStatus.active:
          activeCount++;
        case QueueStatus.waiting:
          waitingCount++;
        case QueueStatus.done:
          doneCount++;
        case QueueStatus.left:
          leftCount++;
      }
    }

    final presentStaff = business == null
        ? <Staff>[]
        : staffList.where((s) => isStaffPresent(s, now, business)).toList();

    final nowMs = now.millisecondsSinceEpoch;
    final availBest = <String, int>{};
    final availWorst = <String, int>{};
    final busyStaffIds = <String>{};
    final estimates = <String, QueueEstimate>{};

    // Track active customers & running-late status
    for (final c in todayCustomers) {
      if (c.status != QueueStatus.active) continue;
      final staffId = c.assignedStaffId;
      final node = nodesById[c.serviceNodeId];
      final range = node != null ? ServiceTreeService.durationRange(node) : null;
      final bestMin = range?.bestMin ?? 1;
      final worstMin = range?.worstMin ?? bestMin;
      final started =
          c.startedAt != null ? DateTime.tryParse(c.startedAt!) : null;
      final startedMs = started?.millisecondsSinceEpoch ?? nowMs;
      final finishBestMs = startedMs + bestMin * 60000;
      final finishWorstMs = startedMs + worstMin * 60000;
      final isLate = nowMs > finishWorstMs;

      if (staffId != null) {
        busyStaffIds.add(staffId);
        availBest[staffId] = finishBestMs > nowMs ? finishBestMs : nowMs;
        availWorst[staffId] = finishWorstMs > nowMs ? finishWorstMs : nowMs;
      }

      estimates[c.id] = QueueEstimate(
        status: QueueEtaStatus.estimated,
        staffId: staffId,
        bestAt: DateTime.fromMillisecondsSinceEpoch(finishBestMs),
        worstAt: DateTime.fromMillisecondsSinceEpoch(finishWorstMs),
        queuePosition: 0,
        canStart: false,
        isRunningLate: isLate,
        statusBadge: isLate ? 'Running late' : 'Serving',
      );
    }

    // Present staff without active customer are available right now
    for (final s in presentStaff) {
      availBest.putIfAbsent(s.id, () => nowMs);
      availWorst.putIfAbsent(s.id, () => nowMs);
    }

    final waiting = todayCustomers
        .where((c) => c.status == QueueStatus.waiting)
        .toList()
      ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

    final firstWaitingByStaff = <String, String>{};
    QueueCustomer? nextCustomer;

    for (var i = 0; i < waiting.length; i++) {
      final c = waiting[i];
      final position = i + 1;

      final eligible = presentStaff.where((s) {
        final canDo = isStaffEligibleForLeaf(
          staff: s,
          leafNodeId: c.serviceNodeId,
          allNodes: nodes,
          allPermissions: permissions,
        );
        final prefOk =
            c.preferredStaffId == null || c.preferredStaffId == s.id;
        return canDo && prefOk;
      }).toList();

      if (eligible.isEmpty) {
        estimates[c.id] = QueueEstimate(
          status: QueueEtaStatus.noEligibleStaff,
          queuePosition: position,
          canStart: false,
          statusBadge: 'No eligible staff',
        );
        continue;
      }

      // Greedy assignment: earliest worst-case finish, tie-break by best-case finish.
      eligible.sort((a, b) {
        final wCmp = (availWorst[a.id] ?? nowMs)
            .compareTo(availWorst[b.id] ?? nowMs);
        if (wCmp != 0) return wCmp;
        return (availBest[a.id] ?? nowMs).compareTo(availBest[b.id] ?? nowMs);
      });

      final chosen = eligible.first;
      final startBestMs = availBest[chosen.id] ?? nowMs;
      final startWorstMs = availWorst[chosen.id] ?? nowMs;

      final node = nodesById[c.serviceNodeId];
      final range = node != null ? ServiceTreeService.durationRange(node) : null;
      final bestMin = range?.bestMin ?? 1;
      final worstMin = range?.worstMin ?? bestMin;

      firstWaitingByStaff.putIfAbsent(chosen.id, () => c.id);
      final canStart = !busyStaffIds.contains(chosen.id) &&
          firstWaitingByStaff[chosen.id] == c.id;

      if (canStart && nextCustomer == null) {
        nextCustomer = c;
      }

      estimates[c.id] = QueueEstimate(
        status: QueueEtaStatus.estimated,
        staffId: chosen.id,
        bestAt: DateTime.fromMillisecondsSinceEpoch(startBestMs),
        worstAt: DateTime.fromMillisecondsSinceEpoch(startWorstMs),
        queuePosition: position,
        canStart: canStart,
        statusBadge: canStart ? 'Ready now' : 'Waiting',
      );

      availBest[chosen.id] = startBestMs + bestMin * 60000;
      availWorst[chosen.id] = startWorstMs + worstMin * 60000;
    }

    return QueueSnapshot(
      serviceDate: serviceDate,
      todayCustomers: todayCustomers,
      estimates: estimates,
      presentStaff: presentStaff,
      busyStaffIds: busyStaffIds,
      activeCount: activeCount,
      waitingCount: waitingCount,
      doneCount: doneCount,
      leftCount: leftCount,
      nextCustomer: nextCustomer,
    );
  }

  /// Registers a walk-in customer with a required name (E-002) and daily token
  /// partitioned by local `service_date` (E-009).
  Future<QueueCustomer> registerCustomer({
    required String businessId,
    required String name,
    required String serviceNodeId,
    String? preferredStaffId,
    DateTime? now,
  }) async {
    final nameErr = Validators.requiredText(name, 'Customer name');
    if (nameErr != null) throw QueueException(nameErr);

    final activeNodes = await _db.getServiceNodes();
    final targetNode =
        activeNodes.where((n) => n.id == serviceNodeId && n.isLeaf).firstOrNull;
    if (targetNode == null) {
      throw QueueException('Please select a final bookable service item.');
    }

    if (preferredStaffId != null && preferredStaffId.isNotEmpty) {
      final staffList = await _db.getStaff();
      final perms = await _db.getPermissions();
      final pref =
          staffList.where((s) => s.id == preferredStaffId).firstOrNull;
      if (pref == null ||
          !isStaffEligibleForLeaf(
            staff: pref,
            leafNodeId: serviceNodeId,
            allNodes: activeNodes,
            allPermissions: perms,
          )) {
        throw QueueException(
          'Selected staff member cannot perform this service.',
        );
      }
    }

    final clock = now ?? DateTime.now();
    final serviceDate = formatServiceDate(clock);
    final counter = await _db.getDailyCounter(businessId, serviceDate);
    final nextToken = (counter?.lastTokenNumber ?? 0) + 1;

    await _db.saveDailyCounter(
      DailyCounter(
        businessId: businessId,
        serviceDate: serviceDate,
        lastTokenNumber: nextToken,
      ),
    );

    final iso = clock.toUtc().toIso8601String();
    final customer = QueueCustomer(
      id: 'cust_${clock.microsecondsSinceEpoch}_$nextToken',
      businessId: businessId,
      serviceDate: serviceDate,
      tokenNumber: nextToken,
      tokenCode: formatTokenCode(nextToken),
      name: name.trim(),
      serviceNodeId: serviceNodeId,
      preferredStaffId:
          (preferredStaffId == null || preferredStaffId.isEmpty)
              ? null
              : preferredStaffId,
      status: QueueStatus.waiting,
      registeredAt: iso,
      updatedAt: iso,
    );

    await _db.saveQueueCustomer(customer);
    return customer;
  }

  /// Changes a waiting customer's requested service (E-004).
  /// Clears `preferredStaffId` automatically if the preferred staff member is
  /// no longer eligible for the new leaf item.
  Future<QueueCustomer> changeService({
    required String customerId,
    required String newServiceNodeId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) {
      throw QueueException('Customer record not found.');
    }
    if (existing.status != QueueStatus.waiting) {
      throw QueueException('Only waiting customers can change their service.');
    }

    final activeNodes = await _db.getServiceNodes();
    final newLeaf = activeNodes
        .where((n) => n.id == newServiceNodeId && n.isLeaf)
        .firstOrNull;
    if (newLeaf == null) {
      throw QueueException('Please select a valid final service item.');
    }

    var clearPref = false;
    if (existing.preferredStaffId != null) {
      final staffList = await _db.getStaff();
      final perms = await _db.getPermissions();
      final pref = staffList
          .where((s) => s.id == existing.preferredStaffId)
          .firstOrNull;
      if (pref == null ||
          !isStaffEligibleForLeaf(
            staff: pref,
            leafNodeId: newServiceNodeId,
            allNodes: activeNodes,
            allPermissions: perms,
          )) {
        clearPref = true;
      }
    }

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      serviceNodeId: newServiceNodeId,
      clearPreferredStaff: clearPref,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// Starts service for a waiting customer (E-011).
  /// Enforces that:
  /// 1. customer has an estimated staff assignment
  /// 2. assigned staff has no active customer
  /// 3. customer is first in that assigned staff member's waiting line
  Future<QueueCustomer> startCustomer({
    required String customerId,
    required Business business,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) {
      throw QueueException('Customer record not found.');
    }
    if (existing.status != QueueStatus.waiting) {
      throw QueueException('Only waiting customers can be started.');
    }

    final staffList = await _db.getStaff();
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final perms = await _db.getPermissions();
    final snapshot = computeSnapshot(
      business: business,
      staffList: staffList,
      nodes: nodes,
      permissions: perms,
      customers: all,
      now: clock,
    );

    final est = snapshot.estimates[customerId];
    if (est == null ||
        est.status != QueueEtaStatus.estimated ||
        est.staffId == null) {
      throw QueueException('No eligible present staff available to start.');
    }
    if (snapshot.busyStaffIds.contains(est.staffId!)) {
      throw QueueException('Assigned staff member is currently busy.');
    }
    final firstForStaff = snapshot.firstWaitingForStaff(est.staffId!);
    if (firstForStaff?.id != customerId) {
      throw QueueException(
        'Cannot start out of order: another customer is ahead for this staff member.',
      );
    }

    final iso = clock.toUtc().toIso8601String();
    final updated = existing.copyWith(
      status: QueueStatus.active,
      assignedStaffId: est.staffId,
      startedAt: iso,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  Future<QueueCustomer> completeCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status != QueueStatus.active) {
      throw QueueException('Only an active customer can be marked Done.');
    }
    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      status: QueueStatus.done,
      completedAt: iso,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  Future<QueueCustomer> markLeft({
    required String customerId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status == QueueStatus.done ||
        existing.status == QueueStatus.left) {
      throw QueueException('Customer already finished or left.');
    }
    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      status: QueueStatus.left,
      leftAt: iso,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  Future<Staff> setStaffAttendance({
    required String staffId,
    required String status,
  }) async {
    if (status != 'in' && status != 'break' && status != 'leave') {
      throw QueueException('Invalid attendance status: $status');
    }
    final list = await _db.getStaff(includeInactive: true);
    final existing = list.where((s) => s.id == staffId).firstOrNull;
    if (existing == null) throw QueueException('Staff member not found.');
    final updated = existing.copyWith(
      attendanceStatus: status,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await _db.saveStaff(updated);
    return updated;
  }
}
