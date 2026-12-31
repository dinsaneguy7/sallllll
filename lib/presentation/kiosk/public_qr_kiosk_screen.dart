import 'package:material_ui/material_ui.dart';

import '../../core/sync/supabase_build_config.dart';
import '../../core/sync/supabase_rest_client.dart';

/// Public, zero-install Customer QR Kiosk screen (`/k/<PREFIX>`).
///
/// Uses strictly scoped Supabase RPCs (`get_public_kiosk_menu` and
/// `create_public_kiosk_ticket`) so customers can check in from their phone
/// without ever accessing other customers' or other tenants' data.
class PublicQrKioskScreen extends StatefulWidget {
  const PublicQrKioskScreen({
    super.key,
    required this.prefix,
    this.restClient,
  });

  final String prefix;
  final SupabaseRestClient? restClient;

  @override
  State<PublicQrKioskScreen> createState() => _PublicQrKioskScreenState();
}

class _PublicQrKioskScreenState extends State<PublicQrKioskScreen> {
  final _nameCtrl = TextEditingController();
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  Map<String, dynamic>? _menu;
  String? _selectedServiceId;
  String? _selectedStaffId;
  Map<String, dynamic>? _ticket;

  String get _cleanPrefix => widget.prefix.trim().toUpperCase();

  SupabaseRestClient? _client() {
    if (widget.restClient != null) return widget.restClient;
    if (!SupabaseBuildConfig.hasCompiledCredentials) return null;
    return SupabaseRestClient(
      supabaseUrl: SupabaseBuildConfig.defaultUrl,
      anonKey: SupabaseBuildConfig.defaultAnonKey,
    );
  }

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMenu() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = _client();
    if (client == null) {
      setState(() {
        _loading = false;
        _error = 'Online check-in is not configured on this build.';
      });
      return;
    }
    try {
      final menu = await client.getPublicKioskMenu(_cleanPrefix);
      setState(() {
        _menu = menu;
        _loading = false;
      });
    } on SyncException catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not load shop menu. Please try again.';
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> _listOfMaps(String key) {
    final raw = _menu?[key];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  List<Map<String, dynamic>> get _leafServices =>
      _listOfMaps('services').where((s) => s['is_leaf'] == true).toList();

  List<Map<String, dynamic>> get _eligibleStaff {
    final svcId = _selectedServiceId;
    if (svcId == null) return const [];
    final allStaff = _listOfMaps('staff');
    final perms = _listOfMaps('staff_permissions');
    final allowedIds = perms
        .where((p) => p['service_node_id'] == svcId)
        .map((p) => p['staff_id']?.toString())
        .toSet();
    return allStaff.where((st) {
      if (st['attendance_status'] != 'in') return false;
      return st['provides_all'] == true ||
          allowedIds.contains(st['id']?.toString());
    }).toList();
  }

  Future<void> _submitTicket() async {
    final name = _nameCtrl.text.trim();
    if (_selectedServiceId == null) {
      setState(() => _error = 'Please choose a service first.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your name.');
      return;
    }
    final client = _client();
    if (client == null) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final receipt = await client.createPublicKioskTicket(
        prefix: _cleanPrefix,
        customerName: name,
        serviceNodeId: _selectedServiceId!,
        preferredStaffId: _selectedStaffId,
      );
      setState(() {
        _ticket = receipt;
        _submitting = false;
      });
    } on SyncException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not create your token. Please try again.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = _menu?['tenant'] as Map?;
    final branch = _menu?['branch'] as Map?;
    final summary = _menu?['queue_summary'] as Map?;
    final shopName = tenant?['name']?.toString() ?? 'KioskKhata';

    return Scaffold(
      appBar: AppBar(
        title: Text(shopName),
        actions: [
          IconButton(
            tooltip: 'Refresh menu',
            onPressed: _loading ? null : _loadMenu,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _ticket != null
                      ? _buildTicketReceipt(_ticket!)
                      : _buildCheckInForm(branch, summary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTicketReceipt(Map<String, dynamic> ticket) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 48,
              color: Color(0xFF059669),
            ),
            const SizedBox(height: 10),
            const Text(
              'You\'re in the Queue!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5F3),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFB7DCD6)),
              ),
              child: Column(
                children: [
                  const Text(
                    'YOUR TOKEN',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: Color(0xFF0F514B),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ticket['token_code']?.toString() ?? '-',
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${ticket['customer_name']} • ${ticket['service_name']}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'Position in waiting queue: #${ticket['position_in_queue'] ?? '-'}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: Color(0xFF52605A)),
            ),
            const SizedBox(height: 22),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _ticket = null;
                  _nameCtrl.clear();
                  _selectedServiceId = null;
                  _selectedStaffId = null;
                });
                _loadMenu();
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Check In Another Guest'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckInForm(Map? branch, Map? summary) {
    final leaves = _leafServices;
    final staff = _eligibleStaff;
    final waiting = summary?['waiting_count'] ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (branch != null) ...[
              Text(
                branch['name']?.toString() ?? '',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${branch['location'] ?? ''} • ${branch['open_time'] ?? ''}–${branch['close_time'] ?? ''}',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF52605A)),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF5F3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Currently waiting: $waiting',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F514B),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF5B5B5)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFB42318)),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (leaves.isEmpty)
              const Text(
                'No services are available for QR check-in right now.',
                style: TextStyle(color: Color(0xFF6B7280)),
              )
            else ...[
              const Text(
                '1. Choose Service',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final s in leaves)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() {
                      _selectedServiceId = s['id']?.toString();
                      _selectedStaffId = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _selectedServiceId == s['id']?.toString()
                              ? const Color(0xFF0F766E)
                              : const Color(0xFFD1D5DB),
                          width: _selectedServiceId == s['id']?.toString()
                              ? 1.8
                              : 1,
                        ),
                        color: _selectedServiceId == s['id']?.toString()
                            ? const Color(0xFFEAF5F3)
                            : Colors.white,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s['name']?.toString() ?? 'Service',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${s['duration_min_minutes'] ?? 0}–${s['duration_max_minutes'] ?? 0} min',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF52605A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_selectedServiceId != null && staff.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  '2. Preferred Staff (Optional)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Any Available'),
                      selected: _selectedStaffId == null,
                      onSelected: (_) => setState(() => _selectedStaffId = null),
                    ),
                    for (final st in staff)
                      ChoiceChip(
                        label: Text(st['name']?.toString() ?? 'Staff'),
                        selected: _selectedStaffId == st['id']?.toString(),
                        onSelected: (_) => setState(
                          () => _selectedStaffId = st['id']?.toString(),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                '3. Your Name',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  hintText: 'Enter your name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _submitting ? null : _submitTicket,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _submitting ? 'Getting Token...' : 'Get My Token',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
