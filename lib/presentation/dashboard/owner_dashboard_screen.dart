import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/models/models.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../auth/admin_login_screen.dart';
import '../kiosk/customer_kiosk_screen.dart';
import '../staff/staff_login_screen.dart';
import '../widgets/customer_avatar.dart';

/// Mockup-inspired Owner Dashboard (offline-first, no face recognition):
/// - Opens directly without PIN when the store is live
/// - Top rounded Queue List panel with live derived counts & queue rows
/// - Prominent "New Customer" shortcut + "Staff Login" button
/// - Setup Hub remains gated behind Owner PIN
/// - 2-column color-coded Staff Status grid (direct toggles locked unless Owner is logged in)
class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  Timer? _clockTimer;
  AppController? _controller;
  int _mobileTab = 0; // 0 = Queue, 1 = Staff Status
  final Set<String> _collapsedCustomerIds = {};

  void _toggleCustomerCollapsed(String customerId) {
    setState(() {
      if (!_collapsedCustomerIds.add(customerId)) {
        _collapsedCustomerIds.remove(customerId);
      }
    });
  }

  void _toggleAllCustomersCollapsed(List<QueueCustomer> customers) {
    setState(() {
      final allCollapsed = customers.isNotEmpty &&
          customers.every((c) => _collapsedCustomerIds.contains(c.id));
      if (allCollapsed) {
        _collapsedCustomerIds.clear();
      } else {
        for (final c in customers) {
          _collapsedCustomerIds.add(c.id);
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Live auto-refresh every 15s so buffer countdowns & "Buffer ready" alert update automatically.
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        _controller?.tickClock();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = AppScope.read(context);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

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
            tooltip: controller.isLoggedIn
                ? 'Admin Analytics & Revenue'
                : 'Analytics (Owner PIN)',
            onPressed: () {
              if (controller.isLoggedIn) {
                Navigator.pushNamed(context, AppRoutes.analytics);
              } else {
                final navigator = Navigator.of(context);
                navigator.pushNamed(AppRoutes.login).then((_) {
                  if (mounted && controller.isLoggedIn) {
                    navigator.pushNamed(AppRoutes.analytics);
                  }
                });
              }
            },
            icon: const Icon(Icons.bar_chart_rounded),
          ),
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            final actionBar = _buildActionBar(context);

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                        child: actionBar,
                      ),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 2, 10, 24),
                                children: [
                                  _QueueListPanel(
                                    snapshot: snapshot,
                                    activeAndWaiting: activeAndWaiting,
                                    staffById: staffById,
                                    controller: controller,
                                    collapsedCustomerIds: _collapsedCustomerIds,
                                    onToggleCustomerCollapsed:
                                        _toggleCustomerCollapsed,
                                    onToggleAllCustomersCollapsed: () =>
                                        _toggleAllCustomersCollapsed(
                                      activeAndWaiting,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(6, 2, 16, 24),
                                children: [
                                  _buildStaffSection(
                                    context: context,
                                    controller: controller,
                                    business: business,
                                    snapshot: snapshot,
                                    now: now,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Narrow / mobile layout: pinned action bar + compact always-visible
            // staff strip + quick Queue / Staff tab switcher so staff are never
            // buried beneath long customer cards.
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: actionBar,
                    ),
                    if (controller.staffList.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _buildStaffCompactStrip(
                          controller: controller,
                          business: business,
                          snapshot: snapshot,
                          now: now,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text(
                              'Queue (${activeAndWaiting.length})',
                            ),
                            selected: _mobileTab == 0,
                            onSelected: (_) => setState(() => _mobileTab = 0),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text(
                              'Staff (${snapshot.presentStaff.length}/${controller.staffList.length})',
                            ),
                            selected: _mobileTab == 1,
                            onSelected: (_) => setState(() => _mobileTab = 1),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                        children: [
                          if (_mobileTab == 0)
                            _QueueListPanel(
                              snapshot: snapshot,
                              activeAndWaiting: activeAndWaiting,
                              staffById: staffById,
                              controller: controller,
                              collapsedCustomerIds: _collapsedCustomerIds,
                              onToggleCustomerCollapsed:
                                  _toggleCustomerCollapsed,
                              onToggleAllCustomersCollapsed: () =>
                                  _toggleAllCustomersCollapsed(
                                activeAndWaiting,
                              ),
                            )
                          else
                            _buildStaffSection(
                              context: context,
                              controller: controller,
                              business: business,
                              snapshot: snapshot,
                              now: now,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActionBar(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.kiosk);
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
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
              padding: const EdgeInsets.symmetric(vertical: 14),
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
    );
  }

  Widget _buildStaffCompactStrip({
    required AppController controller,
    required Business? business,
    required QueueSnapshot snapshot,
    required DateTime now,
  }) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: controller.staffList.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final staff = controller.staffList[index];
          final isPresent = business != null &&
              QueueEngine.isStaffPresent(staff, now, business);
          final activeCust = snapshot.activeForStaff(staff.id);
          final isBusy = activeCust != null;
          final dotColor = !isPresent
              ? const Color(0xFF94A39D)
              : (isBusy ? const Color(0xFF2563EB) : const Color(0xFF059669));
          final statusText = !isPresent
              ? (staff.attendanceStatus == 'break' ? 'Break' : 'Away')
              : (isBusy ? activeCust.tokenCode : 'Free');
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _mobileTab = 1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFDCE5E2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${staff.name} • $statusText',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStaffSection({
    required BuildContext context,
    required AppController controller,
    required Business? business,
    required QueueSnapshot snapshot,
    required DateTime now,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            ] else ...[
              TextButton.icon(
                onPressed: () =>
                    _showOverrideReasonsDialog(context, controller),
                icon: const Icon(Icons.rule_rounded, size: 16),
                label: const Text('Reasons'),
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
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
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
              final activeSel = snapshot.activeSelectionForStaff(staff.id);
              final activeServiceName = activeSel == null
                  ? null
                  : controller.serviceNodes
                      .where((n) => n.id == activeSel.serviceNodeId)
                      .firstOrNull
                      ?.name;
              final activeEst =
                  activeCust != null ? snapshot.estimates[activeCust.id] : null;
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
    );
  }
}

class _QueueListPanel extends StatelessWidget {
  const _QueueListPanel({
    required this.snapshot,
    required this.activeAndWaiting,
    required this.staffById,
    required this.controller,
    required this.collapsedCustomerIds,
    required this.onToggleCustomerCollapsed,
    required this.onToggleAllCustomersCollapsed,
  });

  final QueueSnapshot snapshot;
  final List<QueueCustomer> activeAndWaiting;
  final Map<String, Staff> staffById;
  final AppController controller;
  final Set<String> collapsedCustomerIds;
  final ValueChanged<String> onToggleCustomerCollapsed;
  final VoidCallback onToggleAllCustomersCollapsed;

  @override
  Widget build(BuildContext context) {
    final allCollapsed = activeAndWaiting.isNotEmpty &&
        activeAndWaiting.every((c) => collapsedCustomerIds.contains(c.id));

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
                Row(
                  children: [
                    const Icon(
                      Icons.queue_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Queue List',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (activeAndWaiting.isNotEmpty)
                      TextButton.icon(
                        onPressed: onToggleAllCustomersCollapsed,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        icon: Icon(
                          allCollapsed
                              ? Icons.unfold_more_rounded
                              : Icons.unfold_less_rounded,
                          size: 18,
                        ),
                        label: Text(
                          allCollapsed ? 'Expand all' : 'Minimize all',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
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
                    if (snapshot.holdCount > 0)
                      _CountPill(label: 'Hold', count: snapshot.holdCount),
                    if (snapshot.unpaidDoneCustomers.isNotEmpty)
                      _CountPill(
                        label: 'Unpaid',
                        count: snapshot.unpaidDoneCustomers.length,
                      ),
                    _CountPill(label: 'Done', count: snapshot.doneCount),
                    _CountPill(label: 'Left', count: snapshot.leftCount),
                  ],
                ),
              ],
            ),
          ),
          // v1.5: Prominent live alert banner when any buffered service hits 0m left.
          Builder(
            builder: (context) {
              final nowMs = DateTime.now().millisecondsSinceEpoch;
              final readyAlerts = <String>[];
              for (final c in snapshot.activeCustomers) {
                for (final sel in c.effectiveServiceSelections) {
                  if (sel.status != QueueStatus.buffering) continue;
                  final node = controller.serviceNodes
                      .where((n) => n.id == sel.serviceNodeId)
                      .firstOrNull;
                  if (node == null || node.bufferMin <= 0) continue;
                  final bStart = sel.bufferStartedAt != null
                      ? DateTime.tryParse(sel.bufferStartedAt!)
                      : null;
                  if (bStart == null) continue;
                  final endMs =
                      bStart.millisecondsSinceEpoch + node.bufferMin * 60000;
                  if (endMs <= nowMs) {
                    readyAlerts.add(
                      '${c.tokenCode} ${c.name} — ${node.name}',
                    );
                  }
                }
              }
              if (readyAlerts.isEmpty) return const SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3E2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: Color(0xFFB54708),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Buffer ready: ${readyAlerts.join(' • ')}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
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
                  isCollapsed: collapsedCustomerIds.contains(c.id),
                  onToggleCollapsed: () => onToggleCustomerCollapsed(c.id),
                  onStartService: (svcIndex, staffId, overrideReason) =>
                      _runAction(
                    context,
                    () => controller.startServiceSelection(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                      staffId: staffId,
                      overrideReason: overrideReason,
                    ),
                  ),
                  onBufferService: (svcIndex) => _runAction(
                    context,
                    () => controller.startServiceBuffer(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                    ),
                  ),
                  onResumeService: (svcIndex) => _runAction(
                    context,
                    () => controller.resumeServiceSelection(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                    ),
                  ),
                  onDoneService: (svcIndex) async {
                    try {
                      final updated = await controller.completeServiceSelection(
                        customerId: c.id,
                        serviceIndex: svcIndex,
                      );
                      if (context.mounted &&
                          updated.status == QueueStatus.done &&
                          updated.paymentStatus == PaymentStatus.unpaid) {
                        await _openPayAndCompleteDialog(
                          context,
                          controller: controller,
                          customer: updated,
                          staffById: staffById,
                        );
                      }
                    } on QueueException catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.message)),
                        );
                      }
                    }
                  },
                  onPayAndComplete: () => _openPayAndCompleteDialog(
                    context,
                    controller: controller,
                    customer: c,
                    staffById: staffById,
                  ),
                  onUndoService: (svcIndex, reason) => _runAction(
                    context,
                    () => controller.undoServiceStart(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                      reason: reason,
                    ),
                  ),
                  onHandoffService: (svcIndex, newStaffId, ownerPin) =>
                      _runAction(
                    context,
                    () => controller.handoffServiceWithPin(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                      newStaffId: newStaffId,
                      ownerPin: ownerPin,
                    ),
                  ),
                  onAddService: (serviceNodeId, preferredStaffId) => _runAction(
                    context,
                    () => controller.addServiceToCustomer(
                      customerId: c.id,
                      serviceNodeId: serviceNodeId,
                      preferredStaffId: preferredStaffId,
                    ),
                  ),
                  onCancelService: (svcIndex, reason, ownerPin) => _runAction(
                    context,
                    () => controller.cancelServiceSelectionWithPin(
                      customerId: c.id,
                      serviceIndex: svcIndex,
                      reason: reason,
                      ownerPin: ownerPin,
                    ),
                  ),
                  onCancelRemaining: (reason, ownerPin) => _runAction(
                    context,
                    () => controller.cancelRemainingServicesWithPin(
                      customerId: c.id,
                      reason: reason,
                      ownerPin: ownerPin,
                    ),
                  ),
                  onHold: () => _runAction(
                    context,
                    () => controller.holdCustomer(customerId: c.id),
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
          if (snapshot.unpaidDoneCustomers.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text(
                'Ready to Pay (Combined Services)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F766E),
                ),
              ),
            ),
            for (final uc in snapshot.unpaidDoneCustomers)
              Builder(builder: (_) {
                final subtotal = QueueEngine.computeCustomerSubtotal(
                  customer: uc,
                  allNodes: controller.serviceNodes,
                  completedOnly: true,
                );
                final svcCount = uc.effectiveServiceSelections.length;
                return Container(
                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDFA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF99F6E4)),
                  ),
                  child: Row(
                    children: [
                      if (uc.hasPhoto) ...[
                        CustomerAvatar(
                          photoBase64: uc.photoBase64,
                          size: 32,
                          label: '${uc.tokenCode} • ${uc.name}',
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        uc.tokenCode,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F514B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              uc.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$svcCount service${svcCount == 1 ? '' : 's'} • Subtotal $subtotal',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF475550),
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _openPayAndCompleteDialog(
                          context,
                          controller: controller,
                          customer: uc,
                          staffById: staffById,
                        ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('Pay Now'),
                      ),
                    ],
                  ),
                );
              }),
          ],
          if (snapshot.onHoldCustomers.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text(
                'On Hold',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6D28D9),
                ),
              ),
            ),
            for (final hc in snapshot.onHoldCustomers)
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFDDD6FE)),
                ),
                child: Row(
                  children: [
                    if (hc.hasPhoto) ...[
                      CustomerAvatar(
                        photoBase64: hc.photoBase64,
                        size: 30,
                        label: '${hc.tokenCode} • ${hc.name}',
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      hc.tokenCode,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF5B21B6),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hc.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () => _runAction(
                        context,
                        () => controller.resumeHeldCustomer(customerId: hc.id),
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Resume'),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: () => _runAction(
                        context,
                        () => controller.markCustomerLeft(customerId: hc.id),
                      ),
                      child: const Text('Left'),
                    ),
                  ],
                ),
              ),
          ],
          if (snapshot.paidTodayCustomers.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: Color(0xFFF9FBFA),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(23)),
                border: Border(
                  top: BorderSide(color: Color(0xFFE2E8E5)),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    size: 16,
                    color: Color(0xFF067647),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Paid today: ${snapshot.paidTodayCustomers.length}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF33413C),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Collected: ${snapshot.paidTodayTotal}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF067647),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openPayAndCompleteDialog(
    BuildContext context, {
    required AppController controller,
    required QueueCustomer customer,
    required Map<String, Staff> staffById,
  }) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _PayAndCompleteDialog(
        controller: controller,
        customer: customer,
        staffById: staffById,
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

class _CollapsibleServiceList extends StatefulWidget {
  const _CollapsibleServiceList({
    required this.rows,
    required this.alwaysVisibleIndices,
  });

  final List<Widget> rows;
  final Set<int> alwaysVisibleIndices;

  @override
  State<_CollapsibleServiceList> createState() =>
      _CollapsibleServiceListState();
}

class _CollapsibleServiceListState extends State<_CollapsibleServiceList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final total = widget.rows.length;
    final hiddenCount = total - widget.alwaysVisibleIndices.length;
    final showToggle = hiddenCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < total; i++)
          if (_expanded || widget.alwaysVisibleIndices.contains(i))
            widget.rows[i],
        if (showToggle)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              ),
              icon: Icon(
                _expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
              ),
              label: Text(
                _expanded
                    ? 'Show fewer services'
                    : 'Show all $total services (+$hiddenCount more)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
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
    required this.isCollapsed,
    required this.onToggleCollapsed,
    required this.onStartService,
    required this.onBufferService,
    required this.onResumeService,
    required this.onDoneService,
    required this.onPayAndComplete,
    required this.onUndoService,
    required this.onHandoffService,
    required this.onAddService,
    required this.onCancelService,
    required this.onCancelRemaining,
    required this.onHold,
    required this.onLeft,
    required this.onChangeService,
  });

  final QueueCustomer customer;
  final QueueEstimate? estimate;
  final AppController controller;
  final QueueSnapshot snapshot;
  final Map<String, Staff> staffById;
  final String etaLabel;
  final bool isCollapsed;
  final VoidCallback onToggleCollapsed;
  final void Function(int serviceIndex, String staffId, String? overrideReason)
      onStartService;
  final ValueChanged<int> onBufferService;
  final ValueChanged<int> onResumeService;
  final ValueChanged<int> onDoneService;
  final VoidCallback onPayAndComplete;
  final void Function(int serviceIndex, String reason) onUndoService;
  final void Function(int serviceIndex, String newStaffId, String ownerPin)
      onHandoffService;
  final void Function(String serviceNodeId, String? preferredStaffId)
      onAddService;
  final void Function(int serviceIndex, String reason, String ownerPin)
      onCancelService;
  final void Function(String reason, String ownerPin) onCancelRemaining;
  final VoidCallback onHold;
  final VoidCallback onLeft;
  final VoidCallback onChangeService;

  Future<String?> _pickOverrideReason(
    BuildContext context, {
    required String preferredStaffName,
    required String chosenStaffName,
  }) async {
    final reasons = controller.business?.effectiveOverrideReasons ??
        Business.defaultOverrideReasons;
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Reason for switching staff'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Text(
              'Customer preferred $preferredStaffName, starting with $chosenStaffName. Choose a reason:',
              style: const TextStyle(fontSize: 13, color: Color(0xFF475550)),
            ),
          ),
          for (final r in reasons)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: Color(0xFF0F766E),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 16, 0),
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickStaffAndStart(
    BuildContext context,
    int serviceIndex,
    QueueServiceSelection sel,
    String serviceName,
    List<Staff> candidateStaff,
    String? activeStaffId,
  ) async {
    if (candidateStaff.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No eligible present staff available right now.'),
        ),
      );
      return;
    }

    final defaultStaffId = sel.preferredStaffId;
    final activeStaffName =
        activeStaffId != null ? staffById[activeStaffId]?.name : null;

    String? chosen;
    final freeCandidates = candidateStaff
        .where(
          (s) => s.id == activeStaffId || !snapshot.busyStaffIds.contains(s.id),
        )
        .toList();

    if (candidateStaff.length == 1 && freeCandidates.length == 1) {
      chosen = freeCandidates.first.id;
    } else {
      chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Start $serviceName with…'),
          children: [
            if (activeStaffName != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Locked to $activeStaffName while serving this customer.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFB54708),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            for (final s in candidateStaff)
              Builder(builder: (_) {
                final isSameCust = s.id == activeStaffId;
                final isBusy =
                    !isSameCust && snapshot.busyStaffIds.contains(s.id);
                final busyCust =
                    isBusy ? snapshot.activeForStaff(s.id) : null;
                final isPref = s.id == defaultStaffId;
                return SimpleDialogOption(
                  onPressed: isBusy ? null : () => Navigator.pop(ctx, s.id),
                  child: Opacity(
                    opacity: isBusy ? 0.55 : 1.0,
                    child: Row(
                      children: [
                        Icon(
                          isBusy
                              ? Icons.hourglass_top_rounded
                              : Icons.person_outline_rounded,
                          size: 18,
                          color: isBusy
                              ? const Color(0xFFB42318)
                              : const Color(0xFF0F766E),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s.name}${isPref ? ' (Preferred)' : ''}',
                                style: TextStyle(
                                  fontWeight: isPref
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              if (isBusy)
                                Text(
                                  busyCust != null
                                      ? 'Serving ${busyCust.tokenCode} • Finish or buffer first'
                                      : 'Busy with another service',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFB42318),
                                  ),
                                )
                              else if (isSameCust)
                                const Text(
                                  'Already serving this customer',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF0F766E),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          isBusy
                              ? 'Busy'
                              : (isSameCust ? 'Serving' : 'Free'),
                          style: TextStyle(
                            fontSize: 12,
                            color: isBusy
                                ? const Color(0xFFB42318)
                                : const Color(0xFF059669),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      );
    }

    if (chosen == null || !context.mounted) return;

    String? overrideReason;
    if (sel.preferredStaffId != null && sel.preferredStaffId != chosen) {
      final prefName =
          staffById[sel.preferredStaffId!]?.name ?? 'preferred staff';
      final chosenName = staffById[chosen]?.name ?? 'selected staff';
      overrideReason = await _pickOverrideReason(
        context,
        preferredStaffName: prefName,
        chosenStaffName: chosenName,
      );
      if (overrideReason == null || !context.mounted) return;
    }

    onStartService(serviceIndex, chosen, overrideReason);
  }

  Future<void> _showHandoffDialog(
    BuildContext context, {
    required int serviceIndex,
    required QueueServiceSelection sel,
    required String serviceName,
    required List<Staff> candidateStaff,
  }) async {
    final targets = candidateStaff
        .where(
          (s) =>
              s.id != sel.assignedStaffId &&
              !snapshot.busyStaffIds.contains(s.id),
        )
        .toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No other free eligible staff available for handoff.'),
        ),
      );
      return;
    }
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _HandoffDialog(
        serviceName: serviceName,
        targets: targets,
      ),
    );
    if (result != null && context.mounted) {
      onHandoffService(serviceIndex, result.$1, result.$2);
    }
  }

  Future<void> _showUndoDialog(
    BuildContext context, {
    required int serviceIndex,
    required String serviceName,
  }) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _UndoStartDialog(serviceName: serviceName),
    );
    if (reason != null && reason.isNotEmpty && context.mounted) {
      onUndoService(serviceIndex, reason);
    }
  }

  Future<void> _showCancelServiceDialog(
    BuildContext context, {
    required int serviceIndex,
    required String serviceName,
  }) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _CancelServiceDialog(serviceName: serviceName),
    );
    if (result != null && context.mounted) {
      onCancelService(serviceIndex, result.$1, result.$2);
    }
  }

  Future<void> _showCancelRemainingDialog(BuildContext context) async {
    final remainingNames = customer.effectiveServiceSelections
        .where((s) => s.status != QueueStatus.done)
        .map(
          (s) =>
              controller.serviceNodes
                  .where((n) => n.id == s.serviceNodeId)
                  .firstOrNull
                  ?.name ??
              'Service',
        )
        .toList();
    if (remainingNames.isEmpty) return;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _CancelRemainingDialog(remainingNames: remainingNames),
    );
    if (result != null && context.mounted) {
      onCancelRemaining(result.$1, result.$2);
    }
  }

  Future<void> _showAddServiceDialog(BuildContext context) async {
    final leaves = controller.serviceNodes
        .where((n) => n.isActive && !n.hasChildren)
        .toList();
    if (leaves.isEmpty) return;
    var chosenNodeId = leaves.first.id;
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('Add service to ${customer.tokenCode}'),
          content: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: chosenNodeId,
            decoration: const InputDecoration(
              labelText: 'Service',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final n in leaves)
                DropdownMenuItem(
                  value: n.id,
                  child: Text(
                    ServiceTreeService.fullPath(
                      controller.serviceNodes,
                      n.id,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) setDlgState(() => chosenNodeId = v);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, chosenNodeId),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (chosen != null && context.mounted) {
      onAddService(chosen, null);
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
      'In buffer' => (const Color(0xFFEDE9FE), const Color(0xFF6D28D9)),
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
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onToggleCollapsed,
            child: Row(
              children: [
                if (customer.hasPhoto) ...[
                  CustomerAvatar(
                    photoBase64: customer.photoBase64,
                    size: 34,
                    label: '${customer.tokenCode} • ${customer.name}',
                  ),
                  const SizedBox(width: 8),
                ],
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                const SizedBox(width: 4),
                Icon(
                  isCollapsed
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: const Color(0xFF52605A),
                ),
              ],
            ),
          ),
          if (isCollapsed) ...[
            const SizedBox(height: 4),
            Text(
              () {
                final doneCount = selections
                    .where((s) => s.status == QueueStatus.done)
                    .length;
                final activeCount = selections
                    .where((s) => s.status == QueueStatus.active)
                    .length;
                final parts = <String>[
                  '${selections.length} ${selections.length == 1 ? 'service' : 'services'}',
                  if (activeCount > 0) '$activeCount serving',
                  if (doneCount > 0) '$doneCount done',
                  if (customer.status == QueueStatus.waiting && estimate != null)
                    '#${estimate!.queuePosition} in queue',
                  'ETA: $etaLabel',
                ];
                return parts.join(' • ');
              }(),
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF52605A),
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ] else ...[
          const SizedBox(height: 6),
          // Per-service tracking rows (collapsible when > 3 services)
          _CollapsibleServiceList(
            rows: [
              for (var i = 0; i < selections.length; i++)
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
              // Rule B: if a service is actively hands-on on this customer,
              // only that serving staff appears in the picker.
              // Otherwise (waiting / between services / in buffer), show all eligible present staff.
              final candidateStaff = activeStaffId != null
                  ? eligiblePresent
                      .where((s) => s.id == activeStaffId)
                      .toList()
                  : eligiblePresent;
              final displayStaffId = sel.status == QueueStatus.waiting
                  ? (selEst?.staffId ?? sel.preferredStaffId)
                  : (sel.assignedStaffId ?? customer.assignedStaffId);
              final displayStaffName = displayStaffId != null
                  ? staffById[displayStaffId]?.name
                  : null;
              final hasBuffer = (node?.bufferMin ?? 0) > 0;
              var bufferRemainingMin = 0;
              if (sel.status == QueueStatus.buffering && hasBuffer) {
                final bStart = sel.bufferStartedAt != null
                    ? DateTime.tryParse(sel.bufferStartedAt!)
                    : null;
                if (bStart != null) {
                  final bEndMs =
                      bStart.millisecondsSinceEpoch + node!.bufferMin * 60000;
                  final diffMs = bEndMs - now.millisecondsSinceEpoch;
                  bufferRemainingMin =
                      diffMs <= 0 ? 0 : (diffMs / 60000).ceil();
                }
              }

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
                QueueStatus.buffering => bufferRemainingMin > 0
                    ? (
                        const Color(0xFFEDE9FE),
                        const Color(0xFF6D28D9),
                        'Buffer • ${bufferRemainingMin}m left${displayStaffName != null ? ' • $displayStaffName' : ''}',
                      )
                    : (
                        const Color(0xFFFEF3E2),
                        const Color(0xFFB54708),
                        'Buffer ready${displayStaffName != null ? ' • $displayStaffName' : ''}',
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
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
                                  if (sel.overrideReason != null &&
                                      sel.overrideReason!.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3E2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Override: ${sel.overrideReason}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFB54708),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (sel.status == QueueStatus.waiting)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (selections.length > 1)
                                IconButton(
                                  tooltip: 'Cancel service (PIN & reason)',
                                  onPressed: () => _showCancelServiceDialog(
                                    context,
                                    serviceIndex: i,
                                    serviceName: serviceName,
                                  ),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Color(0xFF9A3412),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              FilledButton.tonal(
                                onPressed: candidateStaff.isEmpty
                                    ? null
                                    : () => _pickStaffAndStart(
                                          context,
                                          i,
                                          sel,
                                          serviceName,
                                          candidateStaff,
                                          activeStaffId,
                                        ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                ),
                                child: const Text('Start'),
                              ),
                            ],
                          )
                        else if (sel.status == QueueStatus.active)
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IconButton(
                                tooltip: 'Undo start (reason required)',
                                onPressed: () => _showUndoDialog(
                                  context,
                                  serviceIndex: i,
                                  serviceName: serviceName,
                                ),
                                icon: const Icon(
                                  Icons.undo_rounded,
                                  size: 18,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              IconButton(
                                tooltip: 'Hand off (PIN)',
                                onPressed: () => _showHandoffDialog(
                                  context,
                                  serviceIndex: i,
                                  sel: sel,
                                  serviceName: serviceName,
                                  candidateStaff: eligiblePresent,
                                ),
                                icon: const Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 18,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              if (hasBuffer)
                                OutlinedButton(
                                  onPressed: () => onBufferService(i),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                  ),
                                  child: const Text('Buffer'),
                                ),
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
                              ),
                            ],
                          )
                        else if (sel.status == QueueStatus.buffering)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => onResumeService(i),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                child: const Text('Resume'),
                              ),
                              const SizedBox(width: 6),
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
                              ),
                            ],
                          )
                        else
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: Color(0xFF067647),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            ],
            alwaysVisibleIndices: {
              for (var i = 0; i < selections.length; i++)
                if (i < 3 ||
                    selections[i].status == QueueStatus.active ||
                    selections[i].status == QueueStatus.buffering)
                  i,
            },
          ),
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
          if (customer.actionLogs.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              customer.actionLogs.last,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF6B7280),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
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
                OutlinedButton.icon(
                  onPressed: () => _showAddServiceDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Service'),
                ),
                TextButton(
                  onPressed: onHold,
                  child: const Text('Hold'),
                ),
                TextButton(
                  onPressed: onLeft,
                  child: const Text('Left'),
                ),
              ],
            ),
          ] else if (customer.status == QueueStatus.active) ...[
            const SizedBox(height: 8),
            Builder(builder: (_) {
              final hasDone = selections.any((s) => s.status == QueueStatus.done);
              final hasRemaining =
                  selections.any((s) => s.status != QueueStatus.done);
              return Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: hasDone ? onPayAndComplete : null,
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('Pay & Complete'),
                  ),
                  if (hasDone && hasRemaining)
                    OutlinedButton.icon(
                      onPressed: () => _showCancelRemainingDialog(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF9A3412),
                        side: const BorderSide(color: Color(0xFFFDBA74)),
                      ),
                      icon: const Icon(
                        Icons.cancel_schedule_send_outlined,
                        size: 16,
                      ),
                      label: const Text('Cancel Remaining'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _showAddServiceDialog(context),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Service'),
                  ),
                ],
              );
            }),
          ],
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

