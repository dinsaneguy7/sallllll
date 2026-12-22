import 'package:flutter/material.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/models/models.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../auth/admin_login_screen.dart';
import '../kiosk/customer_kiosk_screen.dart';
import '../staff/staff_login_screen.dart';

/// Mockup-inspired Owner Dashboard (no face scan, no camera, no payment):
/// - Opens directly without PIN when the store is live
/// - Top rounded Queue List panel with live derived counts & queue rows
/// - Prominent "New Customer" shortcut + "Staff Login" button
/// - Setup Hub remains gated behind Owner PIN
/// - 2-column color-coded Staff Status grid (direct toggles locked unless Owner is logged in)
class OwnerDashboardScreen extends StatelessWidget {
  const OwnerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final business = controller.business;
    final now = DateTime.now();
    final snapshot = controller.queueSnapshot(now);
    final staffById = {for (final s in controller.staffList) s.id: s};
    final activeAndWaiting = [
      ...snapshot.activeCustomers,
      ...snapshot.waitingCustomers,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              business?.name ?? 'Owner Dashboard',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              'Live • ${snapshot.serviceDate}',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF52605A)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh ETAs',
            onPressed: controller.tickClock,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: controller.isLoggedIn ? 'Setup Hub' : 'Owner Setup (PIN)',
            onPressed: () {
              if (controller.isLoggedIn) {
                Navigator.pushNamed(context, AppRoutes.setupHub);
              } else {
                Navigator.pushNamed(context, AppRoutes.login);
              }
            },
            icon: Icon(
              controller.isLoggedIn
                  ? Icons.settings_outlined
                  : Icons.lock_outline_rounded,
            ),
          ),
          if (controller.isLoggedIn)
            IconButton(
              tooltip: 'Lock Owner Mode',
              onPressed: controller.logout,
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                // Top rounded Queue List panel (mockup-inspired)
                _QueueListPanel(
                  snapshot: snapshot,
                  activeAndWaiting: activeAndWaiting,
                  staffById: staffById,
                  controller: controller,
                ),
                const SizedBox(height: 14),
                // Prominent "New Customer" + "Staff Login" shortcuts.
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, AppRoutes.kiosk);
                        },
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text(
                          'New Customer',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, AppRoutes.staffLogin);
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.badge_outlined),
                        label: const Text(
                          'Staff Login',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                // 2-column color-coded Staff Status Grid
                Row(
                  children: [
                    const Text(
                      'Staff Status',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (!controller.isLoggedIn) ...[
                      TextButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute<bool>(
                              builder: (_) => const AdminLoginScreen(
                                returnToCaller: true,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.lock_open_rounded, size: 16),
                        label: const Text('Owner Unlock'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      '${snapshot.presentStaff.length}/${controller.staffList.length} present',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF52605A),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (controller.staffList.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No staff configured yet. Open Setup Hub to add staff.',
                        style: TextStyle(color: Color(0xFF52605A)),
                      ),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: controller.staffList.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 146,
                    ),
                    itemBuilder: (context, index) {
                      final staff = controller.staffList[index];
                      final isPresent = business != null &&
                          QueueEngine.isStaffPresent(staff, now, business);
                      final activeCust = snapshot.activeForStaff(staff.id);
                      final activeSel =
                          snapshot.activeSelectionForStaff(staff.id);
                      final activeServiceName = activeSel == null
                          ? null
                          : controller.serviceNodes
                              .where((n) => n.id == activeSel.serviceNodeId)
                              .firstOrNull
                              ?.name;
                      final activeEst = activeCust != null
                          ? snapshot.estimates[activeCust.id]
                          : null;
                      return _StaffStatusCard(
                        staff: staff,
                        isOwner: controller.isOwnerStaff(staff.id),
                        isPresent: isPresent,
                        activeCustomer: activeCust,
                        activeServiceName: activeServiceName,
                        isRunningLate: activeEst?.isRunningLate ?? false,
                        togglesUnlocked: controller.isLoggedIn,
                        onAttendanceChanged: (status) async {
                          if (!controller.isLoggedIn) {
                            if (controller.isOwnerStaff(staff.id)) {
                              Navigator.push(
                                context,
                                MaterialPageRoute<bool>(
                                  builder: (_) => const AdminLoginScreen(
                                    returnToCaller: true,
                                  ),
                                ),
                              );
                            } else {
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => StaffLoginScreen(
                                    initialStaffCode: staff.staffCode,
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                          try {
                            await controller.setStaffAttendance(
                              staffId: staff.id,
                              status: status,
                            );
                          } on QueueException catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.message)),
                              );
                            }
                          }
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueueListPanel extends StatelessWidget {
  const _QueueListPanel({
    required this.snapshot,
    required this.activeAndWaiting,
    required this.staffById,
    required this.controller,
  });

  final QueueSnapshot snapshot;
  final List<QueueCustomer> activeAndWaiting;
  final Map<String, Staff> staffById;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFDCE5E2)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0F172A),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            decoration: const BoxDecoration(
              color: Color(0xFF0F766E),
              borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.queue_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Queue List',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _CountPill(label: 'Active', count: snapshot.activeCount),
                    _CountPill(label: 'Waiting', count: snapshot.waitingCount),
                    _CountPill(label: 'Done', count: snapshot.doneCount),
                    _CountPill(label: 'Left', count: snapshot.leftCount),
                  ],
                ),
              ],
            ),
          ),
          if (activeAndWaiting.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 34),
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 36,
                    color: Color(0xFF94A39D),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No customers in the queue right now.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475550),
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              itemCount: activeAndWaiting.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final c = activeAndWaiting[index];
                final est = snapshot.estimates[c.id];
                final etaLabel =
                    est == null || est.status == QueueEtaStatus.noEligibleStaff
                        ? '—'
                        : '${QueueEngine.formatHHMM(est.bestAt!)}–${QueueEngine.formatHHMM(est.worstAt!)}';

                return _QueueRowCard(
                  customer: c,
                  estimate: est,
                  controller: controller,
                  snapshot: snapshot,
                  staffById: staffById,
                  etaLabel: etaLabel,
                  onStartService: (svcIndex, staffId) => _runAction(
                    context,
                    () => controller.startServiceSelection(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                      staffId: staffId,
                    ),
                  ),
                  onDoneService: (svcIndex) => _runAction(
                    context,
                    () => controller.completeServiceSelection(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                    ),
                  ),
                  onLeft: () => _runAction(
                    context,
                    () => controller.markCustomerLeft(customerId: c.id),
                  ),
                  onChangeService: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => CustomerKioskScreen(
                          initialCustomerIdForChange: c.id,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on QueueException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label: $count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _QueueRowCard extends StatelessWidget {
  const _QueueRowCard({
    required this.customer,
    required this.estimate,
    required this.controller,
    required this.snapshot,
    required this.staffById,
    required this.etaLabel,
    required this.onStartService,
    required this.onDoneService,
    required this.onLeft,
    required this.onChangeService,
  });

  final QueueCustomer customer;
  final QueueEstimate? estimate;
  final AppController controller;
  final QueueSnapshot snapshot;
  final Map<String, Staff> staffById;
  final String etaLabel;
  final void Function(int serviceIndex, String staffId) onStartService;
  final ValueChanged<int> onDoneService;
  final VoidCallback onLeft;
  final VoidCallback onChangeService;

  Future<void> _pickStaffAndStart(
    BuildContext context,
    int serviceIndex,
    QueueServiceSelection sel,
    String serviceName,
    List<Staff> freeEligible,
    String? defaultStaffId,
  ) async {
    if (freeEligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No eligible free staff available right now.'),
        ),
      );
      return;
    }
    if (freeEligible.length == 1) {
      onStartService(serviceIndex, freeEligible.first.id);
      return;
    }
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Start $serviceName with…'),
        children: [
          for (final s in freeEligible)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, s.id),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: Color(0xFF0F766E),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${s.name}${s.id == defaultStaffId ? ' (Preferred)' : ''}',
                      style: TextStyle(
                        fontWeight: s.id == defaultStaffId
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  const Text(
                    'Free',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF059669),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen != null) {
      onStartService(serviceIndex, chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final badgeText = estimate?.statusBadge ??
        (customer.status == QueueStatus.active ? 'Serving' : 'Waiting');
    final isLate = estimate?.isRunningLate ?? false;
    final selections = customer.effectiveServiceSelections;
    final now = DateTime.now();

    final (badgeBg, badgeFg) = switch (badgeText) {
      'Ready now' => (const Color(0xFFE6F4EE), const Color(0xFF067647)),
      'Serving' => (const Color(0xFFE6F0FB), const Color(0xFF175CD3)),
      'Between services' => (const Color(0xFFFEF3E2), const Color(0xFFB54708)),
      'Running late' => (const Color(0xFFFDECEC), const Color(0xFFB42318)),
      'No eligible staff' => (const Color(0xFFFEF3E2), const Color(0xFFB54708)),
      _ => (const Color(0xFFF2F4F3), const Color(0xFF475550)),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isLate ? const Color(0xFFFFF8F8) : const Color(0xFFF9FBFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isLate ? const Color(0xFFF5B7B1) : const Color(0xFFE2E8E5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                customer.tokenCode,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Color(0xFF0F514B),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  customer.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Per-service tracking rows (individual Start / Done / Staff display)
          for (var i = 0; i < selections.length; i++) ...[
            Builder(builder: (_) {
              final sel = selections[i];
              final selEst = (estimate != null &&
                      i < estimate!.selectionEstimates.length)
                  ? estimate!.selectionEstimates[i]
                  : null;
              final node = controller.serviceNodes
                  .where((n) => n.id == sel.serviceNodeId)
                  .firstOrNull;
              final path = ServiceTreeService.fullPath(
                controller.serviceNodes,
                sel.serviceNodeId,
              );
              final serviceName = node?.name ?? path;
              final eligiblePresent = QueueEngine.eligiblePresentStaffForLeaf(
                business: controller.business,
                staffList: controller.staffList,
                allNodes: controller.serviceNodes,
                allPermissions: controller.permissions,
                leafNodeId: sel.serviceNodeId,
                now: now,
              );
              final activeStaffId = selections
                  .where(
                    (s) =>
                        s.status == QueueStatus.active &&
                        s.assignedStaffId != null,
                  )
                  .map((s) => s.assignedStaffId!)
                  .firstOrNull;
              final freeEligible = eligiblePresent.where((s) {
                if (snapshot.busyStaffIds.contains(s.id)) return false;
                if (activeStaffId != null && s.id != activeStaffId) {
                  return false;
                }
                return true;
              }).toList();
              final defaultStaffId =
                  sel.preferredStaffId ?? selEst?.staffId;
              final displayStaffId = sel.status == QueueStatus.waiting
                  ? (selEst?.staffId ?? sel.preferredStaffId)
                  : (sel.assignedStaffId ?? customer.assignedStaffId);
              final displayStaffName = displayStaffId != null
                  ? staffById[displayStaffId]?.name
                  : null;

              final (stBg, stFg, stLabel) = switch (sel.status) {
                QueueStatus.done => (
                    const Color(0xFFE6F4EE),
                    const Color(0xFF067647),
                    'Done${displayStaffName != null ? ' • $displayStaffName' : ''}',
                  ),
                QueueStatus.active => (
                    const Color(0xFFE6F0FB),
                    const Color(0xFF175CD3),
                    'Serving${displayStaffName != null ? ' • $displayStaffName' : ''}',
                  ),
                _ => (
                    const Color(0xFFF2F4F3),
                    const Color(0xFF475550),
                    displayStaffName != null
                        ? 'Next: $displayStaffName'
                        : 'Waiting',
                  ),
              };

              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8E5)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            path,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: stBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              stLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: stFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (sel.status == QueueStatus.waiting)
                      FilledButton.tonal(
                        onPressed: freeEligible.isEmpty
                            ? null
                            : () => _pickStaffAndStart(
                                  context,
                                  i,
                                  sel,
                                  serviceName,
                                  freeEligible,
                                  defaultStaffId,
                                ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: const Text('Start'),
                      )
                    else if (sel.status == QueueStatus.active)
                      FilledButton(
                        onPressed: () => onDoneService(i),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: const Text('Done'),
                      )
                    else
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: Color(0xFF067647),
                      ),
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 2),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              if (customer.status == QueueStatus.waiting && estimate != null)
                Text(
                  '#${estimate!.queuePosition} in queue',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF33413C),
                  ),
                ),
              Text(
                '${customer.status == QueueStatus.active ? 'Est. done' : 'ETA'}: $etaLabel',
                style: const TextStyle(fontSize: 12, color: Color(0xFF52605A)),
              ),
            ],
          ),
          if (customer.status == QueueStatus.waiting) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: onChangeService,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
                TextButton(
                  onPressed: onLeft,
                  child: const Text('Left'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StaffStatusCard extends StatelessWidget {
  const _StaffStatusCard({
    required this.staff,
    required this.isOwner,
    required this.isPresent,
    required this.activeCustomer,
    this.activeServiceName,
    required this.isRunningLate,
    required this.togglesUnlocked,
    required this.onAttendanceChanged,
  });

  final Staff staff;
  final bool isOwner;
  final bool isPresent;
  final QueueCustomer? activeCustomer;
  final String? activeServiceName;
  final bool isRunningLate;
  final bool togglesUnlocked;
  final ValueChanged<String> onAttendanceChanged;

  @override
  Widget build(BuildContext context) {
    final isBusy = activeCustomer != null;

    final (bg, border, dotColor, label) = !isPresent
        ? (
            const Color(0xFFF3F4F6),
            const Color(0xFFD1D5DB),
            const Color(0xFF6B7280),
            staff.attendanceStatus == 'in'
                ? 'Off shift / Off day'
                : (staff.attendanceStatus == 'break' ? 'On Break' : 'On Leave'),
          )
        : isRunningLate
            ? (
                const Color(0xFFFEF2F2),
                const Color(0xFFFCA5A5),
                const Color(0xFFDC2626),
                'Running late',
              )
            : isBusy
                ? (
                    const Color(0xFFEFF6FF),
                    const Color(0xFF93C5FD),
                    const Color(0xFF2563EB),
                    activeServiceName != null
                        ? '${activeCustomer!.tokenCode} • $activeServiceName'
                        : 'Busy • ${activeCustomer!.tokenCode}',
                  )
                : (
                    const Color(0xFFECFDF5),
                    const Color(0xFF6EE7B7),
                    const Color(0xFF059669),
                    'Free',
                  );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${staff.name}${isOwner ? ' (Owner)' : ''}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: dotColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if ((staff.staffCode ?? '').isNotEmpty) staff.staffCode!,
              staff.usesBusinessHours
                  ? 'Store hours'
                  : '${staff.shiftStart}–${staff.shiftEnd}',
            ].join(' • '),
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF4B5563)),
            overflow: TextOverflow.ellipsis,
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!togglesUnlocked)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onAttendanceChanged(staff.attendanceStatus),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFD1D5DB)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 12.5,
                            color: Color(0xFF374151),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Login to update',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF374151),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                for (final st in const ['in', 'break', 'leave'])
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: st == 'leave' ? 0 : 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onAttendanceChanged(st),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: staff.attendanceStatus == st
                                ? dotColor
                                : Colors.white.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: staff.attendanceStatus == st
                                  ? dotColor
                                  : const Color(0xFFD1D5DB),
                            ),
                          ),
                          child: Text(
                            st == 'in'
                                ? 'In'
                                : (st == 'break' ? 'Brk' : 'Off'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: staff.attendanceStatus == st
                                  ? Colors.white
                                  : const Color(0xFF374151),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
