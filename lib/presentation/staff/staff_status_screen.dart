import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../core/sync/sync_config.dart';
import '../../domain/models/models.dart';
import '../../domain/services/queue_engine.dart';

/// Simple self-service attendance screen for an authenticated staff member.
/// Allows marking themselves Checked In (`in`), On Break (`break`), or On Leave (`leave`).
class StaffStatusScreen extends StatelessWidget {
  const StaffStatusScreen({super.key, required this.staffId});

  final String staffId;

  Future<void> _setStatus(BuildContext context, String status) async {
    try {
      await AppScope.read(context).setStaffAttendance(
        staffId: staffId,
        status: status,
      );
      if (!context.mounted) return;
      final label = switch (status) {
        'in' => 'Checked In',
        'break' => 'On Break',
        _ => 'On Leave',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status updated to $label.'),
          duration: const Duration(seconds: 2),
        ),
      );
    } on QueueException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final staff = controller.staffList.where((s) => s.id == staffId).firstOrNull;

    if (staff == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Status')),
        body: const Center(
          child: Text('Staff record not found or inactive.'),
        ),
      );
    }

    final (statusLabel, statusColor, statusBg) = switch (staff.attendanceStatus) {
      'in' => (
          'Checked In',
          const Color(0xFF059669),
          const Color(0xFFECFDF5),
        ),
      'break' => (
          'On Break',
          const Color(0xFFD97706),
          const Color(0xFFFFFBEB),
        ),
      _ => (
          'On Leave',
          const Color(0xFF4B5563),
          const Color(0xFFF3F4F6),
        ),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Status'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((staff.staffCode ?? '').isNotEmpty)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF5F3),
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: const Color(0xFFB7DCD6)),
                            ),
                            child: Text(
                              staff.staffCode!,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F514B),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        staff.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        staff.usesBusinessHours
                            ? 'Store hours'
                            : 'Shift: ${staff.shiftStart}–${staff.shiftEnd}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF52605A),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'Current status: $statusLabel',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      _StatusOptionButton(
                        icon: Icons.check_circle_rounded,
                        label: 'Check In (Available)',
                        active: staff.attendanceStatus == 'in',
                        color: const Color(0xFF059669),
                        onTap: () => _setStatus(context, 'in'),
                      ),
                      const SizedBox(height: 12),
                      _StatusOptionButton(
                        icon: Icons.free_breakfast_rounded,
                        label: 'On Break',
                        active: staff.attendanceStatus == 'break',
                        color: const Color(0xFFD97706),
                        onTap: () => _setStatus(context, 'break'),
                      ),
                      const SizedBox(height: 12),
                      _StatusOptionButton(
                        icon: Icons.event_busy_rounded,
                        label: 'On Leave / Off Duty',
                        active: staff.attendanceStatus == 'leave',
                        color: const Color(0xFF4B5563),
                        onTap: () => _setStatus(context, 'leave'),
                      ),
                      const SizedBox(height: 22),
                      _StaffJobsSection(staffId: staff.id),
                      const SizedBox(height: 22),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Done & Back to Dashboard'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StaffJobsSection extends StatelessWidget {
  const _StaffJobsSection({required this.staffId});

  final String staffId;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final isCloudOnly = controller.syncConfig.mode == SyncMode.cloudOnly;
    final serviceNameById = <String, String>{
      for (final n in controller.serviceNodes) n.id: n.name,
    };
    final allToday = controller.queueCustomers.where((c) {
      return c.status != QueueStatus.done && c.status != QueueStatus.left;
    }).toList();

    // Strictly show only customers requesting or assigned to this staff member
    // in cloud_only mode (and by default on the staff own-device view).
    final myJobs = allToday.where((c) {
      final matchesCustomer =
          c.assignedStaffId == staffId || c.preferredStaffId == staffId;
      final matchesSelection = c.effectiveServiceSelections.any(
        (s) => s.assignedStaffId == staffId || s.preferredStaffId == staffId,
      );
      return matchesCustomer || matchesSelection;
    }).toList();

    Future<void> runAction(
      Future<void> Function() action,
      String okMessage,
    ) async {
      try {
        await action();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(okMessage), duration: const Duration(seconds: 2)),
          );
        }
      } on QueueException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message)),
          );
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.work_outline_rounded,
              size: 18,
              color: Color(0xFF0F766E),
            ),
            const SizedBox(width: 6),
            Text(
              'My Jobs (${myJobs.length})',
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            if (isCloudOnly)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF5F3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Assigned only',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F514B),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (myJobs.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: const Text(
              'No customers waiting for or assigned to you right now.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
          )
        else
          for (final c in myJobs)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDDE5E2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F766E),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          c.tokenCode,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (int i = 0; i < c.effectiveServiceSelections.length; i++)
                    if (c.effectiveServiceSelections[i].status !=
                            QueueStatus.done &&
                        c.effectiveServiceSelections[i].status !=
                            QueueStatus.left)
                      Builder(
                        builder: (context) {
                          final sel = c.effectiveServiceSelections[i];
                          final svcName = serviceNameById[sel.serviceNodeId] ??
                              'Service';
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  svcName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (sel.status == QueueStatus.waiting ||
                                    sel.status == QueueStatus.onHold)
                                  FilledButton.tonal(
                                    onPressed: () => runAction(
                                      () => controller.startServiceSelection(
                                        customerId: c.id,
                                        serviceIndex: i,
                                        staffId: staffId,
                                      ),
                                      'Started ${c.tokenCode}.',
                                    ),
                                    child: const Text('Start'),
                                  ),
                                if (sel.status == QueueStatus.active) ...[
                                  OutlinedButton(
                                    onPressed: () => runAction(
                                      () => controller.startServiceBuffer(
                                        customerId: c.id,
                                        serviceIndex: i,
                                      ),
                                      'Moved ${c.tokenCode} to Buffer.',
                                    ),
                                    child: const Text('Buffer'),
                                  ),
                                  FilledButton(
                                    onPressed: () => runAction(
                                      () => controller.completeServiceSelection(
                                        customerId: c.id,
                                        serviceIndex: i,
                                      ),
                                      'Completed ${c.tokenCode}.',
                                    ),
                                    child: const Text('Done'),
                                  ),
                                ],
                                if (sel.status == QueueStatus.buffering) ...[
                                  FilledButton.tonal(
                                    onPressed: () => runAction(
                                      () => controller.resumeServiceSelection(
                                        customerId: c.id,
                                        serviceIndex: i,
                                      ),
                                      'Resumed ${c.tokenCode}.',
                                    ),
                                    child: const Text('Resume'),
                                  ),
                                  FilledButton(
                                    onPressed: () => runAction(
                                      () => controller.completeServiceSelection(
                                        customerId: c.id,
                                        serviceIndex: i,
                                      ),
                                      'Completed ${c.tokenCode}.',
                                    ),
                                    child: const Text('Done'),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                ],
              ),
            ),
      ],
    );
  }
}

class _StatusOptionButton extends StatelessWidget {
  const _StatusOptionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: active ? color : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? color : const Color(0xFFD1D5DB),
            width: active ? 1.8 : 1.1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: active ? Colors.white : color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : const Color(0xFF1F2937),
                ),
              ),
            ),
            if (active)
              const Icon(Icons.check_rounded, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