Future<void> _showOverrideReasonsDialog(
  BuildContext context,
  AppController controller,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _OverrideReasonsDialog(controller: controller),
  );
}

class _HandoffDialog extends StatefulWidget {
  const _HandoffDialog({
    required this.serviceName,
    required this.targets,
  });

  final String serviceName;
  final List<Staff> targets;

  @override
  State<_HandoffDialog> createState() => _HandoffDialogState();
}

class _HandoffDialogState extends State<_HandoffDialog> {
  final _pinCtrl = TextEditingController();
  late String _chosenStaffId;

  @override
  void initState() {
    super.initState();
    _chosenStaffId = widget.targets.first.id;
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Hand off ${widget.serviceName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _chosenStaffId,
            decoration: const InputDecoration(
              labelText: 'New Staff Member',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final s in widget.targets)
                DropdownMenuItem(
                  value: s.id,
                  child: Text(s.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _chosenStaffId = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Owner PIN (required)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (_chosenStaffId, _pinCtrl.text),
          ),
          child: const Text('Hand off'),
        ),
      ],
    );
  }
}

class _UndoStartDialog extends StatefulWidget {
  const _UndoStartDialog({required this.serviceName});

  final String serviceName;

  @override
  State<_UndoStartDialog> createState() => _UndoStartDialogState();
}

