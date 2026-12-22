import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../domain/models/models.dart';
import '../../domain/services/service_tree_service.dart';
import '../../domain/services/staff_service.dart';

class StaffServiceLinkScreen extends StatefulWidget {
  const StaffServiceLinkScreen({super.key, required this.staff});

  final Staff staff;

  @override
  State<StaffServiceLinkScreen> createState() => _StaffServiceLinkScreenState();
}

class _StaffServiceLinkScreenState extends State<StaffServiceLinkScreen> {
  final Set<String> _selectedLeafIds = {};
  bool _initialized = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final controller = AppScope.read(context);
    _selectedLeafIds.addAll(
      StaffService.effectiveLeafIdsForStaff(
        staff: widget.staff,
        allNodes: controller.serviceNodes,
        allPermissions: controller.permissions,
      ),
    );
    _initialized = true;
  }

  void _toggleNode(List<ServiceNode> allNodes, ServiceNode node) {
    final leaves = ServiceTreeService.descendantLeaves(allNodes, node.id);
    final state = StaffService.nodeTriState(
      allNodes: allNodes,
      nodeId: node.id,
      selectedLeafIds: _selectedLeafIds,
    );
    setState(() {
      if (state == TriState.checked) {
        for (final leaf in leaves) {
          _selectedLeafIds.remove(leaf.id);
        }
      } else {
        for (final leaf in leaves) {
          _selectedLeafIds.add(leaf.id);
        }
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await AppScope.read(context).saveStaffLeafPermissions(
      staffId: widget.staff.id,
      selectedLeafIds: _selectedLeafIds,
    );
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final allNodes = AppScope.of(context).serviceNodes;
    final roots = ServiceTreeService.childrenOf(allNodes, null);

    return Scaffold(
      appBar: AppBar(title: Text('Assign Services: ${widget.staff.name}')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _saving
                    ? 'Saving...'
                    : 'Save ${_selectedLeafIds.length} Leaf Service(s)',
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: roots.isEmpty
                ? const Center(
                    child: Text(
                      'No services created yet. Add services first.',
                      style: TextStyle(color: Color(0xFF5D6B65)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: _buildTreeRows(allNodes, roots, 0),
                  ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildTreeRows(
    List<ServiceNode> allNodes,
    List<ServiceNode> nodes,
    int depth,
  ) {
    final widgets = <Widget>[];
    for (final node in nodes) {
      final state = StaffService.nodeTriState(
        allNodes: allNodes,
        nodeId: node.id,
        selectedLeafIds: _selectedLeafIds,
      );
      final checkboxValue = state == TriState.checked
          ? true
          : (state == TriState.mixed ? null : false);
      final leaves = ServiceTreeService.descendantLeaves(allNodes, node.id);

      widgets.add(
        Padding(
          padding: EdgeInsets.only(left: depth * 20.0),
          child: CheckboxListTile(
            tristate: node.hasChildren,
            controlAffinity: ListTileControlAffinity.leading,
            value: checkboxValue,
            onChanged: node.hasChildren && leaves.isEmpty
                ? null
                : (_) => _toggleNode(allNodes, node),
            title: Text(
              node.name,
              style: TextStyle(
                fontWeight: node.hasChildren ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            subtitle: node.hasChildren
                ? Text('${leaves.length} final item(s)')
                : Text(
                    'Price: ${ServiceTreeService.effectivePrice(allNodes, node) ?? '-'} • ${ServiceTreeService.durationRange(node)?.formatLabel() ?? '-'}',
                  ),
          ),
        ),
      );

      if (node.hasChildren) {
        final children = ServiceTreeService.childrenOf(allNodes, node.id);
        widgets.addAll(_buildTreeRows(allNodes, children, depth + 1));
      }
    }
    return widgets;
  }
}
