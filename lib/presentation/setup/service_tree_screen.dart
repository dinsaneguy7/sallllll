import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/models/models.dart';
import '../../domain/services/service_tree_service.dart';
import '../widgets/service_image_thumbnail.dart';
import 'service_node_form_screen.dart';

class ServiceTreeScreen extends StatefulWidget {
  const ServiceTreeScreen({super.key});

  @override
  State<ServiceTreeScreen> createState() => _ServiceTreeScreenState();
}

class _ServiceTreeScreenState extends State<ServiceTreeScreen> {
  final List<String> _pathIds = [];

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final allNodes = controller.serviceNodes;
    final currentParentId = _pathIds.isEmpty ? null : _pathIds.last;
    final children = ServiceTreeService.childrenOf(allNodes, currentParentId);
    final inheritedAncestor =
        ServiceTreeService.inheritedPriceAncestor(allNodes, currentParentId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Service Tree'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.staff),
            child: const Text('Next: Staff'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ServiceNodeFormScreen(parentId: currentParentId),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(currentParentId == null ? 'Add Category' : 'Add Item'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BreadcrumbBar(
                  allNodes: allNodes,
                  pathIds: _pathIds,
                  onNavigate: (depth) {
                    setState(() {
                      if (depth < 0) {
                        _pathIds.clear();
                      } else {
                        _pathIds.removeRange(depth + 1, _pathIds.length);
                      }
                    });
                  },
                ),
                if (inheritedAncestor != null)
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF5F3),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFB5DDD6)),
                    ),
                    child: Text(
                      'Inherited common price: ${inheritedAncestor.commonPrice} (from "${inheritedAncestor.name}")',
                      style: const TextStyle(
                        color: Color(0xFF0F514B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                Expanded(
                  child: children.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              currentParentId == null
                                  ? 'No services yet. Tap "Add Category" to create a category or final service item.'
                                  : 'This category is empty. Tap "Add Item" to add a subcategory or final service item.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Color(0xFF5D6B65)),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                          itemCount: children.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final node = children[index];
                            final effectiveImgs =
                                ServiceTreeService.effectiveImages(
                              allNodes,
                              controller.serviceNodeImages,
                              node,
                            );
                            return _ServiceNodeTile(
                              node: node,
                              allNodes: allNodes,
                              thumbnailImage: effectiveImgs.isEmpty
                                  ? null
                                  : effectiveImgs.first,
                              imageCount: effectiveImgs.length,
                              onOpen: node.hasChildren
                                  ? () => setState(() => _pathIds.add(node.id))
                                  : null,
                              onEdit: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => ServiceNodeFormScreen(
                                      parentId: node.parentId,
                                      existingNode: node,
                                    ),
                                  ),
                                );
                              },
                              onDelete: () => _confirmDelete(context, node),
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

  Future<void> _confirmDelete(BuildContext context, ServiceNode node) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove service item?'),
        content: Text(
          node.hasChildren
              ? 'Remove "${node.name}" and all items inside it?'
              : 'Remove "${node.name}" from active services?',
        ),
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
    if (confirmed == true && context.mounted) {
      await AppScope.read(context).deleteServiceSubtree(node.id);
    }
  }
}

class _BreadcrumbBar extends StatelessWidget {
  const _BreadcrumbBar({
    required this.allNodes,
    required this.pathIds,
    required this.onNavigate,
  });

  final List<ServiceNode> allNodes;
  final List<String> pathIds;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final n in allNodes) n.id: n};
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Row(
        children: [
          ActionChip(
            label: const Text('All Services'),
            onPressed: () => onNavigate(-1),
          ),
          for (var i = 0; i < pathIds.length; i++) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.chevron_right, size: 18),
            ),
            ActionChip(
              label: Text(byId[pathIds[i]]?.name ?? 'Category'),
              onPressed: () => onNavigate(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServiceNodeTile extends StatelessWidget {
  const _ServiceNodeTile({
    required this.node,
    required this.allNodes,
    this.thumbnailImage,
    this.imageCount = 0,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final ServiceNode node;
  final List<ServiceNode> allNodes;
  final ServiceNodeImage? thumbnailImage;
  final int imageCount;
  final VoidCallback? onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    String subtitle;
    if (node.hasChildren) {
      final kids = ServiceTreeService.childrenOf(allNodes, node.id);
      final priceInfo = node.samePrice && node.commonPrice != null
          ? 'Same price: ${node.commonPrice}'
          : 'Individual prices';
      subtitle = 'Category • ${kids.length} child(ren) • $priceInfo';
    } else {
      final price = ServiceTreeService.effectivePrice(allNodes, node);
      final range = ServiceTreeService.durationRange(node);
      final inherited =
          ServiceTreeService.inheritedPriceAncestor(allNodes, node.parentId) !=
              null;
      subtitle = 'Final Item • Price: ${price ?? '-'}'
          '${inherited ? ' (inherited)' : ''}'
          ' • ${range?.formatLabel() ?? 'No duration'}';
    }
    if (imageCount > 0) {
      subtitle = '$subtitle • $imageCount img';
    }

    return Card(
      child: ListTile(
        leading: thumbnailImage != null
            ? ServiceImageThumbnail(
                image: thumbnailImage,
                width: 44,
                height: 44,
                borderRadius: 8,
              )
            : Icon(
                node.hasChildren
                    ? Icons.folder_outlined
                    : Icons.content_cut_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
        title: Text(
          node.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        onTap: onOpen,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remove',
              onPressed: onDelete,
            ),
            if (node.hasChildren) const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}