class _UndoStartDialogState extends State<_UndoStartDialog> {
  static const _presets = [
    'Wrong service started',
    'Wrong customer tapped',
    'Customer not ready',
  ];

  final _reasonCtrl = TextEditingController();
  String? _errText;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Undo start — ${widget.serviceName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Select or enter a reason to revert this service back to waiting:',
            style: TextStyle(fontSize: 13, color: Color(0xFF475550)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in _presets)
                ActionChip(
                  label: Text(p, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _reasonCtrl.text = p;
                    setState(() => _errText = null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            decoration: InputDecoration(
              labelText: 'Reason (required)',
              errorText: _errText,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_errText != null) setState(() => _errText = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep Serving'),
        ),
        FilledButton(
          onPressed: () {
            final reason = _reasonCtrl.text.trim();
            if (reason.isEmpty) {
              setState(() => _errText = 'Reason is required.');
              return;
            }
            Navigator.pop(context, reason);
          },
          child: const Text('Undo Start'),
        ),
      ],
    );
  }
}

class _CancelServiceDialog extends StatefulWidget {
  const _CancelServiceDialog({required this.serviceName});

  final String serviceName;

  @override
  State<_CancelServiceDialog> createState() => _CancelServiceDialogState();
}

class _CancelServiceDialogState extends State<_CancelServiceDialog> {
  static const _presets = [
    'Customer changed mind',
    'Mistake / duplicate',
    'Staff unavailable',
  ];

