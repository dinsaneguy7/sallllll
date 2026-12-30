import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../domain/models/models.dart';
import '../../domain/services/app_controller.dart';
import '../../domain/services/queue_engine.dart';
import '../../domain/services/service_tree_service.dart';
import '../widgets/customer_avatar.dart';
import '../widgets/service_image_thumbnail.dart';
import 'customer_camera_capture_screen.dart';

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
  String? _photoBase64;
  int _mode = 0; // 0 = New Walk-In, 1 = Edit Booking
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

  void _hydrateFromCustomer(QueueCustomer customer) {
    _nameController.text =
        customer.name == QueueEngine.defaultPhotoGuestName && customer.hasPhoto
            ? ''
            : customer.name;
    _photoBase64 = customer.photoBase64;
    _selections
      ..clear()
      ..addAll(customer.effectiveServiceSelections.map(
        (s) => QueueServiceSelection(
          serviceNodeId: s.serviceNodeId,
          preferredStaffId: s.preferredStaffId,
        ),
      ));
    _errorText = null;
  }

  void _goToDashboard() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.dashboard,
      (_) => false,
    );
  }

  void _switchMode(int mode, AppController controller) {
    setState(() {
      _mode = mode;
      _lastTicket = null;
      _errorText = null;
      if (mode == 0) {
        _editCustomerId = null;
        _loadedEditCustomer = false;
        _nameController.clear();
        _photoBase64 = null;
        _selections.clear();
      } else if (_editCustomerId != null) {
        final match = controller.queueCustomers
            .where((c) => c.id == _editCustomerId)
            .firstOrNull;
        if (match != null) _hydrateFromCustomer(match);
      } else {
        _nameController.clear();
        _photoBase64 = null;
        _selections.clear();
      }
    });
  }

  Future<void> _captureCustomerPhoto() async {
    final photo = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => const CustomerCameraCaptureScreen(),
      ),
    );
    if (!mounted || photo == null || photo.isEmpty) return;
    setState(() {
      _photoBase64 = photo;
      _errorText = null;
    });
  }

  Future<void> _onTapTreeNode({
    required ServiceNode node,
    required AppController controller,
    required DateTime now,
    required String? excludeCustomerId,
  }) async {
    if (node.hasChildren) return;
    final existingIdx =
        _selections.indexWhere((s) => s.serviceNodeId == node.id);
    final currentStaffId =
        existingIdx >= 0 ? _selections[existingIdx].preferredStaffId : null;

    final result = await _showStaffPickerSheet(
      context: context,
      node: node,
      controller: controller,
      now: now,
      excludeCustomerId: excludeCustomerId,
      isAlreadyAdded: existingIdx >= 0,
      currentStaffId: currentStaffId,
    );
    if (!mounted || result == null) return;

    setState(() {
      _errorText = null;
      final idx = _selections.indexWhere((s) => s.serviceNodeId == node.id);
      if (result.removed) {
        if (idx >= 0) _selections.removeAt(idx);
      } else if (idx >= 0) {
        _selections[idx] = QueueServiceSelection(
          serviceNodeId: node.id,
          preferredStaffId: result.staffId,
        );
      } else {
        _selections.add(QueueServiceSelection(
          serviceNodeId: node.id,
          preferredStaffId: result.staffId,
        ));
      }
    });
  }

  Future<({bool removed, String? staffId})?> _showStaffPickerSheet({
    required BuildContext context,
    required ServiceNode node,
    required AppController controller,
    required DateTime now,
    required String? excludeCustomerId,
    required bool isAlreadyAdded,
    required String? currentStaffId,
  }) {
    final allNodes = controller.serviceNodes;
    final path = ServiceTreeService.fullPath(allNodes, node.id);
    final price = ServiceTreeService.effectivePrice(allNodes, node);
    final range = ServiceTreeService.durationRange(node);
    final imgs = ServiceTreeService.effectiveImages(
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
      leafNodeId: node.id,
      now: now,
      excludeCustomerId: excludeCustomerId,
    );
    final fastest = previews.isEmpty ? null : previews.first;
    final anyoneSub = fastest == null
        ? 'No staff checked in'
        : fastest.shortAvailabilityLabel;

    return showModalBottomSheet<({bool removed, String? staffId})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.78,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ServiceImageThumbnail(
                      image: thumb,
                      width: 46,
                      height: 46,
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
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              path,
                              if (price != null) 'Price: $price',
                              if (range != null) range.formatLabel(),
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF52605A),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (isAlreadyAdded)
                      TextButton.icon(
                        onPressed: () => Navigator.pop(
                          ctx,
                          (removed: true, staffId: null),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFB42318),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Remove'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Pick staff for this service:',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F514B),
                  ),
                ),
                const SizedBox(height: 10),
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
                      selected: isAlreadyAdded && currentStaffId == null,
                      onTap: () => Navigator.pop(
                        ctx,
                        (removed: false, staffId: null),
                      ),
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
                        selected: isAlreadyAdded && currentStaffId == p.staff.id,
                        onTap: () => Navigator.pop(
                          ctx,
                          (removed: false, staffId: p.staff.id),
                        ),
                      ),
                  ],
                ),
                if (previews.isEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'No eligible staff are currently checked in for this service. Tap "Anyone (Fastest)" to still add it.',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB54708)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _removeServiceAt(int index) {
    setState(() {
      _errorText = null;
      _selections.removeAt(index);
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
        photoBase64: _photoBase64,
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
        photoBase64: _photoBase64,
        clearPhoto: _photoBase64 == null,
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

    final durationSummary = _computeDurationSummary(controller.serviceNodes);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          business == null
              ? (isEdit ? 'Edit Booking' : 'Customer Kiosk')
              : '${business.name} • ${isEdit ? 'Edit Booking' : 'Kiosk'}',
        ),
      ),
      bottomNavigationBar: _lastTicket != null
          ? null
          : _buildStickyConfirmBar(
              controller: controller,
              isEdit: isEdit,
              durationSummary: durationSummary,
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                _lastTicket != null ? 24 : 28,
              ),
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
                    onDone: _goToDashboard,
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

  String? _computeDurationSummary(List<ServiceNode> allNodes) {
    if (_selections.isEmpty) return null;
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
    return totalBest == totalWorst ? '$totalBest min' : '$totalBest–$totalWorst min';
  }

  Widget _buildStickyConfirmBar({
    required AppController controller,
    required bool isEdit,
    required String? durationSummary,
  }) {
    final disabled = _submitting || (isEdit && _editCustomerId == null);
    final count = _selections.length;
    final summaryText = count == 0
        ? 'Tap services to add'
        : '$count ${count == 1 ? 'service' : 'services'}${durationSummary != null ? ' • Est. $durationSummary' : ''}';

    return Material(
      elevation: 10,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFDCE4E0))),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorText != null) ...[
                      Text(
                        _errorText!,
                        style: const TextStyle(
                          color: Color(0xFFB42318),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                count == 0 ? 'No service selected' : 'Ready to confirm',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF52605A),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                summaryText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F514B),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: disabled
                              ? null
                              : () => isEdit
                                  ? _submitEditBooking(controller)
                                  : _submitWalkIn(controller),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(
                            isEdit
                                ? Icons.save_rounded
                                : Icons.confirmation_number_rounded,
                            size: 19,
                          ),
                          label: Text(
                            isEdit ? 'Save Changes' : 'Get My Token',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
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
    final waiting = snapshot.waitingCustomers;
    final excludeId = isEdit ? _editCustomerId : null;
    final durationSummary = _computeDurationSummary(allNodes);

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
                      isExpanded: true,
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

        // Step 1: Customer Name OR Simple Tap-to-Capture Photo (v1.9)
        if (!isEdit || _editCustomerId != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isEdit ? '1. Customer Name or Photo' : '1. Your Name or Photo',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_photoBase64 != null && _photoBase64!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF5F3),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF0F766E),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          CustomerAvatar(
                            photoBase64: _photoBase64,
                            size: 64,
                            borderRadius: 12,
                            label: _nameController.text.trim().isEmpty
                                ? QueueEngine.defaultPhotoGuestName
                                : _nameController.text.trim(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Photo saved',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F514B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'No need to type your name — you can go straight to picking services.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF475550),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton.icon(
                                      onPressed: _captureCustomerPhoto,
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.camera_alt_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Retake'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () =>
                                          setState(() => _photoBase64 = null),
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFB42318),
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Remove'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    FilledButton.tonalIcon(
                      onPressed: _captureCustomerPhoto,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFEAF5F3),
                        foregroundColor: const Color(0xFF0F514B),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Color(0xFF99CFC6)),
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt_rounded, size: 26),
                      label: const Text(
                        'Tap to Take Photo (No typing needed)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: Divider(color: Color(0xFFDCE4E0))),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'OR TYPE NAME',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF6B7772),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: Color(0xFFDCE4E0))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: (_photoBase64 != null &&
                              _photoBase64!.isNotEmpty)
                          ? 'Customer Name (Optional)'
                          : 'Customer Name (Optional if photo taken)',
                      hintText: 'Enter your name',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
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
                      if (i > 0) const SizedBox(height: 8),
                      Builder(builder: (_) {
                        final sel = _selections[i];
                        final node = allNodes
                            .where((n) => n.id == sel.serviceNodeId)
                            .firstOrNull;
                        final staffName = sel.preferredStaffId == null
                            ? 'Anyone (Fastest)'
                            : (controller.staffList
                                    .where((s) => s.id == sel.preferredStaffId)
                                    .firstOrNull
                                    ?.name ??
                                'Preferred');
                        final price = node == null
                            ? null
                            : ServiceTreeService.effectivePrice(allNodes, node);
                        final range = node == null
                            ? null
                            : ServiceTreeService.durationRange(node);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FBFA),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFCCE0DA),
                              width: 1.1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      node?.name ?? 'Service',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        'Staff: $staffName',
                                        if (price != null) 'Price: $price',
                                        if (range != null) range.formatLabel(),
                                      ].join(' • '),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF52605A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (node != null)
                                TextButton(
                                  onPressed: () => _onTapTreeNode(
                                    node: node,
                                    controller: controller,
                                    now: now,
                                    excludeCustomerId: excludeId,
                                  ),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('Change'),
                                ),
                              IconButton(
                                tooltip: 'Remove service',
                                onPressed: () => _removeServiceAt(i),
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: Color(0xFFB42318),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Step 3: Always-Expanded Service Tree (tap any service directly to add)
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
                  if (ServiceTreeService.childrenOf(allNodes, null).isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No services available yet.',
                        style: TextStyle(color: Color(0xFF6B7772)),
                      ),
                    )
                  else
                    ..._buildExpandedTreeNodes(
                      controller: controller,
                      allNodes: allNodes,
                      allImages: allImages,
                      now: now,
                      excludeCustomerId: excludeId,
                      parentId: null,
                      depth: 0,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildExpandedTreeNodes({
    required AppController controller,
    required List<ServiceNode> allNodes,
    required List<ServiceNodeImage> allImages,
    required DateTime now,
    required String? excludeCustomerId,
    required String? parentId,
    required int depth,
  }) {
    final nodes = ServiceTreeService.childrenOf(allNodes, parentId);
    final widgets = <Widget>[];
    final indent = (depth * 18.0).clamp(0.0, 72.0);

    for (final node in nodes) {
      final imgs = ServiceTreeService.effectiveImages(
        allNodes,
        allImages,
        node,
      );
      final thumb = imgs.isEmpty ? null : imgs.first;

      if (node.hasChildren) {
        final commonPriceLabel = node.samePrice && node.commonPrice != null
            ? ' • Common Price: ${node.commonPrice}'
            : '';
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: indent, top: depth == 0 ? 8 : 6, bottom: 6),
            child: Row(
              children: [
                if (thumb != null) ...[
                  ServiceImageThumbnail(
                    image: thumb,
                    width: 28,
                    height: 28,
                    borderRadius: 6,
                  ),
                  const SizedBox(width: 8),
                ] else ...[
                  const Icon(
                    Icons.folder_open_rounded,
                    size: 18,
                    color: Color(0xFF0F766E),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    '${node.name}$commonPriceLabel',
                    style: TextStyle(
                      fontSize: depth == 0 ? 14.5 : 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F514B),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        widgets.addAll(
          _buildExpandedTreeNodes(
            controller: controller,
            allNodes: allNodes,
            allImages: allImages,
            now: now,
            excludeCustomerId: excludeCustomerId,
            parentId: node.id,
            depth: depth + 1,
          ),
        );
      } else {
        final existingSel = _selections
            .where((s) => s.serviceNodeId == node.id)
            .firstOrNull;
        final isSelected = existingSel != null;
        final selectedStaffLabel = existingSel == null
            ? null
            : (existingSel.preferredStaffId == null
                ? 'Anyone'
                : (controller.staffList
                        .where((s) => s.id == existingSel.preferredStaffId)
                        .firstOrNull
                        ?.name ??
                    'Staff'));
        final price = ServiceTreeService.effectivePrice(allNodes, node);
        final range = ServiceTreeService.durationRange(node);
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: indent, bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _onTapTreeNode(
                node: node,
                controller: controller,
                now: now,
                excludeCustomerId: excludeCustomerId,
              ),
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
                      width: 44,
                      height: 44,
                      borderRadius: 9,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            node.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Price: ${price ?? '-'} • ${range?.formatLabel() ?? '-'}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF52605A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSelected)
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
                        child: Text(
                          selectedStaffLabel ?? 'Added',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.add_circle_outline_rounded,
                      color: isSelected
                          ? const Color(0xFF0F766E)
                          : const Color(0xFF7B8782),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }
    return widgets;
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
    final totalPrice = QueueEngine.computeCustomerSubtotal(
      customer: customer,
      allNodes: controller.serviceNodes,
    );

    return Card(
      color: const Color(0xFFEAF5F3),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF0F766E),
              size: 48,
            ),
            const SizedBox(height: 10),
            Text(
              customer.tokenCode,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F514B),
              ),
            ),
            if (customer.hasPhoto) ...[
              const SizedBox(height: 8),
              Center(
                child: CustomerAvatar(
                  photoBase64: customer.photoBase64,
                  size: 72,
                  borderRadius: 16,
                  label: '${customer.tokenCode} • ${customer.name}',
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              customer.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCCE0DA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Services Summary',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF52605A),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < selections.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 12, color: Color(0xFFE6EEEB)),
                    Builder(builder: (_) {
                      final sel = selections[i];
                      final node = controller.serviceNodes
                          .where((n) => n.id == sel.serviceNodeId)
                          .firstOrNull;
                      final path = ServiceTreeService.fullPath(
                        controller.serviceNodes,
                        sel.serviceNodeId,
                      );
                      final price = node == null
                          ? null
                          : ServiceTreeService.effectivePrice(
                              controller.serviceNodes,
                              node,
                            );
                      final selEst =
                          (est != null && i < est.selectionEstimates.length)
                              ? est.selectionEstimates[i]
                              : null;
                      final staffLabel = sel.preferredStaffId != null
                          ? (staffById[sel.preferredStaffId]?.name ??
                              'Preferred')
                          : (selEst?.staffId != null
                              ? '${staffById[selEst!.staffId]?.name ?? 'Staff'} (Auto)'
                              : 'Anyone');
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  path,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Staff: $staffLabel',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF52605A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            price != null ? '$price' : '-',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F514B),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                  const Divider(height: 18, color: Color(0xFFCCE0DA)),
                  Row(
                    children: [
                      const Text(
                        'Total Price',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$totalPrice',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F514B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onEditAgain,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit Services'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onDone,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Done'),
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
