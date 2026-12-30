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

  static List<StaffQueuePreview> staffQueuePreviewsForLeaf({
    required Business? business,
    required List<Staff> staffList,
    required List<ServiceNode> allNodes,
    required List<StaffServicePermission> allPermissions,
    required List<QueueCustomer> customers,
    required String leafNodeId,
    required DateTime now,
    String? excludeCustomerId,
  }) {
    final eligible = eligiblePresentStaffForLeaf(
      business: business,
      staffList: staffList,
      allNodes: allNodes,
      allPermissions: allPermissions,
      leafNodeId: leafNodeId,
      now: now,
    );
    if (eligible.isEmpty) return const [];

    final filtered = excludeCustomerId == null
        ? customers
        : customers.where((c) => c.id != excludeCustomerId).toList();
    final snapshot = computeSnapshot(
      business: business,
      staffList: staffList,
      nodes: allNodes,
      permissions: allPermissions,
      customers: filtered,
      now: now,
    );

    final nodesById = {for (final n in allNodes) n.id: n};
    final nowMs = now.millisecondsSinceEpoch;
    final availBest = <String, int>{};
    final availWorst = <String, int>{};
    final waitingAheadByStaff = <String, int>{};

    for (final s in snapshot.presentStaff) {
      availBest[s.id] = nowMs;
      availWorst[s.id] = nowMs;
      waitingAheadByStaff[s.id] = 0;
    }

    for (final c in snapshot.activeCustomers) {
      final sid = c.assignedStaffId;
      if (sid == null) continue;
      final est = snapshot.estimates[c.id];
      final finishBestMs = est?.bestAt?.millisecondsSinceEpoch ?? nowMs;
      final finishWorstMs = est?.worstAt?.millisecondsSinceEpoch ?? finishBestMs;
      availBest[sid] = finishBestMs > nowMs ? finishBestMs : nowMs;
      availWorst[sid] = finishWorstMs > nowMs ? finishWorstMs : nowMs;
    }

    for (final c in snapshot.waitingCustomers) {
      final est = snapshot.estimates[c.id];
      if (est == null) continue;
      final countedForCustomer = <String>{};
      if (est.selectionEstimates.isNotEmpty) {
        for (final selEst in est.selectionEstimates) {
          final sid = selEst.staffId;
          if (sid == null || selEst.status != QueueEtaStatus.estimated) continue;
          if (countedForCustomer.add(sid)) {
            waitingAheadByStaff[sid] = (waitingAheadByStaff[sid] ?? 0) + 1;
          }
          final node = nodesById[selEst.serviceNodeId];
          final range =
              node != null ? ServiceTreeService.durationRange(node) : null;
          final bestMin = range?.bestMin ?? 1;
          final worstMin = range?.worstMin ?? bestMin;
          final startB = selEst.bestAt?.millisecondsSinceEpoch ??
              availBest[sid] ??
              nowMs;
          final startW = selEst.worstAt?.millisecondsSinceEpoch ??
              availWorst[sid] ??
              nowMs;
          final endB = startB + bestMin * 60000;
          final endW = startW + worstMin * 60000;
          if (endB > (availBest[sid] ?? nowMs)) availBest[sid] = endB;
          if (endW > (availWorst[sid] ?? nowMs)) availWorst[sid] = endW;
        }
      } else if (est.staffId != null &&
          est.status == QueueEtaStatus.estimated) {
        final sid = est.staffId!;
        waitingAheadByStaff[sid] = (waitingAheadByStaff[sid] ?? 0) + 1;
      }
    }

    final previews = eligible.map((s) {
      final activeCust = snapshot.activeForStaff(s.id);
      final activeEst =
          activeCust != null ? snapshot.estimates[activeCust.id] : null;
      final isBusy = activeCust != null;
      final isLate = activeEst?.isRunningLate ?? false;
      final bestFreeMs = availBest[s.id] ?? nowMs;
      final worstFreeMs = availWorst[s.id] ?? nowMs;
      final minWaitMin = bestFreeMs <= nowMs
          ? 0
          : ((bestFreeMs - nowMs) / 60000).ceil();
      final worstWaitMin = worstFreeMs <= nowMs
          ? 0
          : ((worstFreeMs - nowMs) / 60000).ceil();
      final waitingAhead = waitingAheadByStaff[s.id] ?? 0;
      final queueNum = (isBusy ? 1 : 0) + waitingAhead + 1;

      return StaffQueuePreview(
        staff: s,
        isBusy: isBusy,
        isRunningLate: isLate,
        minWaitMin: minWaitMin,
        worstWaitMin: worstWaitMin,
        nextFreeBestAt: DateTime.fromMillisecondsSinceEpoch(bestFreeMs),
        nextFreeWorstAt: DateTime.fromMillisecondsSinceEpoch(worstFreeMs),
        projectedQueueNumber: queueNum,
        waitingAheadCount: waitingAhead,
      );
    }).toList();

    previews.sort((a, b) {
      final wCmp = a.minWaitMin.compareTo(b.minWaitMin);
      if (wCmp != 0) return wCmp;
      final qCmp = a.projectedQueueNumber.compareTo(b.projectedQueueNumber);
      if (qCmp != 0) return qCmp;
      return a.staff.name.toLowerCase().compareTo(b.staff.name.toLowerCase());
    });
    return previews;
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
    // UC-30: Carry over active/buffering tickets across midnight while
    // keeping daily token reset for waiting/done/left (E-009).
    final todayCustomers = customers
        .where(
          (c) =>
              c.serviceDate == serviceDate ||
              (c.serviceDate.compareTo(serviceDate) < 0 &&
                  (c.status == QueueStatus.active ||
                      c.status == QueueStatus.buffering)),
        )
        .toList()
      ..sort((a, b) {
        final dateCmp = a.serviceDate.compareTo(b.serviceDate);
        return dateCmp != 0 ? dateCmp : a.tokenNumber.compareTo(b.tokenNumber);
      });

    final nodesById = {for (final n in nodes) n.id: n};

    var activeCount = 0;
    var waitingCount = 0;
    var holdCount = 0;
    var doneCount = 0;
    var leftCount = 0;

    for (final c in todayCustomers) {
      switch (c.status) {
        case QueueStatus.active:
        case QueueStatus.buffering:
          activeCount++;
        case QueueStatus.waiting:
          waitingCount++;
        case QueueStatus.onHold:
          holdCount++;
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

    // Track active customers, per-service active staff & running-late status
    for (final c in todayCustomers) {
      if (c.status != QueueStatus.active) continue;
      final selections = c.effectiveServiceSelections;
      final activeSelEsts = <ServiceSelectionEstimate>[];
      int? earliestBestMs;
      int? latestWorstMs;
      var anyLate = false;
      String? primaryStaffId = c.assignedStaffId;

      for (final sel in selections) {
        final node = nodesById[sel.serviceNodeId];
        final range =
            node != null ? ServiceTreeService.durationRange(node) : null;
        final sBestMin = range?.bestMin ?? 1;
        final sWorstMin = range?.worstMin ?? sBestMin;

        if (sel.status == QueueStatus.done) {
          activeSelEsts.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.estimated,
              preferredStaffId: sel.preferredStaffId,
              staffId: sel.assignedStaffId ?? c.assignedStaffId,
            ),
          );
          continue;
        }

        if (sel.status == QueueStatus.active) {
          final staffId = sel.assignedStaffId ?? c.assignedStaffId;
          final started = sel.startedAt != null
              ? DateTime.tryParse(sel.startedAt!)
              : (c.startedAt != null ? DateTime.tryParse(c.startedAt!) : null);
          final startedMs = started?.millisecondsSinceEpoch ?? nowMs;
          final finishBestMs = startedMs + sBestMin * 60000;
          final finishWorstMs = startedMs + sWorstMin * 60000;
          if (nowMs > finishWorstMs) anyLate = true;
          if (earliestBestMs == null || finishBestMs < earliestBestMs) {
            earliestBestMs = finishBestMs;
          }
          if (latestWorstMs == null || finishWorstMs > latestWorstMs) {
            latestWorstMs = finishWorstMs;
          }
          if (staffId != null) {
            primaryStaffId ??= staffId;
            busyStaffIds.add(staffId);
            final clampedBest = finishBestMs > nowMs ? finishBestMs : nowMs;
            final clampedWorst = finishWorstMs > nowMs ? finishWorstMs : nowMs;
            if (clampedBest > (availBest[staffId] ?? nowMs)) {
              availBest[staffId] = clampedBest;
            }
            if (clampedWorst > (availWorst[staffId] ?? nowMs)) {
              availWorst[staffId] = clampedWorst;
            }
          }
          activeSelEsts.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.estimated,
              preferredStaffId: sel.preferredStaffId,
              staffId: staffId,
              bestAt: DateTime.fromMillisecondsSinceEpoch(finishBestMs),
              worstAt: DateTime.fromMillisecondsSinceEpoch(finishWorstMs),
            ),
          );
          continue;
        }

        if (sel.status == QueueStatus.buffering) {
          // Staff is FREE during buffer; track only buffer countdown for customer ETA.
          final bufMin = node?.bufferMin ?? 0;
          final bufStart = sel.bufferStartedAt != null
              ? DateTime.tryParse(sel.bufferStartedAt!)
              : null;
          final bufStartMs = bufStart?.millisecondsSinceEpoch ?? nowMs;
          final bufEndMs = bufStartMs + bufMin * 60000;
          if (earliestBestMs == null || bufEndMs < earliestBestMs) {
            earliestBestMs = bufEndMs;
          }
          if (latestWorstMs == null || bufEndMs > latestWorstMs) {
            latestWorstMs = bufEndMs;
          }
          activeSelEsts.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.estimated,
              preferredStaffId: sel.preferredStaffId,
              staffId: sel.assignedStaffId ?? c.assignedStaffId,
              bestAt: DateTime.fromMillisecondsSinceEpoch(bufEndMs),
              worstAt: DateTime.fromMillisecondsSinceEpoch(bufEndMs),
            ),
          );
          continue;
        }

        // Remaining waiting service on an active customer: project onto staff availability.
        final eligible = presentStaff.where((s) {
          final canDo = isStaffEligibleForLeaf(
            staff: s,
            leafNodeId: sel.serviceNodeId,
            allNodes: nodes,
            allPermissions: permissions,
          );
          final prefOk =
              sel.preferredStaffId == null || sel.preferredStaffId == s.id;
          return canDo && prefOk;
        }).toList();
        if (eligible.isEmpty) {
          activeSelEsts.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.noEligibleStaff,
              preferredStaffId: sel.preferredStaffId,
            ),
          );
        } else {
          eligible.sort((a, b) {
            final wCmp = (availWorst[a.id] ?? nowMs)
                .compareTo(availWorst[b.id] ?? nowMs);
            if (wCmp != 0) return wCmp;
            return (availBest[a.id] ?? nowMs)
                .compareTo(availBest[b.id] ?? nowMs);
          });
          final chosen = eligible.first;
          final startB = availBest[chosen.id] ?? nowMs;
          final startW = availWorst[chosen.id] ?? nowMs;
          final endB = startB + sBestMin * 60000;
          final endW = startW + sWorstMin * 60000;
          if (earliestBestMs == null || endB < earliestBestMs) {
            earliestBestMs = endB;
          }
          if (latestWorstMs == null || endW > latestWorstMs) {
            latestWorstMs = endW;
          }
          activeSelEsts.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.estimated,
              preferredStaffId: sel.preferredStaffId,
              staffId: chosen.id,
              bestAt: DateTime.fromMillisecondsSinceEpoch(startB),
              worstAt: DateTime.fromMillisecondsSinceEpoch(startW),
            ),
          );
        }
      }

      final hasActiveSel =
          selections.any((s) => s.status == QueueStatus.active);
      final hasBufferingSel =
          selections.any((s) => s.status == QueueStatus.buffering);
      estimates[c.id] = QueueEstimate(
        status: QueueEtaStatus.estimated,
        staffId: primaryStaffId,
        bestAt: DateTime.fromMillisecondsSinceEpoch(earliestBestMs ?? nowMs),
        worstAt: DateTime.fromMillisecondsSinceEpoch(latestWorstMs ?? nowMs),
        queuePosition: 0,
        canStart: false,
        isRunningLate: anyLate,
        selectionEstimates: activeSelEsts,
        statusBadge: anyLate
            ? 'Running late'
            : (hasActiveSel
                ? 'Serving'
                : (hasBufferingSel ? 'In buffer' : 'Between services')),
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
      final selections = c.effectiveServiceSelections;
      final selEstimates = <ServiceSelectionEstimate>[];
      var custReadyBestMs = nowMs;
      var custReadyWorstMs = nowMs;
      var hasMissingStaff = false;

      String? primaryStaffId;
      DateTime? primaryBestAt;
      DateTime? primaryWorstAt;

      for (var sIdx = 0; sIdx < selections.length; sIdx++) {
        final sel = selections[sIdx];
        final eligible = presentStaff.where((s) {
          final canDo = isStaffEligibleForLeaf(
            staff: s,
            leafNodeId: sel.serviceNodeId,
            allNodes: nodes,
            allPermissions: permissions,
          );
          final prefOk =
              sel.preferredStaffId == null || sel.preferredStaffId == s.id;
          return canDo && prefOk;
        }).toList();

        if (eligible.isEmpty) {
          hasMissingStaff = true;
          selEstimates.add(
            ServiceSelectionEstimate(
              serviceNodeId: sel.serviceNodeId,
              status: QueueEtaStatus.noEligibleStaff,
              preferredStaffId: sel.preferredStaffId,
            ),
          );
          continue;
        }

        // Greedy assignment: earliest worst-case finish, tie-break by best-case finish.
        eligible.sort((a, b) {
          final aWorst = (availWorst[a.id] ?? nowMs) > custReadyWorstMs
              ? (availWorst[a.id] ?? nowMs)
              : custReadyWorstMs;
          final bWorst = (availWorst[b.id] ?? nowMs) > custReadyWorstMs
              ? (availWorst[b.id] ?? nowMs)
              : custReadyWorstMs;
          final wCmp = aWorst.compareTo(bWorst);
          if (wCmp != 0) return wCmp;
          final aBest = (availBest[a.id] ?? nowMs) > custReadyBestMs
              ? (availBest[a.id] ?? nowMs)
              : custReadyBestMs;
          final bBest = (availBest[b.id] ?? nowMs) > custReadyBestMs
              ? (availBest[b.id] ?? nowMs)
              : custReadyBestMs;
          return aBest.compareTo(bBest);
        });

        final chosen = eligible.first;
        final staffBest = availBest[chosen.id] ?? nowMs;
        final staffWorst = availWorst[chosen.id] ?? nowMs;
        final startBestMs =
            staffBest > custReadyBestMs ? staffBest : custReadyBestMs;
        final startWorstMs =
            staffWorst > custReadyWorstMs ? staffWorst : custReadyWorstMs;

        final node = nodesById[sel.serviceNodeId];
        final range =
            node != null ? ServiceTreeService.durationRange(node) : null;
        final bestMin = range?.bestMin ?? 1;
        final worstMin = range?.worstMin ?? bestMin;

        final bestAt = DateTime.fromMillisecondsSinceEpoch(startBestMs);
        final worstAt = DateTime.fromMillisecondsSinceEpoch(startWorstMs);

        if (sIdx == 0) {
          primaryStaffId = chosen.id;
          primaryBestAt = bestAt;
          primaryWorstAt = worstAt;
        }

        selEstimates.add(
          ServiceSelectionEstimate(
            serviceNodeId: sel.serviceNodeId,
            status: QueueEtaStatus.estimated,
            preferredStaffId: sel.preferredStaffId,
            staffId: chosen.id,
            bestAt: bestAt,
            worstAt: worstAt,
          ),
        );

        firstWaitingByStaff.putIfAbsent(chosen.id, () => c.id);
        final endBestMs = startBestMs + bestMin * 60000;
        final endWorstMs = startWorstMs + worstMin * 60000;
        availBest[chosen.id] = endBestMs;
        availWorst[chosen.id] = endWorstMs;
        custReadyBestMs = endBestMs;
        custReadyWorstMs = endWorstMs;
      }

      if (primaryStaffId == null) {
        estimates[c.id] = QueueEstimate(
          status: QueueEtaStatus.noEligibleStaff,
          queuePosition: position,
          canStart: false,
          selectionEstimates: selEstimates,
          statusBadge: 'No eligible staff',
        );
        continue;
      }

      final canStart = !busyStaffIds.contains(primaryStaffId) &&
          firstWaitingByStaff[primaryStaffId] == c.id;

      if (canStart && nextCustomer == null) {
        nextCustomer = c;
      }

      estimates[c.id] = QueueEstimate(
        status: hasMissingStaff
            ? QueueEtaStatus.noEligibleStaff
            : QueueEtaStatus.estimated,
        staffId: primaryStaffId,
        bestAt: primaryBestAt,
        worstAt: primaryWorstAt,
        queuePosition: position,
        canStart: canStart,
        selectionEstimates: selEstimates,
        statusBadge: hasMissingStaff
            ? 'No eligible staff'
            : (canStart ? 'Ready now' : 'Waiting'),
      );
    }

    return QueueSnapshot(
      serviceDate: serviceDate,
      todayCustomers: todayCustomers,
      estimates: estimates,
      presentStaff: presentStaff,
      busyStaffIds: busyStaffIds,
      activeCount: activeCount,
      waitingCount: waitingCount,
      holdCount: holdCount,
      doneCount: doneCount,
      leftCount: leftCount,
      nextCustomer: nextCustomer,
    );
  }

  Future<List<QueueServiceSelection>> _validateSelections(
    List<QueueServiceSelection> selections,
  ) async {
    if (selections.isEmpty) {
      throw QueueException('Please select at least one service.');
    }
    final activeNodes = await _db.getServiceNodes();
    final staffList = await _db.getStaff();
    final perms = await _db.getPermissions();
    final normalized = <QueueServiceSelection>[];

    for (final sel in selections) {
      final targetNode = activeNodes
          .where((n) => n.id == sel.serviceNodeId && n.isLeaf)
          .firstOrNull;
      if (targetNode == null) {
        throw QueueException('Please select valid final bookable service items.');
      }
      final prefId =
          (sel.preferredStaffId == null || sel.preferredStaffId!.isEmpty)
              ? null
              : sel.preferredStaffId;
      if (prefId != null) {
        final pref = staffList.where((s) => s.id == prefId).firstOrNull;
        if (pref == null ||
            !isStaffEligibleForLeaf(
              staff: pref,
              leafNodeId: sel.serviceNodeId,
              allNodes: activeNodes,
              allPermissions: perms,
            )) {
          throw QueueException(
            'Selected staff member cannot perform ${targetNode.name}.',
          );
        }
      }
      normalized.add(
        QueueServiceSelection(
          serviceNodeId: sel.serviceNodeId,
          preferredStaffId: prefId,
        ),
      );
    }
    return normalized;
  }

  /// Default display name when a walk-in customer captures a photo instead of typing a name (`v1.9`).
  static const String defaultPhotoGuestName = 'Photo Guest';

  /// Registers a walk-in customer with a name OR tap-to-capture photo (`v1.9`),
  /// 1+ services with optional per-service preferred staff (`v1.3`), and a daily
  /// token partitioned by local `service_date` (E-009).
  Future<QueueCustomer> registerCustomer({
    required String businessId,
    required String name,
    String? photoBase64,
    String? serviceNodeId,
    String? preferredStaffId,
    List<QueueServiceSelection>? serviceSelections,
    DateTime? now,
  }) async {
    final trimmedName = name.trim();
    final cleanPhoto =
        (photoBase64 != null && photoBase64.isNotEmpty) ? photoBase64 : null;
    if (trimmedName.isEmpty && cleanPhoto == null) {
      throw QueueException('Please enter your name or take a photo.');
    }
    final resolvedName =
        trimmedName.isEmpty ? defaultPhotoGuestName : trimmedName;

    final rawSelections = (serviceSelections != null && serviceSelections.isNotEmpty)
        ? serviceSelections
        : (serviceNodeId != null && serviceNodeId.isNotEmpty
            ? [
                QueueServiceSelection(
                  serviceNodeId: serviceNodeId,
                  preferredStaffId: preferredStaffId,
                ),
              ]
            : const <QueueServiceSelection>[]);

    final validated = await _validateSelections(rawSelections);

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
      name: resolvedName,
      photoBase64: cleanPhoto,
      serviceNodeId: validated.first.serviceNodeId,
      preferredStaffId: validated.first.preferredStaffId,
      serviceSelections: validated,
      status: QueueStatus.waiting,
      registeredAt: iso,
      updatedAt: iso,
    );

    await _db.saveQueueCustomer(customer);
    return customer;
  }

  /// Updates a waiting customer's selected services, per-service preferred staff,
  /// and optionally name or photo (`v1.3`, `v1.9`).
  Future<QueueCustomer> updateCustomer({
    required String customerId,
    String? newName,
    String? photoBase64,
    bool clearPhoto = false,
    required List<QueueServiceSelection> newSelections,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) {
      throw QueueException('Customer record not found.');
    }
    if (existing.status != QueueStatus.waiting) {
      throw QueueException('Only waiting customers can edit their booking.');
    }

    final nextPhoto = clearPhoto
        ? null
        : ((photoBase64 != null && photoBase64.isNotEmpty)
            ? photoBase64
            : existing.photoBase64);
    final rawName = newName == null ? existing.name : newName.trim();
    if (rawName.isEmpty && (nextPhoto == null || nextPhoto.isEmpty)) {
      throw QueueException('Please enter your name or take a photo.');
    }
    final resolvedName = rawName.isEmpty ? defaultPhotoGuestName : rawName;

    final validated = await _validateSelections(newSelections);
    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      name: resolvedName,
      photoBase64: nextPhoto,
      clearPhoto: nextPhoto == null,
      serviceNodeId: validated.first.serviceNodeId,
      preferredStaffId: validated.first.preferredStaffId,
      clearPreferredStaff: validated.first.preferredStaffId == null,
      serviceSelections: validated,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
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

    String? keepPref = existing.preferredStaffId;
    if (keepPref != null) {
      final staffList = await _db.getStaff();
      final perms = await _db.getPermissions();
      final pref = staffList.where((s) => s.id == keepPref).firstOrNull;
      if (pref == null ||
          !isStaffEligibleForLeaf(
            staff: pref,
            leafNodeId: newServiceNodeId,
            allNodes: activeNodes,
            allPermissions: perms,
          )) {
        keepPref = null;
      }
    }

    return updateCustomer(
      customerId: customerId,
      newSelections: [
        QueueServiceSelection(
          serviceNodeId: newServiceNodeId,
          preferredStaffId: keepPref,
        ),
      ],
      now: now,
    );
  }

  /// Starts one specific service selection for a customer (`v1.5`).
  /// Enforces:
  /// - Single hands-on staff per customer (other staff blocked while a service is `active`).
  /// - Single hands-on customer per staff (staff blocked while serving another customer/service; `buffering` frees the staff).
  /// - Pre-added override reason required when `preferredStaffId` is set and differs from [staffId].
  Future<QueueCustomer> startServiceSelection({
    required String customerId,
    required int serviceIndex,
    required String staffId,
    required Business business,
    String? overrideReason,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) {
      throw QueueException('Customer record not found.');
    }
    if (existing.status == QueueStatus.done ||
        existing.status == QueueStatus.left) {
      throw QueueException('Customer already finished or left.');
    }

    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.waiting) {
      throw QueueException('This service has already been started or completed.');
    }

    final staffList = await _db.getStaff();
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final perms = await _db.getPermissions();
    final staff = staffList.where((s) => s.id == staffId).firstOrNull;
    if (staff == null || !isStaffPresent(staff, clock, business)) {
      throw QueueException('Selected staff member is not currently present.');
    }
    if (!isStaffEligibleForLeaf(
      staff: staff,
      leafNodeId: targetSel.serviceNodeId,
      allNodes: nodes,
      allPermissions: perms,
    )) {
      throw QueueException(
        'Selected staff member cannot perform this service.',
      );
    }

    // Rule B: Only the staff currently hands-on (`active`) with this customer
    // can start another service on this customer. Buffered services free the lock.
    final activeStaffIds = selections
        .where(
          (s) => s.status == QueueStatus.active && s.assignedStaffId != null,
        )
        .map((s) => s.assignedStaffId!)
        .toSet();
    if (activeStaffIds.isNotEmpty && !activeStaffIds.contains(staffId)) {
      final activeName = staffList
              .where((s) => activeStaffIds.contains(s.id))
              .map((s) => s.name)
              .firstOrNull ??
          'another staff member';
      throw QueueException(
        'Only $activeName can start another service while serving this customer.',
      );
    }

    final snapshot = computeSnapshot(
      business: business,
      staffList: staffList,
      nodes: nodes,
      permissions: perms,
      customers: all,
      now: clock,
    );
    // Rule C: A hands-on busy staff member cannot start a *different* customer
    // until their active service is completed or moved to buffer.
    // On the *same* customer, the serving staff may start additional services
    // instantly (and preferred-staff overrides still require a reason via Rule D).
    final busyWithOther = snapshot.activeCustomers
        .where(
          (c) =>
              c.id != customerId &&
              c.effectiveServiceSelections.any(
                (s) =>
                    s.status == QueueStatus.active &&
                    s.assignedStaffId == staffId,
              ),
        )
        .firstOrNull;
    if (busyWithOther != null) {
      throw QueueException(
        '${staff.name} is currently serving ${busyWithOther.tokenCode}. Finish or start its buffer first.',
      );
    }

    // Rule D: Preferred staff override requires a pre-added reason.
    final isOverride = targetSel.preferredStaffId != null &&
        targetSel.preferredStaffId != staffId;
    final trimmedReason = overrideReason?.trim();
    if (isOverride && (trimmedReason == null || trimmedReason.isEmpty)) {
      throw QueueException(
        'Please select a reason for overriding the preferred staff.',
      );
    }

    final iso = clock.toUtc().toIso8601String();
    selections[serviceIndex] = targetSel.copyWith(
      status: QueueStatus.active,
      assignedStaffId: staffId,
      startedAt: iso,
      clearBufferStartedAt: true,
      overrideReason: isOverride ? trimmedReason : null,
      overrideOriginalStaffId: isOverride ? targetSel.preferredStaffId : null,
    );

    final updated = existing.copyWith(
      status: QueueStatus.active,
      assignedStaffId: staffId,
      startedAt: existing.startedAt ?? iso,
      serviceSelections: selections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// Moves an active service with `bufferMin > 0` into passive `buffering` state (`v1.5`).
  /// Frees the staff member immediately to serve other services or customers.
  Future<QueueCustomer> startServiceBuffer({
    required String customerId,
    required int serviceIndex,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status == QueueStatus.done ||
        existing.status == QueueStatus.left) {
      throw QueueException('Customer already finished or left.');
    }

    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.active) {
      throw QueueException('Only an active service can enter buffer.');
    }

    final nodes = await _db.getServiceNodes(includeInactive: true);
    final node =
        nodes.where((n) => n.id == targetSel.serviceNodeId).firstOrNull;
    if (node == null || node.bufferMin <= 0) {
      throw QueueException('This service does not have buffer time configured.');
    }

    final iso = clock.toUtc().toIso8601String();
    selections[serviceIndex] = targetSel.copyWith(
      status: QueueStatus.buffering,
      bufferStartedAt: iso,
    );

    final nextActiveStaff = selections
        .where((s) => s.status == QueueStatus.active)
        .map((s) => s.assignedStaffId)
        .firstOrNull;

    final updated = existing.copyWith(
      status: QueueStatus.active,
      assignedStaffId: nextActiveStaff,
      clearAssignedStaff: nextActiveStaff == null,
      serviceSelections: selections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// Resumes a `buffering` service back to hands-on `active` state (`v1.5`).
  Future<QueueCustomer> resumeServiceSelection({
    required String customerId,
    required int serviceIndex,
    required Business business,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');

    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.buffering) {
      throw QueueException('Only a buffered service can be resumed.');
    }

    final staffId = targetSel.assignedStaffId ?? existing.assignedStaffId;
    if (staffId == null) {
      throw QueueException('No assigned staff found for this buffered service.');
    }

    final staffList = await _db.getStaff();
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final perms = await _db.getPermissions();
    final staff = staffList.where((s) => s.id == staffId).firstOrNull;
    if (staff == null || !isStaffPresent(staff, clock, business)) {
      throw QueueException('Assigned staff member is not currently present.');
    }

    final activeStaffIds = selections
        .where(
          (s) => s.status == QueueStatus.active && s.assignedStaffId != null,
        )
        .map((s) => s.assignedStaffId!)
        .toSet();
    if (activeStaffIds.isNotEmpty && !activeStaffIds.contains(staffId)) {
      final activeName = staffList
              .where((s) => activeStaffIds.contains(s.id))
              .map((s) => s.name)
              .firstOrNull ??
          'another staff member';
      throw QueueException(
        'Cannot resume while $activeName is actively serving this customer.',
      );
    }

    final snapshot = computeSnapshot(
      business: business,
      staffList: staffList,
      nodes: nodes,
      permissions: perms,
      customers: all,
      now: clock,
    );
    if (snapshot.busyStaffIds.contains(staffId)) {
      final busyWith = snapshot.activeForStaff(staffId);
      final targetLabel =
          busyWith != null ? busyWith.tokenCode : 'another service';
      throw QueueException(
        '${staff.name} is currently serving $targetLabel. Finish or buffer it first.',
      );
    }

    final iso = clock.toUtc().toIso8601String();
    selections[serviceIndex] = targetSel.copyWith(
      status: QueueStatus.active,
      clearBufferStartedAt: true,
    );

    final updated = existing.copyWith(
      status: QueueStatus.active,
      assignedStaffId: staffId,
      serviceSelections: selections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// Marks one specific active or buffering service selection as Done (`v1.5`).
  /// Marks the parent customer Done automatically once every service is Done.
  Future<QueueCustomer> completeServiceSelection({
    required String customerId,
    required int serviceIndex,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status == QueueStatus.done ||
        existing.status == QueueStatus.left) {
      throw QueueException('Customer already finished or left.');
    }

    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.active &&
        targetSel.status != QueueStatus.buffering) {
      throw QueueException(
        'Only an active or buffered service can be marked Done.',
      );
    }

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    selections[serviceIndex] = targetSel.copyWith(
      status: QueueStatus.done,
      completedAt: iso,
    );

    final allDone = selections.every((s) => s.status == QueueStatus.done);
    final nextActiveStaff = selections
        .where((s) => s.status == QueueStatus.active)
        .map((s) => s.assignedStaffId)
        .firstOrNull;

    final updated = existing.copyWith(
      status: allDone ? QueueStatus.done : QueueStatus.active,
      assignedStaffId: nextActiveStaff,
      clearAssignedStaff: !allDone && nextActiveStaff == null,
      completedAt: allDone ? iso : existing.completedAt,
      serviceSelections: selections,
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

    final firstWaitingIdx = existing.effectiveServiceSelections
        .indexWhere((s) => s.status == QueueStatus.waiting);
    return startServiceSelection(
      customerId: customerId,
      serviceIndex: firstWaitingIdx < 0 ? 0 : firstWaitingIdx,
      staffId: est.staffId!,
      business: business,
      now: clock,
    );
  }

  /// Pure helper: sums effective prices of selected services for [customer].
  /// When [completedOnly] is `true`, only services with status `done` are
  /// included (used at checkout so customers pay only for completed services).
  static int computeCustomerSubtotal({
    required QueueCustomer customer,
    required List<ServiceNode> allNodes,
    bool completedOnly = false,
  }) {
    var total = 0;
    for (final sel in customer.effectiveServiceSelections) {
      if (completedOnly && sel.status != QueueStatus.done) continue;
      final node =
          allNodes.where((n) => n.id == sel.serviceNodeId).firstOrNull;
      if (node == null) continue;
      total += ServiceTreeService.effectivePrice(allNodes, node) ?? 0;
    }
    return total;
  }

  /// Pure helper: computes discount / custom total breakdown for combined checkout (`v1.8`).
  /// - `none`: final = subtotal
  /// - `fixed`: final = max(0, subtotal - value)
  /// - `percent`: discount = round(subtotal * value / 100), final = subtotal - discount
  /// - `custom`: final = max(0, round(value)), discountAmount = subtotal - final
  ///   (negative discountAmount indicates a custom price above subtotal).
  static PricingBreakdown computePricingBreakdown({
    required int subtotalAmount,
    required DiscountType discountType,
    double discountValue = 0,
  }) {
    final safeSubtotal = subtotalAmount < 0 ? 0 : subtotalAmount;
    final safeVal = discountValue.isFinite && discountValue > 0
        ? discountValue
        : 0.0;

    switch (discountType) {
      case DiscountType.none:
        return PricingBreakdown(
          subtotalAmount: safeSubtotal,
          discountType: DiscountType.none,
          discountValue: 0,
          discountAmount: 0,
          finalAmount: safeSubtotal,
        );
      case DiscountType.fixed:
        final rawOff = safeVal.round();
        final discountAmount = rawOff > safeSubtotal ? safeSubtotal : rawOff;
        return PricingBreakdown(
          subtotalAmount: safeSubtotal,
          discountType: DiscountType.fixed,
          discountValue: safeVal,
          discountAmount: discountAmount,
          finalAmount: safeSubtotal - discountAmount,
        );
      case DiscountType.percent:
        final pct = safeVal > 100 ? 100.0 : safeVal;
        final rawOff = (safeSubtotal * pct / 100.0).round();
        final discountAmount = rawOff > safeSubtotal ? safeSubtotal : rawOff;
        return PricingBreakdown(
          subtotalAmount: safeSubtotal,
          discountType: DiscountType.percent,
          discountValue: pct,
          discountAmount: discountAmount,
          finalAmount: safeSubtotal - discountAmount,
        );
      case DiscountType.custom:
        final customFinal = safeVal.round();
        return PricingBreakdown(
          subtotalAmount: safeSubtotal,
          discountType: DiscountType.custom,
          discountValue: customFinal.toDouble(),
          discountAmount: safeSubtotal - customFinal,
          finalAmount: customFinal,
        );
    }
  }

  /// Records a single combined customer payment for **completed services only**.
  /// Any remaining uncompleted services are excluded (never billed or marked
  /// Done) and logged into `actionLogs`. Requires at least one completed service.
  Future<QueueCustomer> payAndCompleteCustomer({
    required String customerId,
    DiscountType discountType = DiscountType.none,
    double discountValue = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? paymentNote,
    DateTime? now,
  }) async {
    if (discountValue < 0 || !discountValue.isFinite) {
      throw QueueException('Please enter a valid non-negative amount.');
    }
    if (discountType == DiscountType.percent && discountValue > 100) {
      throw QueueException('Percentage discount cannot exceed 100%.');
    }

    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status == QueueStatus.left) {
      throw QueueException('Cannot collect payment for a customer who left.');
    }
    if (existing.status == QueueStatus.done &&
        existing.paymentStatus == PaymentStatus.paid) {
      throw QueueException('This customer has already paid.');
    }

    final allSelections = existing.effectiveServiceSelections;
    final completedSelections =
        allSelections.where((s) => s.status == QueueStatus.done).toList();
    if (completedSelections.isEmpty) {
      throw QueueException(
        'No completed services to pay for yet. Complete a service first, or mark the customer as Left.',
      );
    }
    final uncompletedSelections =
        allSelections.where((s) => s.status != QueueStatus.done).toList();

    final nodes = await _db.getServiceNodes(includeInactive: true);
    final subtotal = computeCustomerSubtotal(
      customer: existing,
      allNodes: nodes,
      completedOnly: true,
    );
    final breakdown = computePricingBreakdown(
      subtotalAmount: subtotal,
      discountType: discountType,
      discountValue: discountValue,
    );

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final nextLogs = List<String>.from(existing.actionLogs);
    if (uncompletedSelections.isNotEmpty) {
      final skippedNames = uncompletedSelections
          .map(
            (s) =>
                nodes
                    .where((n) => n.id == s.serviceNodeId)
                    .firstOrNull
                    ?.name ??
                'Service',
          )
          .join(', ');
      nextLogs.add(
        'Removed ${uncompletedSelections.length} remaining service(s) at checkout ($skippedNames)',
      );
    }

    final trimmedNote = paymentNote?.trim();
    final adjPart = switch (breakdown.discountType) {
      DiscountType.none => '',
      DiscountType.fixed => ' (Subtotal $subtotal, -${breakdown.discountAmount})',
      DiscountType.percent =>
        ' (Subtotal $subtotal, -${breakdown.discountAmount} / ${breakdown.discountValue.toStringAsFixed(breakdown.discountValue == breakdown.discountValue.roundToDouble() ? 0 : 1)}%)',
      DiscountType.custom => breakdown.discountAmount >= 0
          ? ' (Custom; Subtotal $subtotal, -${breakdown.discountAmount})'
          : ' (Custom; Subtotal $subtotal, +${breakdown.discountAmount.abs()})',
    };
    final logEntry =
        'Paid ${breakdown.finalAmount} via ${paymentMethod.label}$adjPart'
        '${trimmedNote != null && trimmedNote.isNotEmpty ? ' • $trimmedNote' : ''}';
    nextLogs.add(logEntry);

    final updated = existing.copyWith(
      serviceNodeId: completedSelections.first.serviceNodeId,
      status: QueueStatus.done,
      clearAssignedStaff: true,
      completedAt: existing.completedAt ?? iso,
      serviceSelections: completedSelections,
      paymentStatus: PaymentStatus.paid,
      subtotalAmount: breakdown.subtotalAmount,
      discountType: breakdown.discountType,
      discountValue: breakdown.discountValue,
      discountAmount: breakdown.discountAmount,
      finalAmount: breakdown.finalAmount,
      paymentMethod: paymentMethod,
      paymentNote:
          (trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null,
      paidAt: iso,
      actionLogs: nextLogs,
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
    final updatedSelections = existing.effectiveServiceSelections
        .map(
          (s) => s.status == QueueStatus.done
              ? s
              : s.copyWith(status: QueueStatus.done, completedAt: iso),
        )
        .toList();
    final updated = existing.copyWith(
      status: QueueStatus.done,
      completedAt: iso,
      serviceSelections: updatedSelections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-20: Reverts an active (`serving`) service back to `waiting`.
  /// Requires a non-empty [reason] logged into `actionLogs`.
  /// Reverts the parent customer back to `waiting` if no other service is started/done.
  Future<QueueCustomer> undoServiceStart({
    required String customerId,
    required int serviceIndex,
    required String reason,
    DateTime? now,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw QueueException('Please provide a reason to undo start.');
    }
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.active) {
      throw QueueException('Only an actively serving service can be undone.');
    }
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final serviceName = nodes
            .where((n) => n.id == targetSel.serviceNodeId)
            .firstOrNull
            ?.name ??
        'Service';

    selections[serviceIndex] = targetSel.copyWith(
      status: QueueStatus.waiting,
      clearAssignedStaff: true,
      clearStartedAt: true,
      clearBufferStartedAt: true,
      clearOverride: true,
    );

    final anyStartedOrDone = selections.any(
      (s) =>
          s.status == QueueStatus.active ||
          s.status == QueueStatus.buffering ||
          s.status == QueueStatus.done,
    );
    final nextActiveStaff = selections
        .where((s) => s.status == QueueStatus.active)
        .map((s) => s.assignedStaffId)
        .firstOrNull;

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final nextLogs = List<String>.from(existing.actionLogs)
      ..add('Undo $serviceName: $trimmedReason');
    final updated = existing.copyWith(
      status: anyStartedOrDone ? QueueStatus.active : QueueStatus.waiting,
      assignedStaffId: nextActiveStaff,
      clearAssignedStaff: nextActiveStaff == null,
      serviceSelections: selections,
      actionLogs: nextLogs,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-21: Transfers an active service mid-way to another eligible free staff member.
  /// Caller must verify Owner PIN before calling this method.
  Future<QueueCustomer> handoffService({
    required String customerId,
    required int serviceIndex,
    required String newStaffId,
    required Business business,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    final targetSel = selections[serviceIndex];
    if (targetSel.status != QueueStatus.active) {
      throw QueueException(
        'Only an actively serving service can be handed off.',
      );
    }
    if (targetSel.assignedStaffId == newStaffId) {
      throw QueueException('Select a different staff member to hand off to.');
    }

    final staffList = await _db.getStaff();
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final perms = await _db.getPermissions();
    final newStaff = staffList.where((s) => s.id == newStaffId).firstOrNull;
    if (newStaff == null || !isStaffPresent(newStaff, clock, business)) {
      throw QueueException('Target staff member is not currently present.');
    }
    final canDo = isStaffEligibleForLeaf(
      staff: newStaff,
      leafNodeId: targetSel.serviceNodeId,
      allNodes: nodes,
      allPermissions: perms,
    );
    if (!canDo) {
      throw QueueException('${newStaff.name} cannot perform this service.');
    }

    final snapshot = computeSnapshot(
      business: business,
      staffList: staffList,
      nodes: nodes,
      permissions: perms,
      customers: all,
      now: clock,
    );
    if (snapshot.busyStaffIds.contains(newStaffId)) {
      final busyWith = snapshot.activeForStaff(newStaffId);
      throw QueueException(
        '${newStaff.name} is currently serving ${busyWith?.tokenCode ?? 'another customer'}. Finish or buffer it first.',
      );
    }

    final oldStaffId = targetSel.assignedStaffId;
    final oldStaffName = oldStaffId == null
        ? 'previous staff'
        : (staffList.where((s) => s.id == oldStaffId).firstOrNull?.name ??
            'previous staff');

    selections[serviceIndex] = targetSel.copyWith(
      assignedStaffId: newStaffId,
      overrideReason: 'Handoff from $oldStaffName',
      overrideOriginalStaffId: oldStaffId,
    );

    final iso = clock.toUtc().toIso8601String();
    final updated = existing.copyWith(
      assignedStaffId: newStaffId,
      serviceSelections: selections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-24: Appends a waiting service to a waiting or active customer.
  Future<QueueCustomer> addServiceToCustomer({
    required String customerId,
    required String serviceNodeId,
    String? preferredStaffId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status != QueueStatus.waiting &&
        existing.status != QueueStatus.active) {
      throw QueueException(
        'Can only add services to waiting or active customers.',
      );
    }

    final validated = await _validateSelections([
      QueueServiceSelection(
        serviceNodeId: serviceNodeId,
        preferredStaffId: preferredStaffId,
      ),
    ]);
    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    )..add(validated.first);

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      serviceSelections: selections,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-25: Removes a waiting service from a waiting or active customer.
  /// Requires a non-empty [reason] logged into `actionLogs`.
  /// Caller must verify Owner PIN before calling this method.
  /// Blocks removing the last remaining service (use Left instead).
  /// Auto-completes the customer if all remaining services are already Done.
  Future<QueueCustomer> cancelServiceSelection({
    required String customerId,
    required int serviceIndex,
    required String reason,
    DateTime? now,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw QueueException('Please provide a reason to cancel this service.');
    }
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    final selections = List<QueueServiceSelection>.from(
      existing.effectiveServiceSelections,
    );
    if (serviceIndex < 0 || serviceIndex >= selections.length) {
      throw QueueException('Invalid service selection.');
    }
    if (selections[serviceIndex].status != QueueStatus.waiting) {
      throw QueueException('Only a waiting service can be canceled.');
    }
    if (selections.length <= 1) {
      throw QueueException(
        'Cannot cancel the only service. Mark the customer as Left instead.',
      );
    }

    final targetSel = selections[serviceIndex];
    final nodes = await _db.getServiceNodes(includeInactive: true);
    final serviceName = nodes
            .where((n) => n.id == targetSel.serviceNodeId)
            .firstOrNull
            ?.name ??
        'Service';

    selections.removeAt(serviceIndex);

    final allDone = selections.every((s) => s.status == QueueStatus.done);
    final anyActiveOrBuf = selections.any(
      (s) =>
          s.status == QueueStatus.active || s.status == QueueStatus.buffering,
    );
    final nextStatus = allDone
        ? QueueStatus.done
        : (anyActiveOrBuf || selections.any((s) => s.status == QueueStatus.done)
            ? QueueStatus.active
            : QueueStatus.waiting);
    final nextActiveStaff = selections
        .where((s) => s.status == QueueStatus.active)
        .map((s) => s.assignedStaffId)
        .firstOrNull;

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final nextLogs = List<String>.from(existing.actionLogs)
      ..add('Canceled $serviceName: $trimmedReason');
    final updated = existing.copyWith(
      serviceNodeId: selections.first.serviceNodeId,
      status: nextStatus,
      assignedStaffId: nextActiveStaff,
      clearAssignedStaff: nextActiveStaff == null,
      completedAt: allDone ? iso : existing.completedAt,
      serviceSelections: selections,
      actionLogs: nextLogs,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// Cancels all remaining (non-`done`) services for a customer who already
  /// has at least one completed service, moving them directly to `done`
  /// (unpaid / Ready to Pay) so they are billed only for completed services.
  /// Caller must verify Owner PIN before calling this method.
  Future<QueueCustomer> cancelRemainingServices({
    required String customerId,
    required String reason,
    DateTime? now,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw QueueException(
        'Please provide a reason to cancel remaining services.',
      );
    }
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    final selections = existing.effectiveServiceSelections;
    final doneSelections =
        selections.where((s) => s.status == QueueStatus.done).toList();
    final remainingSelections =
        selections.where((s) => s.status != QueueStatus.done).toList();
    if (doneSelections.isEmpty) {
      throw QueueException(
        'No completed services yet. Mark the customer as Left instead.',
      );
    }
    if (remainingSelections.isEmpty) {
      throw QueueException('There are no remaining services to cancel.');
    }

    final nodes = await _db.getServiceNodes(includeInactive: true);
    final canceledNames = remainingSelections
        .map(
          (s) =>
              nodes.where((n) => n.id == s.serviceNodeId).firstOrNull?.name ??
              'Service',
        )
        .join(', ');

    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final nextLogs = List<String>.from(existing.actionLogs)
      ..add(
        'Canceled ${remainingSelections.length} remaining service(s) ($canceledNames): $trimmedReason',
      );
    final updated = existing.copyWith(
      serviceNodeId: doneSelections.first.serviceNodeId,
      status: QueueStatus.done,
      clearAssignedStaff: true,
      completedAt: existing.completedAt ?? iso,
      serviceSelections: doneSelections,
      actionLogs: nextLogs,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-26: Moves a waiting customer to `on_hold` (skipped no-show).
  Future<QueueCustomer> holdCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status != QueueStatus.waiting) {
      throw QueueException('Only a waiting customer can be put on hold.');
    }
    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      status: QueueStatus.onHold,
      updatedAt: iso,
    );
    await _db.saveQueueCustomer(updated);
    return updated;
  }

  /// UC-26: Returns an `on_hold` customer back to `waiting`.
  Future<QueueCustomer> resumeHeldCustomer({
    required String customerId,
    DateTime? now,
  }) async {
    final all = await _db.getQueueCustomers();
    final existing = all.where((c) => c.id == customerId).firstOrNull;
    if (existing == null) throw QueueException('Customer record not found.');
    if (existing.status != QueueStatus.onHold) {
      throw QueueException('Only an on-hold customer can be resumed.');
    }
    final iso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = existing.copyWith(
      status: QueueStatus.waiting,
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
    if (existing.status == QueueStatus.active) {
      throw QueueException(
        'Cannot mark a customer as Left once service has started.',
      );
    }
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
    String source = 'staff',
    String? note,
    DateTime? now,
  }) async {
    if (status != 'in' && status != 'break' && status != 'leave') {
      throw QueueException('Invalid attendance status: $status');
    }
    final list = await _db.getStaff(includeInactive: true);
    final existing = list.where((s) => s.id == staffId).firstOrNull;
    if (existing == null) throw QueueException('Staff member not found.');
    final ts = now ?? DateTime.now();
    final iso = ts.toUtc().toIso8601String();
    final updated = existing.copyWith(
      attendanceStatus: status,
      updatedAt: iso,
    );
    await _db.saveStaff(updated);
    if (existing.attendanceStatus != status) {
      final log = AttendanceLog(
        id: 'att_${staffId}_${ts.microsecondsSinceEpoch}',
        businessId: existing.businessId,
        staffId: staffId,
        serviceDate: formatServiceDate(ts),
        status: status,
        previousStatus: existing.attendanceStatus,
        recordedAt: iso,
        source: source,
        note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
      );
      await _db.saveAttendanceLog(log);
    }
    return updated;
  }
}
