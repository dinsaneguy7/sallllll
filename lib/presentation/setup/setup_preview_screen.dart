import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/auth_service.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../../domain/services/staff_service.dart';

class SetupPreviewScreen extends StatefulWidget {
  const SetupPreviewScreen({super.key});

  @override
  State<SetupPreviewScreen> createState() => _SetupPreviewScreenState();
}

class _SetupPreviewScreenState extends State<SetupPreviewScreen> {
  int _tabIndex = 0; // 0 = By Staff, 1 = By Service

  Future<void> _promptGoLive(BuildContext context, AppController controller) async {
    final owners = controller.owners;
    if (owners.isEmpty) return;

    var selectedOwnerId = controller.currentOwnerId ?? owners.first.id;
    final pinController = TextEditingController();
    String? errorText;
    var submitting = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: !submitting,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Confirm PIN to Go Live'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enter an owner PIN to activate the live queue dashboard and customer kiosk.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF52605A)),
                  ),
                  const SizedBox(height: 14),
                  if (owners.length > 1) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedOwnerId,
                      decoration: const InputDecoration(labelText: 'Admin Account'),
                      items: owners
                          .map(
                            (o) => DropdownMenuItem<String>(
                              value: o.id,
                              child: Text(o.name),
                            ),
                          )
                          .toList(),
                      onChanged: submitting
                          ? null
                          : (val) {
                              if (val != null) {
                                setDialogState(() => selectedOwnerId = val);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Owner PIN (4–6 digits)',
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          setDialogState(() {
                            submitting = true;
                            errorText = null;
                          });
                          try {
                            await controller.goLive(
                              ownerId: selectedOwnerId,
                              pin: pinController.text,
                            );
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop(true);
                            }
                          } on AuthException catch (e) {
                            setDialogState(() {
                              errorText = e.message;
                              submitting = false;
                            });
                          } on QueueException catch (e) {
                            setDialogState(() {
                              errorText = e.message;
                              submitting = false;
                            });
                          }
                        },
                  child: const Text('Go Live'),
                ),
              ],
            );
          },
        );
      },
    );

    pinController.dispose();
    if (confirmed == true && context.mounted) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final report = controller.readiness;
    final business = controller.business;
    final allNodes = controller.serviceNodes;
    final leaves = controller.activeLeaves;
    final staffList = controller.staffList;
    final permissions = controller.permissions;

    return Scaffold(
      appBar: AppBar(title: const Text('Setup Preview & Readiness')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  color: report.isReady
                      ? const Color(0xFFEAF5F3)
                      : const Color(0xFFFDECEC),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.isReady
                              ? (controller.isLive
                                  ? 'Store is Live'
                                  : 'Setup Complete — Ready to Go Live')
                              : 'Blocking Errors Found (${report.errors.length})',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: report.isReady
                                ? const Color(0xFF0F514B)
                                : const Color(0xFFB42318),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          business == null
                              ? 'Store details missing'
                              : '${business.name} • ${business.openTime}–${business.closeTime} • ${controller.owners.length} admin(s)',
                        ),
                        if (report.errors.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (final err in report.errors)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '• ${err.message}',
                                style: const TextStyle(color: Color(0xFFB42318)),
                              ),
                            ),
                        ],
                        if (report.warnings.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Warnings:',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFB54708),
                            ),
                          ),
                          for (final warn in report.warnings)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '• ${warn.message}',
                                style: const TextStyle(color: Color(0xFFB54708)),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  children: [
                    ChoiceChip(
                      label: const Text('By Staff'),
                      selected: _tabIndex == 0,
                      onSelected: (_) => setState(() => _tabIndex = 0),
                    ),
                    ChoiceChip(
                      label: const Text('By Service'),
                      selected: _tabIndex == 1,
                      onSelected: (_) => setState(() => _tabIndex = 1),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_tabIndex == 0)
                  ...staffList.map((staff) {
                    final leafIds = StaffService.effectiveLeafIdsForStaff(
                      staff: staff,
                      allNodes: allNodes,
                      allPermissions: permissions,
                    );
                    final assigned = leaves
                        .where((l) => leafIds.contains(l.id))
                        .map((l) => ServiceTreeService.fullPath(allNodes, l.id))
                        .toList();
                    final shift = staff.usesBusinessHours
                        ? 'Store hours'
                        : '${staff.shiftStart}–${staff.shiftEnd}';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${staff.name}${controller.isOwnerStaff(staff.id) ? ' (Owner)' : ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Shift: $shift • ${staff.providesAll ? 'All services' : '${assigned.length} linked'}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF52605A),
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (assigned.isEmpty)
                                const Text(
                                  'No services assigned.',
                                  style: TextStyle(color: Color(0xFFB54708)),
                                )
                              else
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: assigned
                                      .map((p) => Chip(label: Text(p)))
                                      .toList(),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  })
                else
                  ...leaves.map((leaf) {
                    final path = ServiceTreeService.fullPath(allNodes, leaf.id);
                    final price =
                        ServiceTreeService.effectivePrice(allNodes, leaf);
                    final range = ServiceTreeService.durationRange(leaf);
                    final eligibleNames = staffList
                        .where((s) {
                          final ids = StaffService.effectiveLeafIdsForStaff(
                            staff: s,
                            allNodes: allNodes,
                            allPermissions: permissions,
                          );
                          return ids.contains(leaf.id);
                        })
                        .map((s) => s.name)
                        .toList();

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                path,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Price: ${price ?? '-'} • ${range?.formatLabel() ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF52605A),
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (eligibleNames.isEmpty)
                                const Text(
                                  'No staff assigned.',
                                  style: TextStyle(color: Color(0xFFB54708)),
                                )
                              else
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: eligibleNames
                                      .map((n) => Chip(label: Text(n)))
                                      .toList(),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 16),
                if (report.isReady) ...[
                  if (controller.isLive)
                    FilledButton.icon(
                      onPressed: () => Navigator.pushNamedAndRemoveUntil(
                        context,
                        AppRoutes.dashboard,
                        (_) => false,
                      ),
                      icon: const Icon(Icons.dashboard_rounded),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Open Owner Dashboard'),
                      ),
                    )
                  else
                    FilledButton.icon(
                      onPressed: () => _promptGoLive(context, controller),
                      icon: const Icon(Icons.rocket_launch_rounded),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Go Live (PIN Required)'),
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
                OutlinedButton(
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.setupHub,
                    (route) => route.isFirst,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Back to Setup Hub'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
