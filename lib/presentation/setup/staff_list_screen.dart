import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/models/models.dart';
import '../../domain/services/staff_service.dart';
import 'staff_form_screen.dart';
import 'staff_service_link_screen.dart';

class StaffListScreen extends StatelessWidget {
  const StaffListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final staffList = controller.staffList;
    final duplicates = controller.duplicateStaffCodes;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff & Services'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.preview),
            child: const Text('Preview'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const StaffFormScreen(),
            ),
          );
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: staffList.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No staff added yet. Each staff member gets an auto-generated Staff ID (e.g. S-01) and password to update their own status.\nTap "Add Staff" to begin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF5D6B65)),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      if (duplicates.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFAEB),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFFEDF89),
                            ),
                          ),
                          child: Text(
                            'Duplicate Staff ID found: ${duplicates.entries.map((e) => '${e.key} (${e.value.map((s) => s.name).join(', ')})').join('; ')}. Please edit one staff member to fix it.',
                            style: const TextStyle(
                              color: Color(0xFFB54708),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                    itemCount: staffList.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final staff = staffList[index];
                      final isOwner = controller.isOwnerStaff(staff.id);
                      final leafIds = StaffService.effectiveLeafIdsForStaff(
                        staff: staff,
                        allNodes: controller.serviceNodes,
                        allPermissions: controller.permissions,
                      );
                      final shiftLabel = staff.usesBusinessHours
                          ? 'Store hours'
                          : '${staff.shiftStart}–${staff.shiftEnd}';
                      final serviceLabel = staff.providesAll
                          ? 'All services (${leafIds.length})'
                          : '${leafIds.length} service(s) linked';

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if ((staff.staffCode ?? '').isNotEmpty) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEAF5F3),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: const Color(0xFFB7DCD6),
                                        ),
                                      ),
                                      child: Text(
                                        staff.staffCode!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F514B),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Text(
                                      isOwner
                                          ? '${staff.name} (Owner)'
                                          : staff.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    tooltip: 'Edit Staff',
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => StaffFormScreen(
                                            existingStaff: staff,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: 'Remove Staff',
                                    onPressed: () =>
                                        _confirmRemove(context, staff),
                                  ),
                                ],
                              ),
                              Text(
                                '${staff.phone} • $shiftLabel • $serviceLabel • ${staff.hasPassword ? 'Password set' : 'No password'}',
                                style: const TextStyle(
                                  color: Color(0xFF52605A),
                                ),
                              ),
                              if (!staff.providesAll) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => StaffServiceLinkScreen(
                                          staff: staff,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.checklist_rounded),
                                  label: const Text('Assign Services'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, Staff staff) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove staff member?'),
        content: Text('Deactivate "${staff.name}" and clear their service links?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await AppScope.read(context).deactivateStaff(staff.id);
    }
  }
}