  final _reasonCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String? _reasonErr;
  String? _pinErr;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Cancel ${widget.serviceName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Both a reason and Owner PIN are required to cancel a service:',
            style: TextStyle(fontSize: 13, color: Color(0xFF475550)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in _presets)
                ActionChip(
                  label: Text(p, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _reasonCtrl.text = p;
                    setState(() => _reasonErr = null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            decoration: InputDecoration(
              labelText: 'Reason (required)',
              errorText: _reasonErr,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_reasonErr != null) setState(() => _reasonErr = null);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Owner PIN (required)',
              errorText: _pinErr,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_pinErr != null) setState(() => _pinErr = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep Service'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF9A3412),
          ),
          onPressed: () {
            final reason = _reasonCtrl.text.trim();
            final pin = _pinCtrl.text.trim();
            if (reason.isEmpty || pin.isEmpty) {
              setState(() {
                _reasonErr = reason.isEmpty ? 'Reason is required.' : null;
                _pinErr = pin.isEmpty ? 'Owner PIN is required.' : null;
              });
              return;
            }
            Navigator.pop(context, (reason, pin));
          },
          child: const Text('Cancel Service'),
        ),
      ],
    );
  }
}

class _CancelRemainingDialog extends StatefulWidget {
  const _CancelRemainingDialog({required this.remainingNames});

