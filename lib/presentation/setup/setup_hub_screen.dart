import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../core/sync/sync_config.dart';
import '../../domain/services/staff_service.dart';

class SetupHubScreen extends StatelessWidget {
  const SetupHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final owner = controller.currentOwner;
    final business = controller.business;
    final leavesCount = controller.activeLeaves.length;
    final staffCount = controller.staffList.length;
    final ownersCount = controller.owners.length;
    final report = controller.readiness;

    final unlinkedStaffCount = controller.staffList.where((s) {
      if (s.providesAll) return false;
      final ids = StaffService.effectiveLeafIdsForStaff(
        staff: s,
        allNodes: controller.serviceNodes,
        allPermissions: controller.permissions,
      );
      return ids.isEmpty;
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Setup Hub'),
        actions: [
          TextButton.icon(
            onPressed: () {
              controller.logout();
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.welcome,
                (_) => false,
              );
            },
            icon: const Icon(Icons.logout),
            label: const Text('Logout'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (owner != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Signed in as ${owner.name}${owner.isPrimary ? ' (Primary Admin)' : ''}',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF4D5B55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                _HubTile(
                  icon: Icons.store_rounded,
                  title: 'Store Details',
                  subtitle: business == null
                      ? 'Not configured yet'
                      : '${business.name} • ${business.openTime}–${business.closeTime}',
                  badgeText: business != null ? 'Complete' : 'Required',
                  badgeColor: business != null
                      ? const Color(0xFF0F766E)
                      : const Color(0xFFB42318),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.business),
                ),
                const SizedBox(height: 12),
                _HubTile(
                  icon: Icons.account_tree_rounded,
                  title: 'Service Tree',
                  subtitle: '$leavesCount final bookable items',
                  badgeText: leavesCount > 0 ? '$leavesCount items' : 'Empty',
                  badgeColor: leavesCount > 0
                      ? const Color(0xFF0F766E)
                      : const Color(0xFFB42318),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.services),
                ),
                const SizedBox(height: 12),
                _HubTile(
                  icon: Icons.groups_rounded,
                  title: 'Staff & Service Linking',
                  subtitle: unlinkedStaffCount > 0
                      ? '$staffCount staff • $unlinkedStaffCount without services'
                      : '$staffCount active staff (no staff logins)',
                  badgeText: staffCount == 0
                      ? 'Required'
                      : (unlinkedStaffCount > 0 ? 'Check links' : '$staffCount staff'),
                  badgeColor: staffCount == 0
                      ? const Color(0xFFB42318)
                      : (unlinkedStaffCount > 0
                          ? const Color(0xFFB54708)
                          : const Color(0xFF0F766E)),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.staff),
                ),
                const SizedBox(height: 12),
                _HubTile(
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'Co-Owners / Admins',
                  subtitle: '$ownersCount registered admin account(s)',
                  badgeText: '$ownersCount admin',
                  badgeColor: const Color(0xFF0F766E),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.coOwners),
                ),
                const SizedBox(height: 12),
                _HubTile(
                  icon: Icons.cloud_sync_rounded,
                  title: 'Cloud Sync & Mode',
                  subtitle:
                      '${controller.syncConfig.mode.label} • ${controller.syncStatus.label}',
                  badgeText: switch (controller.syncConfig.mode) {
                    SyncMode.offlineOnly => 'Offline',
                    SyncMode.hybrid => 'Hybrid',
                    SyncMode.cloudOnly => 'Cloud',
                  },
                  badgeColor: const Color(0xFF0F766E),
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.syncSettings),
                ),
                const SizedBox(height: 12),
                _HubTile(
                  icon: Icons.fact_check_rounded,
                  title: 'Setup Preview & Readiness',
                  subtitle: report.isReady
                      ? (controller.isLive
                          ? 'Store is live — open dashboard or review setup'
                          : (report.warnings.isEmpty
                              ? 'All checks passed — ready to Go Live'
                              : 'Ready with ${report.warnings.length} warning(s)'))
                      : '${report.errors.length} error(s), ${report.warnings.length} warning(s)',
                  badgeText: controller.isLive
                      ? 'Live'
                      : (report.isReady ? 'Ready' : 'Action Needed'),
                  badgeColor: report.isReady
                      ? const Color(0xFF0F766E)
                      : const Color(0xFFB42318),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.preview),
                ),
                if (controller.isLive) ...[
                  const SizedBox(height: 12),
                  _HubTile(
                    icon: Icons.bar_chart_rounded,
                    title: 'Admin Analytics & Revenue',
                    subtitle:
                        'Revenue totals, staff served/time stats, Performer of the Day',
                    badgeText: 'Insights',
                    badgeColor: const Color(0xFF0F766E),
                    onTap: () =>
                        Navigator.pushNamed(context, AppRoutes.analytics),
                  ),
                  const SizedBox(height: 12),
                  _HubTile(
                    icon: Icons.dashboard_rounded,
                    title: 'Owner Dashboard',
                    subtitle: 'Live queue monitor & staff status grid',
                    badgeText: 'Open',
                    badgeColor: const Color(0xFF0F766E),
                    onTap: () => Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppRoutes.dashboard,
                      (_) => false,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _HubTile(
                    icon: Icons.touch_app_rounded,
                    title: 'Customer Kiosk',
                    subtitle: 'Self-service walk-in token & change service',
                    badgeText: 'Kiosk',
                    badgeColor: const Color(0xFF0F766E),
                    onTap: () => Navigator.pushNamed(context, AppRoutes.kiosk),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.badgeColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color badgeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF3F1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Theme.of(context).colorScheme.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6F5),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: badgeColor),
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              color: badgeColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}
