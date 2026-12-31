import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../core/sync/supabase_build_config.dart';
import '../../core/sync/supabase_rest_client.dart';
import '../../core/sync/sync_config.dart';
import '../../core/sync/sync_engine.dart';

/// Platform Superadmin-only console (`/superadmin`).
///
/// Strictly isolates all technical Supabase configuration, diagnostics,
/// cross-tenant/branch provisioning, and sync-mode policy controls away from
/// normal shop owners, staff, and kiosks.
class SuperadminConsoleScreen extends StatefulWidget {
  const SuperadminConsoleScreen({super.key});

  @override
  State<SuperadminConsoleScreen> createState() =>
      _SuperadminConsoleScreenState();
}

class _SuperadminConsoleScreenState extends State<SuperadminConsoleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Auth gate state
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _authorized = false;
  String? _accessToken;
  bool _busy = false;
  String? _message;
  bool _isError = false;

  // Connection & device diagnostics state
  late SyncMode _selectedMode;
  late DeviceRole _deviceRole;
  late TextEditingController _urlCtrl;
  late TextEditingController _anonKeyCtrl;
  late TextEditingController _tenantIdCtrl;
  late TextEditingController _branchIdCtrl;
  late TextEditingController _deviceNameCtrl;
  bool _obscureKey = true;

  // Provisioning data
  List<Map<String, dynamic>> _tenants = [];
  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _memberships = [];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    final controller = AppScope.read(context);
    final cfg = SupabaseBuildConfig.applyDefaults(controller.syncConfig);
    _selectedMode = cfg.mode;
    _deviceRole = cfg.deviceRole;
    _urlCtrl = TextEditingController(
      text: cfg.supabaseUrl ?? SupabaseBuildConfig.defaultUrl,
    );
    _anonKeyCtrl = TextEditingController(text: cfg.supabaseAnonKey ?? '');
    _tenantIdCtrl = TextEditingController(text: cfg.tenantId ?? '');
    _branchIdCtrl = TextEditingController(
      text: (cfg.branchId?.isNotEmpty ?? false)
          ? cfg.branchId
          : controller.businessId,
    );
    _deviceNameCtrl = TextEditingController(
      text: cfg.deviceName ?? 'Main Device',
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _urlCtrl.dispose();
    _anonKeyCtrl.dispose();
    _tenantIdCtrl.dispose();
    _branchIdCtrl.dispose();
    _deviceNameCtrl.dispose();
    super.dispose();
  }

  SupabaseRestClient _makeClient({String? token}) {
    return SupabaseRestClient(
      supabaseUrl: _urlCtrl.text.trim(),
      anonKey: _anonKeyCtrl.text.trim(),
      accessToken: token ?? _accessToken,
    );
  }

  void _setFeedback(String msg, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = msg;
      _isError = error;
    });
  }

  Future<void> _signInSuperadmin() async {
    final url = _urlCtrl.text.trim();
    final key = _anonKeyCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (url.isEmpty || key.isEmpty) {
      _setFeedback(
        'Platform connection key is missing. Expand "Connection Override" to enter it.',
        error: true,
      );
      return;
    }
    if (email.isEmpty || password.isEmpty) {
      _setFeedback('Enter Superadmin email and password.', error: true);
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    final client = _makeClient(token: '');
    try {
      final token = await client.signInWithPassword(
        email: email,
        password: password,
      );
      final authed = _makeClient(token: token);
      try {
        final isSuper = await authed.callRpc('is_superadmin');
        if (isSuper != true) {
          _setFeedback(
            'This account is not authorized for platform administration.',
            error: true,
          );
          return;
        }
        if (!mounted) return;
        final controller = AppScope.read(context);
        controller.syncEngine.setAccessToken(token);
        await controller.saveSyncConfig(
          controller.syncConfig.copyWith(
            supabaseUrl: url,
            supabaseAnonKey: key,
          ),
        );
        setState(() {
          _accessToken = token;
          _authorized = true;
        });
        await _loadPlatformData(authed);
        _setFeedback('Signed in as Platform Superadmin.');
      } finally {
        authed.dispose();
      }
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadPlatformData([SupabaseRestClient? existing]) async {
    final client = existing ?? _makeClient();
    final ownsClient = existing == null;
    try {
      final tenants = await client.selectRows(
        'tenants',
        orderBy: 'created_at.desc',
      );
      final branches = await client.selectRows(
        'branches',
        orderBy: 'created_at.desc',
      );
      final memberships = await client.selectRows(
        'tenant_memberships',
        orderBy: 'created_at.desc',
      );
      if (!mounted) return;
      setState(() {
        _tenants = tenants;
        _branches = branches;
        _memberships = memberships;
      });
    } catch (e) {
      _setFeedback('Failed to load platform data: $e', error: true);
    } finally {
      if (ownsClient) client.dispose();
    }
  }

  Future<void> _createTenantDialog() async {
    final nameCtrl = TextEditingController();
    String plan = 'free';
    String syncMode = 'hybrid';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New Tenant (Auto ID & Password)'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter the shop name. Login ID, password, and default branch are created automatically.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF4D5B55)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Shop / Tenant Name',
                    hintText: 'e.g. Everest Salon',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: const [
                    DropdownMenuItem(value: 'free', child: Text('Free')),
                    DropdownMenuItem(value: 'starter', child: Text('Starter')),
                    DropdownMenuItem(value: 'pro', child: Text('Pro')),
                    DropdownMenuItem(
                      value: 'enterprise',
                      child: Text('Enterprise'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => plan = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: syncMode,
                  decoration: const InputDecoration(
                    labelText: 'Sync Mode Policy',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'hybrid',
                      child: Text('Hybrid (Recommended)'),
                    ),
                    DropdownMenuItem(
                      value: 'offline_only',
                      child: Text('Offline Only'),
                    ),
                    DropdownMenuItem(
                      value: 'cloud_only',
                      child: Text('Cloud Only'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => syncMode = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('Create Tenant'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      _setFeedback('Shop / Tenant name is required.', error: true);
      return;
    }

    setState(() => _busy = true);
    final client = _makeClient();
    try {
      final result = await client.invokeFunction(
        'provision-tenant',
        body: {
          'name': name,
          'plan': plan,
          'sync_mode_default': syncMode,
        },
      );
      await _loadPlatformData(client);
      final loginEmail = result['login_email']?.toString() ?? '';
      final password = result['password']?.toString() ?? '';
      _setFeedback('Created "$name" with auto-generated login credentials.');
      if (mounted) {
        await _showProvisionedCredentialsDialog(
          shopName: name,
          loginEmail: loginEmail,
          password: password,
        );
      }
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showProvisionedCredentialsDialog({
    required String shopName,
    required String loginEmail,
    required String password,
  }) async {
    final shareText =
        'KioskKhata Login for $shopName\nID: $loginEmail\nPassword: $password';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Tenant Ready'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Save or share these credentials for "$shopName" now — the password is shown only once.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF4D5B55)),
              ),
              const SizedBox(height: 14),
              SelectableText(
                'Login ID: $loginEmail',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                'Password: $password',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Color(0xFF0F766E),
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: shareText));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Copied login ID & password.')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy All'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleTenantActive(Map<String, dynamic> tenant) async {
    final id = tenant['id']?.toString();
    if (id == null) return;
    final next = !(tenant['is_active'] == true);
    setState(() => _busy = true);
    final client = _makeClient();
    try {
      await client.patchRows(
        'tenants',
        match: {'id': 'eq.$id'},
        values: {'is_active': next},
      );
      await _loadPlatformData(client);
      _setFeedback('Tenant ${next ? 'activated' : 'suspended'}.');
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createBranchDialog() async {
    if (_tenants.isEmpty) {
      _setFeedback('Create a tenant first before adding a branch.', error: true);
      return;
    }
    String tenantId = _tenants.first['id'].toString();
    final idCtrl = TextEditingController(
      text: 'br_${DateTime.now().millisecondsSinceEpoch}',
    );
    final nameCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final openCtrl = TextEditingController(text: '09:00');
    final closeCtrl = TextEditingController(text: '20:00');
    String syncMode = 'hybrid';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Provision Branch'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: tenantId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tenant'),
                    items: [
                      for (final t in _tenants)
                        DropdownMenuItem(
                          value: t['id'].toString(),
                          child: Text('${t['name']} (${t['slug']})'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => tenantId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(labelText: 'Branch ID'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Branch Name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: locCtrl,
                    decoration: const InputDecoration(labelText: 'Location'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Phone (10 digits)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: openCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Open (HH:MM)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: closeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Close (HH:MM)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: syncMode,
                    decoration: const InputDecoration(
                      labelText: 'Default Sync Policy',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'offline_only',
                        child: Text('Offline Only'),
                      ),
                      DropdownMenuItem(
                        value: 'hybrid',
                        child: Text('Hybrid'),
                      ),
                      DropdownMenuItem(
                        value: 'cloud_only',
                        child: Text('Cloud Only'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => syncMode = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Provision'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    setState(() => _busy = true);
    final client = _makeClient();
    try {
      await client.insertRow('branches', {
        'id': idCtrl.text.trim(),
        'tenant_id': tenantId,
        'name': nameCtrl.text.trim(),
        'location': locCtrl.text.trim(),
        'phone': phoneCtrl.text.trim(),
        'open_time': openCtrl.text.trim(),
        'close_time': closeCtrl.text.trim(),
        'sync_mode_default': syncMode,
      });
      await _loadPlatformData(client);
      _setFeedback('Provisioned branch "${nameCtrl.text.trim()}".');
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateBranchSyncPolicy(String branchId, String mode) async {
    setState(() => _busy = true);
    final client = _makeClient();
    try {
      await client.patchRows(
        'branches',
        match: {'id': 'eq.$branchId'},
        values: {'sync_mode_default': mode},
      );
      await _loadPlatformData(client);
      _setFeedback('Updated branch sync policy to $mode.');
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assignMembershipDialog() async {
    if (_tenants.isEmpty) {
      _setFeedback('Create a tenant first.', error: true);
      return;
    }
    String tenantId = _tenants.first['id'].toString();
    final userIdCtrl = TextEditingController();
    final branchIdCtrl = TextEditingController();
    String role = 'owner';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Assign Owner / Member Access'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: tenantId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tenant'),
                  items: [
                    for (final t in _tenants)
                      DropdownMenuItem(
                        value: t['id'].toString(),
                        child: Text('${t['name']} (${t['slug']})'),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => tenantId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Auth User ID (UUID)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: branchIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Branch ID (leave blank for ALL branches)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(value: 'owner', child: Text('Owner')),
                    DropdownMenuItem(value: 'manager', child: Text('Manager')),
                    DropdownMenuItem(value: 'staff', child: Text('Staff')),
                    DropdownMenuItem(value: 'kiosk', child: Text('Kiosk')),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => role = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final userId = userIdCtrl.text.trim();
    if (userId.isEmpty) {
      _setFeedback('User ID is required.', error: true);
      return;
    }

    setState(() => _busy = true);
    final client = _makeClient();
    try {
      await client.insertRow('tenant_memberships', {
        'tenant_id': tenantId,
        'user_id': userId,
        'branch_id': branchIdCtrl.text.trim().isEmpty
            ? null
            : branchIdCtrl.text.trim(),
        'role': role,
        'is_active': true,
      });
      await _loadPlatformData(client);
      _setFeedback('Assigned $role access to user.');
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  SyncConfig _buildDeviceConfig(SyncConfig existing) {
    return existing.copyWith(
      mode: _selectedMode,
      supabaseUrl: _urlCtrl.text.trim(),
      supabaseAnonKey: _anonKeyCtrl.text.trim(),
      tenantId: _tenantIdCtrl.text.trim(),
      branchId: _branchIdCtrl.text.trim(),
      deviceName: _deviceNameCtrl.text.trim().isEmpty
          ? 'Main Device'
          : _deviceNameCtrl.text.trim(),
      deviceRole: _deviceRole,
      deviceId:
          existing.deviceId ?? 'dev_${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  Future<void> _saveDeviceConfig() async {
    setState(() => _busy = true);
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(
        _buildDeviceConfig(controller.syncConfig),
      );
      _setFeedback('Saved device configuration (${_selectedMode.label}).');
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() => _busy = true);
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(
        _buildDeviceConfig(controller.syncConfig),
      );
      final ok = await controller.syncEngine.testConnection();
      _setFeedback(
        ok ? 'Supabase endpoint reachable.' : 'Supabase endpoint unreachable.',
        error: !ok,
      );
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(
        _buildDeviceConfig(controller.syncConfig),
      );
      final status = await controller.syncNow();
      _setFeedback(
        status.lastError ?? 'Sync status: ${status.label}',
        error: status.state == SyncState.error,
      );
    } catch (e) {
      _setFeedback(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorized) {
      return _buildSignInGate();
    }

    final controller = AppScope.of(context);
    final status = controller.syncStatus;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Platform Superadmin'),
        actions: [
          IconButton(
            tooltip: 'Refresh platform data',
            onPressed: _busy ? null : () => _loadPlatformData(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton.icon(
            onPressed: () {
              setState(() {
                _authorized = false;
                _accessToken = null;
                _tenants = [];
                _branches = [];
                _memberships = [];
              });
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Lock'),
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Tenants'),
            Tab(text: 'Branches'),
            Tab(text: 'Access'),
            Tab(text: 'Diagnostics'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_message != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: _isError
                  ? const Color(0xFFFEF3F2)
                  : const Color(0xFFECFDF3),
              child: Text(
                _message!,
                style: TextStyle(
                  color: _isError
                      ? const Color(0xFFB42318)
                      : const Color(0xFF067647),
                ),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildTenantsTab(),
                _buildBranchesTab(),
                _buildMembershipsTab(),
                _buildDiagnosticsTab(status),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignInGate() {
    return Scaffold(
      appBar: AppBar(title: const Text('Platform Superadmin')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Superadmin Sign-In',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Restricted to verified platform_admins accounts.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF4D5B55),
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _signInSuperadmin(),
                      ),
                      const SizedBox(height: 10),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'Connection Override (Operators Only)',
                          style: TextStyle(fontSize: 13),
                        ),
                        children: [
                          TextField(
                            controller: _urlCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Supabase Project URL',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _anonKeyCtrl,
                            obscureText: _obscureKey,
                            decoration: InputDecoration(
                              labelText: 'Supabase Anon / Publishable Key',
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscureKey = !_obscureKey),
                                icon: Icon(
                                  _obscureKey
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _message!,
                          style: TextStyle(
                            color: _isError
                                ? const Color(0xFFB42318)
                                : const Color(0xFF067647),
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _busy ? null : _signInSuperadmin,
                        icon: const Icon(Icons.admin_panel_settings_rounded),
                        label: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(_busy ? 'Verifying...' : 'Sign In'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTenantsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy ? null : _createTenantDialog,
            icon: const Icon(Icons.add_business_rounded),
            label: const Text('New Tenant'),
          ),
        ),
        const SizedBox(height: 12),
        if (_tenants.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No tenants provisioned yet.'),
            ),
          ),
        for (final t in _tenants)
          Card(
            child: ListTile(
              title: Text(
                '${t['name']} (${t['slug']})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('ID: ${t['id']}\nPlan: ${t['plan']}'),
              isThreeLine: true,
              trailing: Switch(
                value: t['is_active'] == true,
                onChanged: _busy ? null : (_) => _toggleTenantActive(t),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBranchesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy ? null : _createBranchDialog,
            icon: const Icon(Icons.add_location_alt_rounded),
            label: const Text('Provision Branch'),
          ),
        ),
        const SizedBox(height: 12),
        if (_branches.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No branches provisioned yet.'),
            ),
          ),
        for (final b in _branches)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${b['name']} • ${b['location']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Branch ID: ${b['id']}\nTenant ID: ${b['tenant_id']}\nPhone: ${b['phone']} • ${b['open_time']}–${b['close_time']}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue:
                        (b['sync_mode_default'] ?? 'hybrid').toString(),
                    decoration: const InputDecoration(
                      labelText: 'Branch Sync Mode Policy',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'offline_only',
                        child: Text('Offline Only'),
                      ),
                      DropdownMenuItem(value: 'hybrid', child: Text('Hybrid')),
                      DropdownMenuItem(
                        value: 'cloud_only',
                        child: Text('Cloud Only'),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) {
                              _updateBranchSyncPolicy(b['id'].toString(), v);
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMembershipsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy ? null : _assignMembershipDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Assign Access'),
          ),
        ),
        const SizedBox(height: 12),
        if (_memberships.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No tenant memberships yet.'),
            ),
          ),
        for (final m in _memberships)
          Card(
            child: ListTile(
              title: Text(
                '${m['role'].toString().toUpperCase()} — ${m['user_id']}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Tenant: ${m['tenant_id']}\nBranch: ${m['branch_id'] ?? 'ALL BRANCHES'}',
              ),
              isThreeLine: true,
            ),
          ),
      ],
    );
  }

  Widget _buildDiagnosticsTab(SyncStatusSnapshot status) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sync Status: ${status.label}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Realtime: ${status.realtimeConnected ? 'Connected' : 'Disconnected'}',
                    ),
                    if (status.lastSyncedAt != null)
                      Text('Last Synced: ${status.lastSyncedAt}'),
                    if (status.lastError != null)
                      Text(
                        'Last Error: ${status.lastError}',
                        style: const TextStyle(color: Color(0xFFB42318)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            RadioGroup<SyncMode>(
              groupValue: _selectedMode,
              onChanged: (value) {
                if (value != null) setState(() => _selectedMode = value);
              },
              child: Column(
                children: [
                  for (final mode in SyncMode.values)
                    Card(
                      child: RadioListTile<SyncMode>(
                        value: mode,
                        title: Text(mode.label),
                        subtitle: Text(mode.shortDescription),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Supabase Project URL',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _anonKeyCtrl,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'Supabase Anon / Publishable Key',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  icon: Icon(
                    _obscureKey ? Icons.visibility : Icons.visibility_off,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tenantIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tenant ID (UUID)',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _branchIdCtrl,
                    decoration: const InputDecoration(labelText: 'Branch ID'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _deviceNameCtrl,
                    decoration: const InputDecoration(labelText: 'Device Name'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<DeviceRole>(
                    initialValue: _deviceRole,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Device Role'),
                    items: const [
                      DropdownMenuItem(
                        value: DeviceRole.owner,
                        child: Text('Owner'),
                      ),
                      DropdownMenuItem(
                        value: DeviceRole.kiosk,
                        child: Text('Kiosk'),
                      ),
                      DropdownMenuItem(
                        value: DeviceRole.staff,
                        child: Text('Staff'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _deviceRole = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _saveDeviceConfig,
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Device Config'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _testConnection,
                  icon: const Icon(Icons.wifi_tethering_rounded),
                  label: const Text('Test Connection'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _syncNow,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Sync Now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
