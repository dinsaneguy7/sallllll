import '../../core/db/app_database.dart';
import '../../core/validation/validators.dart';
import '../models/models.dart';

class ServiceTreeException implements Exception {
  ServiceTreeException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ServiceTreeService {
  ServiceTreeService(this._db);

  final AppDatabase _db;

  /// Pure helper: direct active children of [parentId].
  static List<ServiceNode> childrenOf(
    List<ServiceNode> nodes,
    String? parentId,
  ) {
    final result = nodes
        .where((n) => n.isActive && n.parentId == parentId)
        .toList()
      ..sort((a, b) {
        final order = a.sortOrder.compareTo(b.sortOrder);
        return order != 0
            ? order
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return result;
  }

  /// Pure helper: all active descendant leaves under [nodeId] (or itself if leaf).
  static List<ServiceNode> descendantLeaves(
    List<ServiceNode> nodes,
    String nodeId,
  ) {
    final byId = {for (final n in nodes) if (n.isActive) n.id: n};
    final root = byId[nodeId];
    if (root == null) return [];
    if (root.isLeaf) return [root];

    final leaves = <ServiceNode>[];
    final stack = <ServiceNode>[root];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      final children = childrenOf(nodes, current.id);
      for (final child in children) {
        if (child.isLeaf) {
          leaves.add(child);
        } else {
          stack.add(child);
        }
      }
    }
    leaves.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return leaves;
  }

  /// Pure helper: all active leaves in the tree.
  static List<ServiceNode> allLeaves(List<ServiceNode> nodes) {
    return nodes.where((n) => n.isActive && n.isLeaf).toList();
  }

  /// Pure helper: finds the nearest ancestor branch with `samePrice == true`.
  static ServiceNode? inheritedPriceAncestor(
    List<ServiceNode> nodes,
    String? parentId,
  ) {
    final byId = {for (final n in nodes) if (n.isActive) n.id: n};
    var cursorId = parentId;
    while (cursorId != null) {
      final node = byId[cursorId];
      if (node == null) break;
      if (node.hasChildren && node.samePrice && node.commonPrice != null) {
        return node;
      }
      cursorId = node.parentId;
    }
    return null;
  }

  /// Pure helper: finds the nearest ancestor branch with `sameVisuals == true`.
  static ServiceNode? inheritedVisualsAncestor(
    List<ServiceNode> nodes,
    String? parentId,
  ) {
    final byId = {for (final n in nodes) if (n.isActive) n.id: n};
    var cursorId = parentId;
    while (cursorId != null) {
      final node = byId[cursorId];
      if (node == null) break;
      if (node.hasChildren && node.sameVisuals) {
        return node;
      }
      cursorId = node.parentId;
    }
    return null;
  }

  /// Pure helper: resolves effective images for a node (mirroring pricing).
  /// Returns images owned by the nearest `sameVisuals == true` ancestor, else
  /// the node's own images, sorted by `sortOrder`.
  static List<ServiceNodeImage> effectiveImages(
    List<ServiceNode> nodes,
    List<ServiceNodeImage> allImages,
    ServiceNode node,
  ) {
    final inherited = inheritedVisualsAncestor(nodes, node.parentId);
    final sourceId = inherited?.id ?? node.id;
    return allImages
        .where((i) => i.serviceNodeId == sourceId)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// Pure helper: resolves effective price for a leaf.
  static int? effectivePrice(List<ServiceNode> nodes, ServiceNode node) {
    final inherited = inheritedPriceAncestor(nodes, node.parentId);
    if (inherited != null) return inherited.commonPrice;
    return node.isLeaf ? node.ownPrice : (node.samePrice ? node.commonPrice : null);
  }

  /// Pure helper: resolves `[best, worst]` duration in minutes for a leaf.
  static DurationRange? durationRange(ServiceNode leaf) {
    if (!leaf.isLeaf || leaf.timeType == null) return null;
    if (leaf.timeType == ServiceTimeType.fixed) {
      final d = leaf.durationMin;
      if (d == null || d <= 0) return null;
      return DurationRange(bestMin: d, worstMin: d);
    }
    final min = leaf.minMin;
    final max = leaf.maxMin;
    if (min == null || max == null || min <= 0 || max < min) return null;
    return DurationRange(bestMin: min, worstMin: max + leaf.bufferMin);
  }

  /// Pure helper: breadcrumb path like `Hair › Men › Fade Cut`.
  static String fullPath(List<ServiceNode> nodes, String nodeId) {
    final byId = {for (final n in nodes) if (n.isActive) n.id: n};
    final parts = <String>[];
    String? cursor = nodeId;
    while (cursor != null) {
      final node = byId[cursor];
      if (node == null) break;
      parts.add(node.name);
      cursor = node.parentId;
    }
    return parts.reversed.join(' › ');
  }

  Future<ServiceNode> saveNode({
    String? existingId,
    required String businessId,
    required String? parentId,
    required String name,
    required bool hasChildren,
    required bool samePrice,
    bool sameVisuals = false,
    int? commonPrice,
    int? ownPrice,
    ServiceTimeType? timeType,
    int? durationMin,
    int? minMin,
    int? maxMin,
    int bufferMin = 0,
  }) async {
    final nameErr = Validators.requiredText(name, 'Service name');
    if (nameErr != null) throw ServiceTreeException(nameErr);

    final activeNodes = await _db.getServiceNodes();
    final normalized = Validators.normalizeName(name);
    final duplicateSibling = activeNodes.any(
      (n) =>
          n.parentId == parentId &&
          n.id != existingId &&
          Validators.normalizeName(n.name) == normalized,
    );
    if (duplicateSibling) {
      throw ServiceTreeException(
        'Another item named "${name.trim()}" already exists here.',
      );
    }

    if (existingId != null && !hasChildren) {
      final activeKids = childrenOf(activeNodes, existingId);
      if (activeKids.isNotEmpty) {
        throw ServiceTreeException(
          'Cannot switch to a final item while it still has subcategories.',
        );
      }
    }

    final inherited = inheritedPriceAncestor(activeNodes, parentId);
    final inheritedVisuals = inheritedVisualsAncestor(activeNodes, parentId);

    if (hasChildren) {
      if (samePrice && (commonPrice == null || commonPrice <= 0)) {
        throw ServiceTreeException('Common price must be greater than 0.');
      }
    } else {
      if (inherited == null && (ownPrice == null || ownPrice <= 0)) {
        throw ServiceTreeException('Price must be greater than 0.');
      }
      if (timeType == null) {
        throw ServiceTreeException('Select a fixed or dynamic time rule.');
      }
      if (timeType == ServiceTimeType.fixed) {
        if (durationMin == null || durationMin <= 0) {
          throw ServiceTreeException('Duration must be greater than 0 minutes.');
        }
        if (bufferMin < 0) {
          throw ServiceTreeException('Buffer time cannot be negative.');
        }
      } else {
        if (minMin == null || minMin <= 0) {
          throw ServiceTreeException('Minimum time must be greater than 0.');
        }
        if (maxMin == null || maxMin < minMin) {
          throw ServiceTreeException(
            'Maximum time must be greater than or equal to minimum time.',
          );
        }
        if (bufferMin < 0) {
          throw ServiceTreeException('Buffer time cannot be negative.');
        }
      }
    }

    final existingSiblings = childrenOf(activeNodes, parentId);
    final existingNode = existingId == null
        ? null
        : activeNodes.where((n) => n.id == existingId).firstOrNull;

    final node = ServiceNode(
      id: existingId ?? 'svc_${DateTime.now().microsecondsSinceEpoch}',
      businessId: businessId,
      parentId: parentId,
      name: name.trim(),
      hasChildren: hasChildren,
      samePrice: hasChildren ? samePrice : false,
      sameVisuals: hasChildren && inheritedVisuals == null ? sameVisuals : false,
      commonPrice: hasChildren && samePrice ? commonPrice : null,
      ownPrice: !hasChildren && inherited == null ? ownPrice : null,
      timeType: hasChildren ? null : timeType,
      durationMin: !hasChildren && timeType == ServiceTimeType.fixed
          ? durationMin
          : null,
      minMin: !hasChildren && timeType == ServiceTimeType.dynamicRange
          ? minMin
          : null,
      maxMin: !hasChildren && timeType == ServiceTimeType.dynamicRange
          ? maxMin
          : null,
      bufferMin: !hasChildren ? bufferMin : 0,
      sortOrder: existingNode?.sortOrder ?? existingSiblings.length,
      isActive: true,
    );

    await _db.saveServiceNode(node);
    return node;
  }

  /// Soft-deletes [nodeId] and all its descendants, and removes stale leaf
  /// permission rows referencing them.
  Future<void> softDeleteSubtree(String nodeId) async {
    final activeNodes = await _db.getServiceNodes();
    final toDelete = <ServiceNode>[];
    final stack = activeNodes.where((n) => n.id == nodeId).toList();
    final deleteIds = <String>{};

    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!deleteIds.add(current.id)) continue;
      toDelete.add(current.copyWith(isActive: false));
      stack.addAll(childrenOf(activeNodes, current.id));
    }

    if (toDelete.isEmpty) return;

    // E-007b: block deleting a service node currently used by waiting/active queue rows.
    final queue = await _db.getQueueCustomers();
    final inUse = queue.any(
      (c) =>
          (c.status == QueueStatus.waiting || c.status == QueueStatus.active) &&
          deleteIds.any(c.usesServiceNode),
    );
    if (inUse) {
      throw ServiceTreeException(
        'Cannot delete: an active or waiting customer is using this service.',
      );
    }

    await _db.saveServiceNodes(toDelete);
    await _db.removePermissionsForNodes(deleteIds);
    await _db.removeImagesForNodes(deleteIds);
  }
}