  final List<String> remainingNames;

  @override
  State<_CancelRemainingDialog> createState() => _CancelRemainingDialogState();
}

class _CancelRemainingDialogState extends State<_CancelRemainingDialog> {
  static const _presets = [
    'Customer leaving early',
    'Running out of time',
    'Customer changed mind',
    'Staff unavailable',
  ];

  final _reasonCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String? _reasonErr;
  String? _pinErr;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.remainingNames.length;
    return AlertDialog(
      title: Text(
        'Cancel $count Remaining Service${count == 1 ? '' : 's'}',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFDBA74)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'These uncompleted services will be removed and not charged:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9A3412),
                  ),
                ),
                const SizedBox(height: 4),
                for (final name in widget.remainingNames)
                  Text(
                    '• $name',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF7C2D12),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in _presets)
                ActionChip(
                  label: Text(p, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _reasonCtrl.text = p;
                    setState(() => _reasonErr = null);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            decoration: InputDecoration(
              labelText: 'Reason (required)',
              errorText: _reasonErr,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_reasonErr != null) setState(() => _reasonErr = null);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Owner PIN (required)',
              errorText: _pinErr,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_pinErr != null) setState(() => _pinErr = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep Services'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF9A3412),
          ),
          onPressed: () {
            final reason = _reasonCtrl.text.trim();
            final pin = _pinCtrl.text.trim();
            if (reason.isEmpty || pin.isEmpty) {
              setState(() {
                _reasonErr = reason.isEmpty ? 'Reason is required.' : null;
                _pinErr = pin.isEmpty ? 'Owner PIN is required.' : null;
              });
              return;
            }
            Navigator.pop(context, (reason, pin));
          },
          child: const Text('Cancel Remaining'),
        ),
      ],
    );
  }
}

