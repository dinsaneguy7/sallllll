import 'package:flutter/material.dart';

import '../../app/app.dart';
import '../../domain/models/models.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../widgets/service_image_thumbnail.dart';

/// Touch-friendly offline Customer Kiosk (`v1.3`):
/// - New Walk-In: Name -> select 1 or more services -> choose staff **per service**
///   with live busy / minimum wait time / projected queue number preview -> Token (`T-XXX`).
/// - Edit Booking: load any waiting customer, edit name, add/remove services,
///   switch preferred staff per service, and immediately recalculate ETAs.
class CustomerKioskScreen extends StatefulWidget {
  const CustomerKioskScreen({super.key, this.initialCustomerIdForChange});

  /// When provided, opens directly in Edit Booking mode for that waiting customer.
  final String? initialCustomerIdForChange;

  @override
  State<CustomerKioskScreen> createState() => _CustomerKioskScreenState();
}

class _CustomerKioskScreenState extends State<CustomerKioskScreen> {
  final _nameController = TextEditingController();
  int _mode = 0; // 0 = New Walk-In, 1 = Edit Booking
  final List<ServiceNode> _breadcrumb = [];
  final List<QueueServiceSelection> _selections = [];
  String? _editCustomerId;
  bool _loadedEditCustomer = false;
  QueueCustomer? _lastTicket;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomerIdForChange != null) {
      _mode = 1;
      _editCustomerId = widget.initialCustomerIdForChange;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mode == 1 && _editCustomerId != null && !_loadedEditCustomer) {
      final controller = AppScope.of(context);
      final match = controller.queueCustomers
          .where((c) => c.id == _editCustomerId)
          .firstOrNull;
      if (match != null) {
        _hydrateFromCustomer(match);
      }
      _loadedEditCustomer = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String? get _currentParentId =>
      _breadcrumb.isEmpty ? null : _breadcrumb.last.id;

  void _hydrateFromCustomer(QueueCustomer customer) {
    _nameController.text = customer.name;
    _selections
      ..clear()
      ..addAll(customer.effectiveServiceSelections.map(
        (s) => QueueServiceSelection(
          serviceNodeId: s.serviceNodeId,
          preferredStaffId: s.preferredStaffId,
        ),
      ));
    _breadcrumb.clear();
    _errorText = null;
  }

  void _resetToNewWalkIn() {
    setState(() {
      _mode = 0;
      _editCustomerId = null;
      _loadedEditCustomer = false;
      _nameController.clear();
      _breadcrumb.clear();
      _selections.clear();
      _lastTicket = null;
      _errorText = null;
    });
  }

  void _switchMode(int mode, AppController controller) {
    setState(() {
      _mode = mode;
      _lastTicket = null;
      _breadcrumb.clear();
      _errorText = null;
      if (mode == 0) {
        _editCustomerId = null;
        _loadedEditCustomer = false;
        _nameController.clear();
        _selections.clear();
      } else if (_editCustomerId != null) {
        final match = controller.queueCustomers
            .where((c) => c.id == _editCustomerId)
            .firstOrNull;
        if (match != null) _hydrateFromCustomer(match);
      } else {
        _nameController.clear();
        _selections.clear();
      }
    });
  }

  void _onTapTreeNode(ServiceNode node) {
    setState(() {
      _errorText = null;
      if (node.hasChildren) {
        _breadcrumb.add(node);
        return;
      }
      final existingIdx =
          _selections.indexWhere((s) => s.serviceNodeId == node.id);
      if (existingIdx >= 0) {
        _selections.removeAt(existingIdx);
      } else {
        _selections.add(QueueServiceSelection(serviceNodeId: node.id));
      }
    });
  }

  void _removeServiceAt(int index) {
    setState(() {
      _errorText = null;
      _selections.removeAt(index);
    });
  }

  void _setStaffForService(int index, String? staffId) {
    setState(() {
      _errorText = null;
      final current = _selections[index];
      _selections[index] = QueueServiceSelection(
        serviceNodeId: current.serviceNodeId,
        preferredStaffId: staffId,
      );
    });
  }

  Future<void> _submitWalkIn(AppController controller) async {
    if (_selections.isEmpty) {
      setState(() => _errorText = 'Please select at least one service.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final customer = await controller.registerCustomer(
        name: _nameController.text,
        serviceSelections: List<QueueServiceSelection>.from(_selections),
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

  Future<void> _submitEditBooking(AppController controller) async {
    final customerId = _editCustomerId;
    if (customerId == null) {
      setState(() => _errorText = 'Please select a waiting customer first.');
      return;
    }
    if (_selections.isEmpty) {
      setState(
        () => _errorText =
            'Please keep at least one service (or mark customer Left from the dashboard).',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final updated = await controller.updateCustomer(
        customerId: customerId,
        newName: _nameController.text,
        newSelections: List<QueueServiceSelection>.from(_selections),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Updated ${updated.tokenCode} (${updated.name}) successfully.',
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
    final isEdit = _mode == 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          business == null
              ? (isEdit ? 'Edit Booking' : 'Customer Kiosk')
              : '${business.name} • ${isEdit ? 'Edit Booking' : 'Kiosk'}',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Wrap(
                  spacing: 10,
                  children: [
                    ChoiceChip(
                      label: const Text('New Customer'),
                      selected: _mode == 0,
                      onSelected: (_) => _switchMode(0, controller),
                    ),
                    ChoiceChip(
                      label: const Text('Edit Booking'),
                      selected: _mode == 1,
                      onSelected: (_) => _switchMode(1, controller),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_lastTicket != null)
                  _TokenTicketCard(
                    customer: _lastTicket!,
                    controller: controller,
                    snapshot: snapshot,
                    onEditAgain: () {
                      final cust = _lastTicket!;
                      setState(() {
                        _mode = 1;
                        _editCustomerId = cust.id;
                        _loadedEditCustomer = true;
                        _lastTicket = null;
                        _hydrateFromCustomer(cust);
                      });
                    },
                    onDone: _resetToNewWalkIn,
                  )
                else
                  _buildBookingForm(
                    controller: controller,
                    snapshot: snapshot,
                    now: now,
                    isEdit: isEdit,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookingForm({
    required AppController controller,
    required QueueSnapshot snapshot,
    required DateTime now,
    required bool isEdit,
  }) {
    final allNodes = controller.serviceNodes;
    final allImages = controller.serviceNodeImages;
    final children = ServiceTreeService.childrenOf(allNodes, _currentParentId);
    final waiting = snapshot.waitingCustomers;
    final excludeId = isEdit ? _editCustomerId : null;

    var totalBest = 0;
    var totalWorst = 0;
    for (final sel in _selections) {
      final node = allNodes.where((n) => n.id == sel.serviceNodeId).firstOrNull;
      if (node != null) {
        final range = ServiceTreeService.durationRange(node);
        totalBest += range?.bestMin ?? 0;
        totalWorst += range?.worstMin ?? 0;
      }
    }
    final durationSummary = _selections.isEmpty
        ? null
        : (totalBest == totalWorst
            ? '$totalBest min'
            : '$totalBest–$totalWorst min');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isEdit) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Select Waiting Customer',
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
                      initialValue:
                          waiting.any((c) => c.id == _editCustomerId)
                              ? _editCustomerId
                              : null,
                      decoration:
                          const InputDecoration(labelText: 'Waiting Token'),
                      items: waiting.map((c) {
                        final count = c.effectiveServiceSelections.length;
                        return DropdownMenuItem<String>(
                          value: c.id,
                          child: Text(
                            '${c.tokenCode} • ${c.name} ($count ${count == 1 ? 'service' : 'services'})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final match =
                            waiting.where((c) => c.id == val).firstOrNull;
                        if (match == null) return;
                        setState(() {
                          _editCustomerId = val;
                          _loadedEditCustomer = true;
                          _hydrateFromCustomer(match);
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Step 1: Customer Name
        if (!isEdit || _editCustomerId != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEdit ? '1. Customer Name' : '1. Your Name',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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

          // Step 2: Selected Services + Per-Service Staff Selection
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '2. Selected Services & Staff (${_selections.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (durationSummary != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF5F3),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Est. $durationSummary',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F514B),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_selections.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FBFA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFDCE4E0)),
                      ),
                      child: const Text(
                        'Tap any service below to add it. You can choose multiple services and pick a staff member for each one.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF52605A),
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < _selections.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _SelectedServiceStaffCard(
                        selection: _selections[i],
                        controller: controller,
                        now: now,
                        excludeCustomerId: excludeId,
                        onRemove: () => _removeServiceAt(i),
                        onSelectStaff: (staffId) =>
                            _setStaffForService(i, staffId),
                      ),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Step 3: Browse & Add Services from Tree
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEdit
                        ? '3. Add or Remove Services'
                        : '3. Choose Services (Tap to Add)',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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
                      final isSelected = _selections
                          .any((s) => s.serviceNodeId == node.id);
                      final price =
                          ServiceTreeService.effectivePrice(allNodes, node);
                      final range = node.isLeaf
                          ? ServiceTreeService.durationRange(node)
                          : null;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _onTapTreeNode(node),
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
                                  width: 50,
                                  height: 50,
                                  borderRadius: 10,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                if (!node.hasChildren && isSelected)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F766E),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Added',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                Icon(
                                  node.hasChildren
                                      ? Icons.chevron_right_rounded
                                      : (isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons.add_circle_outline_rounded),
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
          onPressed: (_submitting || (isEdit && _editCustomerId == null))
              ? null
              : () => isEdit
                  ? _submitEditBooking(controller)
                  : _submitWalkIn(controller),
          icon: Icon(
            isEdit ? Icons.save_rounded : Icons.confirmation_number_rounded,
          ),
          label: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(isEdit ? 'Save Changes' : 'Get My Token'),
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
          onPressed: () => setState(() => _breadcrumb.clear()),
        ),
        for (var i = 0; i < _breadcrumb.length; i++) ...[
          const Icon(Icons.chevron_right_rounded, size: 18),
          ActionChip(
            label: Text(_breadcrumb[i].name),
            onPressed: () => setState(
              () => _breadcrumb.removeRange(i + 1, _breadcrumb.length),
            ),
          ),
        ],
      ],
    );
  }
}

class _SelectedServiceStaffCard extends StatelessWidget {
  const _SelectedServiceStaffCard({
    required this.selection,
    required this.controller,
    required this.now,
    required this.excludeCustomerId,
    required this.onRemove,
    required this.onSelectStaff,
  });

  final QueueServiceSelection selection;
  final AppController controller;
  final DateTime now;
  final String? excludeCustomerId;
  final VoidCallback onRemove;
  final ValueChanged<String?> onSelectStaff;

  @override
  Widget build(BuildContext context) {
    final allNodes = controller.serviceNodes;
    final node =
        allNodes.where((n) => n.id == selection.serviceNodeId).firstOrNull;
    final path =
        ServiceTreeService.fullPath(allNodes, selection.serviceNodeId);
    final price = node == null
        ? null
        : ServiceTreeService.effectivePrice(allNodes, node);
    final range = node == null ? null : ServiceTreeService.durationRange(node);
    final imgs = node == null
        ? const <ServiceNodeImage>[]
        : ServiceTreeService.effectiveImages(
            allNodes,
            controller.serviceNodeImages,
            node,
          );
    final thumb = imgs.isEmpty ? null : imgs.first;

    final previews = QueueEngine.staffQueuePreviewsForLeaf(
      business: controller.business,
      staffList: controller.staffList,
      allNodes: allNodes,
      allPermissions: controller.permissions,
      customers: controller.queueCustomers,
      leafNodeId: selection.serviceNodeId,
      now: now,
      excludeCustomerId: excludeCustomerId,
    );

    final fastest = previews.isEmpty ? null : previews.first;
    final anyoneSub = fastest == null
        ? 'No staff checked in'
        : fastest.shortAvailabilityLabel;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCCE0DA), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ServiceImageThumbnail(
                image: thumb,
                width: 44,
                height: 44,
                borderRadius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      node?.name ?? 'Service',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      [
                        path,
                        if (price != null) 'Price: $price',
                        if (range != null) range.formatLabel(),
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF52605A),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove service',
                onPressed: onRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: Color(0xFFB42318),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Choose staff for this service:',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF33413C),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StaffOptionTile(
                title: 'Anyone (Fastest)',
                subtitle: anyoneSub,
                dotColor: fastest == null
                    ? const Color(0xFFB54708)
                    : (fastest.isBusy
                        ? const Color(0xFF2563EB)
                        : const Color(0xFF059669)),
                selected: selection.preferredStaffId == null,
                onTap: () => onSelectStaff(null),
              ),
              for (final p in previews)
                _StaffOptionTile(
                  title: p.staff.name,
                  subtitle: p.shortAvailabilityLabel,
                  dotColor: p.isRunningLate
                      ? const Color(0xFFDC2626)
                      : (p.isBusy
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF059669)),
                  selected: selection.preferredStaffId == p.staff.id,
                  onTap: () => onSelectStaff(p.staff.id),
                ),
            ],
          ),
          if (previews.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'No eligible staff are currently checked in for this service. You can still join the queue.',
              style: TextStyle(fontSize: 11.5, color: Color(0xFFB54708)),
            ),
          ],
        ],
      ),
    );
  }
}

class _StaffOptionTile extends StatelessWidget {
  const _StaffOptionTile({
    required this.title,
    required this.subtitle,
    required this.dotColor,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Color dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 145),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEAF5F3) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? const Color(0xFF0F766E)
                : const Color(0xFFD5DFDC),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? const Color(0xFF0F514B)
                        : const Color(0xFF1F2937),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF52605A),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TokenTicketCard extends StatelessWidget {
  const _TokenTicketCard({
    required this.customer,
    required this.controller,
    required this.snapshot,
    required this.onEditAgain,
    required this.onDone,
  });

  final QueueCustomer customer;
  final AppController controller;
  final QueueSnapshot snapshot;
  final VoidCallback onEditAgain;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final est = snapshot.estimates[customer.id];
    final staffById = {for (final s in controller.staffList) s.id: s};
    final etaText = est == null || est.status == QueueEtaStatus.noEligibleStaff
        ? 'Waiting for eligible staff'
        : '${QueueEngine.formatHHMM(est.bestAt!)} – ${QueueEngine.formatHHMM(est.worstAt!)}';
    final selections = customer.effectiveServiceSelections;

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
            const SizedBox(height: 12),
            for (var i = 0; i < selections.length; i++) ...[
              Builder(builder: (_) {
                final sel = selections[i];
                final path = ServiceTreeService.fullPath(
                  controller.serviceNodes,
                  sel.serviceNodeId,
                );
                final selEst = (est != null && i < est.selectionEstimates.length)
                    ? est.selectionEstimates[i]
                    : null;
                final staffLabel = sel.preferredStaffId != null
                    ? (staffById[sel.preferredStaffId]?.name ?? 'Preferred')
                    : (selEst?.staffId != null
                        ? '${staffById[selEst!.staffId]?.name ?? 'Staff'} (Auto)'
                        : 'Anyone');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '$path  •  $staffLabel',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }),
            ],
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
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onEditAgain,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit Services / Staff'),
                ),
                FilledButton(
                  onPressed: onDone,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Text('Register Another Customer'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
