import '../../core/validation/validators.dart';
import '../models/models.dart';
import 'service_tree_service.dart';
import 'staff_service.dart';

class ReadinessService {
  static ReadinessReport evaluate({
    required Business? business,
    required List<Owner> owners,
    required List<ServiceNode> nodes,
    required List<Staff> staffList,
    required List<StaffServicePermission> permissions,
  }) {
    final errors = <ReadinessIssue>[];
    final warnings = <ReadinessIssue>[];

    if (business == null) {
      errors.add(const ReadinessIssue(
        message: 'Store details are not saved yet.',
        section: 'business',
      ));
    }

    final hasValidOwner = owners.any((o) => o.pinHash.isNotEmpty && o.pinSalt.isNotEmpty);
    if (!hasValidOwner) {
      errors.add(const ReadinessIssue(
        message: 'No admin account with a valid PIN is registered.',
        section: 'owners',
      ));
    }

    final activeNodes = nodes.where((n) => n.isActive).toList();
    final leaves = ServiceTreeService.allLeaves(activeNodes);
    if (leaves.isEmpty) {
      errors.add(const ReadinessIssue(
        message: 'Add at least one final (bookable) service item.',
        section: 'services',
      ));
    }

    for (final node in activeNodes.where((n) => n.hasChildren)) {
      final kids = ServiceTreeService.childrenOf(activeNodes, node.id);
      if (kids.isEmpty) {
        errors.add(ReadinessIssue(
          message:
              'Category "${node.name}" has no subcategories or final items yet.',
          section: 'services',
        ));
      }
    }

    final activeStaff = staffList.where((s) => s.isActive).toList();
    if (activeStaff.isEmpty) {
      errors.add(const ReadinessIssue(
        message: 'Add at least one staff member.',
        section: 'staff',
      ));
    }

    // Build staff -> effective leaves lookup
    final staffLeaves = <String, Set<String>>{};
    for (final s in activeStaff) {
      final ids = StaffService.effectiveLeafIdsForStaff(
        staff: s,
        allNodes: activeNodes,
        allPermissions: permissions,
      );
      staffLeaves[s.id] = ids;

      if (!s.providesAll && ids.isEmpty && leaves.isNotEmpty) {
        warnings.add(ReadinessIssue(
          message: 'Staff "${s.name}" has no services assigned.',
          section: 'staff',
        ));
      }

      if (business != null && !s.usesBusinessHours) {
        final bOpen = Validators.parseMinutes(business.openTime);
        final bClose = Validators.parseMinutes(business.closeTime);
        final sStart = Validators.parseMinutes(s.shiftStart);
        final sEnd = Validators.parseMinutes(s.shiftEnd);
        if (bOpen != null && bClose != null && sStart != null && sEnd != null) {
          if (sStart < bOpen || sEnd > bClose) {
            warnings.add(ReadinessIssue(
              message:
                  'Shift for "${s.name}" (${s.shiftStart}–${s.shiftEnd}) extends outside store hours (${business.openTime}–${business.closeTime}).',
              section: 'staff',
            ));
          }
        }
      }
    }

    for (final leaf in leaves) {
      final hasAnyStaff = activeStaff.any(
        (s) => (staffLeaves[s.id] ?? const {}).contains(leaf.id),
      );
      if (!hasAnyStaff) {
        warnings.add(ReadinessIssue(
          message:
              'Service "${ServiceTreeService.fullPath(activeNodes, leaf.id)}" has no eligible staff assigned.',
          section: 'staff',
        ));
      }
    }

    return ReadinessReport(errors: errors, warnings: warnings);
  }
}