class _OverrideReasonsDialog extends StatefulWidget {
  const _OverrideReasonsDialog({required this.controller});

  final AppController controller;

  @override
  State<_OverrideReasonsDialog> createState() => _OverrideReasonsDialogState();
}

class _OverrideReasonsDialogState extends State<_OverrideReasonsDialog> {
  final _addCtrl = TextEditingController();
  late List<String> _reasons;

  @override
  void initState() {
    super.initState();
    _reasons = List<String>.from(
      widget.controller.business?.effectiveOverrideReasons ??
          Business.defaultOverrideReasons,
    );
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Staff Override Reasons'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Shown when a different staff starts a service that had a preferred staff selected.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF475550)),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _reasons.length; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_reasons[i]),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: _reasons.length <= 1
                        ? null
                        : () => setState(() => _reasons.removeAt(i)),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Add reason…',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () {
                      final text = _addCtrl.text.trim();
                      if (text.isEmpty || _reasons.contains(text)) return;
                      setState(() {
                        _reasons.add(text);
                        _addCtrl.clear();
                      });
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await widget.controller.updateOverrideReasons(_reasons);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _PayAndCompleteDialog extends StatefulWidget {
  const _PayAndCompleteDialog({
    required this.controller,
    required this.customer,
    required this.staffById,
  });

  final AppController controller;
  final QueueCustomer customer;
  final Map<String, Staff> staffById;

  @override
  State<_PayAndCompleteDialog> createState() => _PayAndCompleteDialogState();
}

class _PayAndCompleteDialogState extends State<_PayAndCompleteDialog> {
  final _valueCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  DiscountType _discountType = DiscountType.none;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _errorText;
  bool _saving = false;

  late QueueCustomer _customer;
  late int _subtotal;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    _recomputeSubtotal();
  }

  void _recomputeSubtotal() {
    _subtotal = QueueEngine.computeCustomerSubtotal(
      customer: _customer,
      allNodes: widget.controller.serviceNodes,
      completedOnly: true,
    );
  }

  Future<void> _cancelRemainingInsideDialog() async {
    final remainingNames = _customer.effectiveServiceSelections
        .where((s) => s.status != QueueStatus.done)
        .map(
          (s) =>
              widget.controller.serviceNodes
                  .where((n) => n.id == s.serviceNodeId)
                  .firstOrNull
                  ?.name ??
              'Service',
        )
        .toList();
    if (remainingNames.isEmpty) return;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _CancelRemainingDialog(remainingNames: remainingNames),
    );
    if (result == null || !mounted) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      final updated = await widget.controller.cancelRemainingServicesWithPin(
        customerId: _customer.id,
        reason: result.$1,
        ownerPin: result.$2,
      );
      if (mounted) {
        setState(() {
          _customer = updated;
          _recomputeSubtotal();
          if (_discountType == DiscountType.custom) {
            _valueCtrl.text = '$_subtotal';
          }
          _saving = false;
        });
      }
    } on QueueException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = e.message;
        });
      }
    }
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  PricingBreakdown _currentBreakdown() {
    final parsed = double.tryParse(_valueCtrl.text.trim()) ?? 0;
    return QueueEngine.computePricingBreakdown(
      subtotalAmount: _subtotal,
      discountType: _discountType,
      discountValue: parsed,
    );
  }

  Future<void> _submit() async {
    final rawVal = _valueCtrl.text.trim();
    double value = 0;
    if (_discountType != DiscountType.none) {
      if (rawVal.isEmpty) {
        setState(() {
          _errorText = switch (_discountType) {
            DiscountType.fixed => 'Enter a discount amount.',
            DiscountType.percent => 'Enter a discount percentage (0–100).',
            DiscountType.custom => 'Enter the custom total amount.',
            DiscountType.none => null,
          };
        });
        return;
      }
      final parsed = double.tryParse(rawVal);
      if (parsed == null || !parsed.isFinite || parsed < 0) {
        setState(() => _errorText = 'Enter a valid non-negative number.');
        return;
      }
      if (_discountType == DiscountType.percent && parsed > 100) {
        setState(() => _errorText = 'Percentage cannot exceed 100%.');
        return;
      }
      value = parsed;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      await widget.controller.payAndCompleteCustomer(
        customerId: _customer.id,
        discountType: _discountType,
        discountValue: value,
        paymentMethod: _paymentMethod,
        paymentNote: _noteCtrl.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on QueueException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selections = _customer.effectiveServiceSelections;
    final completedCount =
        selections.where((s) => s.status == QueueStatus.done).length;
    final remainingCount = selections.length - completedCount;
    final breakdown = _currentBreakdown();
    final hasIncompleteServices = remainingCount > 0;
    final canPay = completedCount > 0;

    return AlertDialog(
      title: Text('Pay & Complete • ${_customer.tokenCode}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _customer.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                hasIncompleteServices
                    ? 'Billing only $completedCount completed service${completedCount == 1 ? '' : 's'} ($remainingCount remaining excluded).'
                    : 'Single combined payment for $completedCount completed service${completedCount == 1 ? '' : 's'}.',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF475550),
                ),
              ),
              if (!canPay) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDA29B)),
                  ),
                  child: const Text(
                    'No completed services yet. Mark at least one service Done before collecting payment.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFFB42318),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else if (hasIncompleteServices) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDBA74)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Only completed services are charged. Uncompleted services below will be removed and not billed.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9A3412),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed:
                            _saving ? null : _cancelRemainingInsideDialog,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF9A3412),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(
                          Icons.cancel_schedule_send_outlined,
                          size: 16,
                        ),
                        label: Text(
                          'Cancel $remainingCount remaining service${remainingCount == 1 ? '' : 's'} now',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FBFA),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8E5)),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < selections.length; i++) ...[
                      Builder(builder: (_) {
                        final sel = selections[i];
                        final node = widget.controller.serviceNodes
                            .where((n) => n.id == sel.serviceNodeId)
                            .firstOrNull;
                        final price = node == null
                            ? 0
                            : (ServiceTreeService.effectivePrice(
                                    widget.controller.serviceNodes,
                                    node,
                                  ) ??
                                0);
                        final path = ServiceTreeService.fullPath(
                          widget.controller.serviceNodes,
                          sel.serviceNodeId,
                        );
                        final staffId =
                            sel.assignedStaffId ?? sel.preferredStaffId;
                        final staffName = staffId != null
                            ? widget.staffById[staffId]?.name
                            : null;
                        final isDone = sel.status == QueueStatus.done;
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: i == selections.length - 1 ? 0 : 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      path,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: isDone
                                            ? null
                                            : const Color(0xFF9CA3AF),
                                        decoration: isDone
                                            ? null
                                            : TextDecoration.lineThrough,
                                      ),
                                    ),
                                    Text(
                                      isDone
                                          ? (staffName ?? 'Completed')
                                          : '${staffName != null ? '$staffName • ' : ''}Not charged',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDone
                                            ? const Color(0xFF6B7280)
                                            : const Color(0xFF9A3412),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                isDone ? '$price' : '0',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isDone
                                      ? null
                                      : const Color(0xFF9CA3AF),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Pricing Adjustment',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('No Discount'),
                    selected: _discountType == DiscountType.none,
                    onSelected: (_) => setState(() {
                      _discountType = DiscountType.none;
                      _valueCtrl.clear();
                      _errorText = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Fixed Off'),
                    selected: _discountType == DiscountType.fixed,
                    onSelected: (_) => setState(() {
                      _discountType = DiscountType.fixed;
                      _valueCtrl.clear();
                      _errorText = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('% Off'),
                    selected: _discountType == DiscountType.percent,
                    onSelected: (_) => setState(() {
                      _discountType = DiscountType.percent;
                      _valueCtrl.clear();
                      _errorText = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Custom Total'),
                    selected: _discountType == DiscountType.custom,
                    onSelected: (_) => setState(() {
                      _discountType = DiscountType.custom;
                      _valueCtrl.text = '$_subtotal';
                      _errorText = null;
                    }),
                  ),
                ],
              ),
              if (_discountType != DiscountType.none) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _valueCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: switch (_discountType) {
                      DiscountType.fixed => 'Discount amount off',
                      DiscountType.percent => 'Discount % (0–100)',
                      DiscountType.custom => 'Custom total amount',
                      DiscountType.none => '',
                    },
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() => _errorText = null),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Payment Method',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in PaymentMethod.values)
                    ChoiceChip(
                      label: Text(m.label),
                      selected: _paymentMethod == m,
                      onSelected: (_) => setState(() => _paymentMethod = m),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional — e.g. discount reason)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF0F766E)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Subtotal',
                          style: TextStyle(fontSize: 13),
                        ),
                        Text(
                          '${breakdown.subtotalAmount}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (breakdown.discountAmount != 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            breakdown.discountAmount > 0
                                ? 'Discount'
                                : 'Custom adjustment',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            breakdown.discountAmount > 0
                                ? '-${breakdown.discountAmount}'
                                : '+${breakdown.discountAmount.abs()}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: breakdown.discountAmount > 0
                                  ? const Color(0xFF067647)
                                  : const Color(0xFFB54708),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total to Pay',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F514B),
                          ),
                        ),
                        Text(
                          '${breakdown.finalAmount}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F514B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFB42318),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Pay Later'),
        ),
        FilledButton.icon(
          onPressed: (_saving || !canPay) ? null : _submit,
          icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
          label: Text(
            _saving ? 'Saving…' : 'Mark Paid (${breakdown.finalAmount})',
          ),
        ),
      ],
    );
  }
}
