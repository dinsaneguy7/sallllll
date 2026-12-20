import 'package:flutter/material.dart';

import '../../app/app.dart';
import '../../domain/models/models.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../widgets/service_image_thumbnail.dart';

/// Touch-friendly offline Customer Kiosk (no face scan, no camera, no payment).
/// Supports:
/// - New Walk-In registration: required Name (E-002) -> Service Tree drill-down
///   with [ServiceImageThumbnail] -> optional Preferred Staff -> Token Ticket (`T-XXX`).
/// - Change Service (E-004) for currently waiting customers.
class CustomerKioskScreen extends StatefulWidget {
  const CustomerKioskScreen({super.key, this.initialCustomerIdForChange});

  /// When provided, opens directly in Change Service mode for that waiting customer.
  final String? initialCustomerIdForChange;

  @override
  State<CustomerKioskScreen> createState() => _CustomerKioskScreenState();
}

class _CustomerKioskScreenState extends State<CustomerKioskScreen> {
  final _nameController = TextEditingController();
  int _mode = 0; // 0 = New Walk-In, 1 = Change Service
  final List<ServiceNode> _breadcrumb = [];
  ServiceNode? _selectedLeaf;
  String? _preferredStaffId; // null = Anyone
  String? _changeCustomerId;
  QueueCustomer? _lastTicket;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomerIdForChange != null) {
      _mode = 1;
      _changeCustomerId = widget.initialCustomerIdForChange;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String? get _currentParentId =>
      _breadcrumb.isEmpty ? null : _breadcrumb.last.id;

  void _resetFlow() {
    setState(() {
      _nameController.clear();
      _breadcrumb.clear();
      _selectedLeaf = null;
      _preferredStaffId = null;
      _lastTicket = null;
      _errorText = null;
    });
  }

  void _onTapNode(ServiceNode node) {
    setState(() {
      _errorText = null;
      if (node.hasChildren) {
        _breadcrumb.add(node);
        _selectedLeaf = null;
        _preferredStaffId = null;
      } else {
        _selectedLeaf = node;
        _preferredStaffId = null;
      }
    });
  }

  Future<void> _submitWalkIn(AppController controller) async {
    final leaf = _selectedLeaf;
    if (leaf == null) {
      setState(() => _errorText = 'Please select a final service item.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final customer = await controller.registerCustomer(
        name: _nameController.text,
        serviceNodeId: leaf.id,
        preferredStaffId: _preferredStaffId,
      );
      if (!mounted) return;
      setState(() {
        _lastTicket = customer;
        _submitting = false;
      });
    } on QueueException catch (e) {
      setState(() {
        _errorText = e.message;
        _submitting = false;
      });
    }
  }

  Future<void> _submitChangeService(AppController controller) async {
    final customerId = _changeCustomerId;
    final leaf = _selectedLeaf;
    if (customerId == null) {
      setState(() => _errorText = 'Please select a waiting token first.');
      return;
    }
    if (leaf == null) {
      setState(() => _errorText = 'Please choose the new service item.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final updated = await controller.changeCustomerService(
        customerId: customerId,
        newServiceNodeId: leaf.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Updated ${updated.tokenCode} (${updated.name}) service successfully.',
          ),
        ),
      );
      setState(() {
        _lastTicket = updated;
        _submitting = false;
      });
    } on QueueException catch (e) {
      setState(() {
        _errorText = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final business = controller.business;
    final now = DateTime.now();
    final snapshot = controller.queueSnapshot(now);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          business == null ? 'Customer Kiosk' : '${business.name} • Kiosk',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Wrap(
                  spacing: 10,
                  children: [
                    ChoiceChip(
                      label: const Text('New Walk-In'),
                      selected: _mode == 0,
                      onSelected: (_) {
                        setState(() {
                          _mode = 0;
                          _lastTicket = null;
                          _selectedLeaf = null;
                          _breadcrumb.clear();
                          _errorText = null;
                        });
                      },
                    ),
                    ChoiceChip(
                      label: const Text('Change Service'),
                      selected: _mode == 1,
                      onSelected: (_) {
                        setState(() {
                          _mode = 1;
                          _lastTicket = null;
                          _selectedLeaf = null;
                          _breadcrumb.clear();
                          _errorText = null;
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_lastTicket != null)
                  _TokenTicketCard(
                    customer: _lastTicket!,
                    controller: controller,
                    snapshot: snapshot,
                    onDone: _resetFlow,
                  )
                else if (_mode == 0)
                  _buildNewWalkInFlow(controller, now)
                else
                  _buildChangeServiceFlow(controller, snapshot),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNewWalkInFlow(AppController controller, DateTime now) {
    final allNodes = controller.serviceNodes;
    final allImages = controller.serviceNodeImages;
    final children = ServiceTreeService.childrenOf(allNodes, _currentParentId);
    final leaf = _selectedLeaf;
    final eligibleStaff = leaf == null
        ? const <Staff>[]
        : QueueEngine.eligiblePresentStaffForLeaf(
            business: controller.business,
            staffList: controller.staffList,
            allNodes: allNodes,
            allPermissions: controller.permissions,
            leafNodeId: leaf.id,
            now: now,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. Your Name',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Customer Name *',
                    hintText: 'Enter your name',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '2. Choose a Service',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                _buildBreadcrumbBar(),
                const SizedBox(height: 10),
                if (children.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No services available here.',
                      style: TextStyle(color: Color(0xFF6B7772)),
                    ),
                  )
                else
                  ...children.map((node) {
                    final imgs = ServiceTreeService.effectiveImages(
                      allNodes,
                      allImages,
                      node,
                    );
                    final thumb = imgs.isEmpty ? null : imgs.first;
                    final isSelected = _selectedLeaf?.id == node.id;
                    final price =
                        ServiceTreeService.effectivePrice(allNodes, node);
                    final range = node.isLeaf
                        ? ServiceTreeService.durationRange(node)
                        : null;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _onTapNode(node),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFEAF5F3)
                                : const Color(0xFFF9FBFA),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF0F766E)
                                  : const Color(0xFFDCE4E0),
                              width: isSelected ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              ServiceImageThumbnail(
                                image: thumb,
                                width: 52,
                                height: 52,
                                borderRadius: 10,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      node.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      node.hasChildren
                                          ? 'Tap to open category'
                                          : 'Price: ${price ?? '-'} • ${range?.formatLabel() ?? '-'}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF52605A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                node.hasChildren
                                    ? Icons.chevron_right_rounded
                                    : (isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined),
                                color: isSelected
                                    ? const Color(0xFF0F766E)
                                    : const Color(0xFF7B8782),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        if (leaf != null) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '3. Preferred Staff (Optional)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Anyone (Fastest)'),
                        selected: _preferredStaffId == null,
                        onSelected: (_) =>
                            setState(() => _preferredStaffId = null),
                      ),
                      ...eligibleStaff.map(
                        (s) => ChoiceChip(
                          label: Text(s.name),
                          selected: _preferredStaffId == s.id,
                          onSelected: (_) =>
                              setState(() => _preferredStaffId = s.id),
                        ),
                      ),
                    ],
                  ),
                  if (eligibleStaff.isEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'No eligible staff are currently checked in for this service. You can still join the queue.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFB54708),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (_errorText != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorText!,
            style: const TextStyle(
              color: Color(0xFFB42318),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _submitting ? null : () => _submitWalkIn(controller),
          icon: const Icon(Icons.confirmation_number_rounded),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text('Get My Token'),
          ),
        ),
      ],
    );
  }

  Widget _buildChangeServiceFlow(
    AppController controller,
    QueueSnapshot snapshot,
  ) {
    final waiting = snapshot.waitingCustomers;
    final allNodes = controller.serviceNodes;
    final allImages = controller.serviceNodeImages;
    final children = ServiceTreeService.childrenOf(allNodes, _currentParentId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. Select Waiting Token',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                if (waiting.isEmpty)
                  const Text(
                    'No customers are currently waiting in today\'s queue.',
                    style: TextStyle(color: Color(0xFF6B7772)),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: waiting.any((c) => c.id == _changeCustomerId)
                        ? _changeCustomerId
                        : null,
                    decoration:
                        const InputDecoration(labelText: 'Waiting Customer'),
                    items: waiting
                        .map(
                          (c) => DropdownMenuItem<String>(
                            value: c.id,
                            child: Text(
                              '${c.tokenCode} • ${c.name} (${ServiceTreeService.fullPath(allNodes, c.serviceNodeId)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setState(() => _changeCustomerId = val),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '2. Select New Service',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'If your preferred staff cannot perform the new service, preference resets to Anyone automatically.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF52605A)),
                ),
                const SizedBox(height: 10),
                _buildBreadcrumbBar(),
                const SizedBox(height: 10),
                ...children.map((node) {
                  final imgs = ServiceTreeService.effectiveImages(
                    allNodes,
                    allImages,
                    node,
                  );
                  final thumb = imgs.isEmpty ? null : imgs.first;
                  final isSelected = _selectedLeaf?.id == node.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isSelected
                              ? const Color(0xFF0F766E)
                              : const Color(0xFFDCE4E0),
                        ),
                      ),
                      tileColor: isSelected
                          ? const Color(0xFFEAF5F3)
                          : const Color(0xFFF9FBFA),
                      leading: ServiceImageThumbnail(
                        image: thumb,
                        width: 44,
                        height: 44,
                      ),
                      title: Text(node.name),
                      subtitle: Text(
                        node.hasChildren ? 'Category' : 'Final service item',
                      ),
                      trailing: Icon(
                        node.hasChildren
                            ? Icons.chevron_right_rounded
                            : (isSelected
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined),
                      ),
                      onTap: () => _onTapNode(node),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorText!,
            style: const TextStyle(
              color: Color(0xFFB42318),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: (_submitting || waiting.isEmpty)
              ? null
              : () => _submitChangeService(controller),
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text('Update Service'),
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbBar() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ActionChip(
          label: const Text('All'),
          onPressed: () {
            setState(() {
              _breadcrumb.clear();
              _selectedLeaf = null;
            });
          },
        ),
        for (var i = 0; i < _breadcrumb.length; i++) ...[
          const Icon(Icons.chevron_right_rounded, size: 18),
          ActionChip(
            label: Text(_breadcrumb[i].name),
            onPressed: () {
              setState(() {
                _breadcrumb.removeRange(i + 1, _breadcrumb.length);
                _selectedLeaf = null;
              });
            },
          ),
        ],
      ],
    );
  }
}

class _TokenTicketCard extends StatelessWidget {
  const _TokenTicketCard({
    required this.customer,
    required this.controller,
    required this.snapshot,
    required this.onDone,
  });

  final QueueCustomer customer;
  final AppController controller;
  final QueueSnapshot snapshot;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final est = snapshot.estimates[customer.id];
    final path = ServiceTreeService.fullPath(
      controller.serviceNodes,
      customer.serviceNodeId,
    );
    final etaText = est == null || est.status == QueueEtaStatus.noEligibleStaff
        ? 'Waiting for eligible staff'
        : '${QueueEngine.formatHHMM(est.bestAt!)} – ${QueueEngine.formatHHMM(est.worstAt!)}';

    return Card(
      color: const Color(0xFFEAF5F3),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF0F766E),
              size: 48,
            ),
            const SizedBox(height: 10),
            Text(
              customer.tokenCode,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F514B),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              customer.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(path, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            if (est != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  Chip(label: Text('#${est.queuePosition} in queue')),
                  Chip(label: Text(est.statusBadge)),
                  Chip(label: Text('ETA: $etaText')),
                ],
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onDone,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Text('Register Another Customer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
