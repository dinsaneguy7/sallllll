import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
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
