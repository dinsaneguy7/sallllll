import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../core/sync/sync_config.dart';
import '../../core/sync/sync_engine.dart';

/// Settings screen for KioskKhata v2.0 SyncMode selection, Supabase project
/// configuration, optional Auth sign-in, and live Sync / Realtime diagnostics.
class SyncSettingsScreen extends StatefulWidget {
  const SyncSettingsScreen({super.key});

  @override
  State<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends State<SyncSettingsScreen> {
  static const _defaultSupabaseUrl = 'https://utauiiigbpkaqheypemq.supabase.co';

  late SyncMode _selectedMode;
  late DeviceRole _deviceRole;
  late TextEditingController _urlCtrl;
  late TextEditingController _anonKeyCtrl;
  late TextEditingController _tenantIdCtrl;
  late TextEditingController _branchIdCtrl;
  late TextEditingController _deviceNameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _passwordCtrl;

  bool _obscureKey = true;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    final controller = AppScope.read(context);
    final cfg = controller.syncConfig;
    _selectedMode = cfg.mode;
    _deviceRole = cfg.deviceRole;
    _urlCtrl = TextEditingController(
      text: (cfg.supabaseUrl?.isNotEmpty ?? false)
          ? cfg.supabaseUrl
          : _defaultSupabaseUrl,
    );
    _anonKeyCtrl = TextEditingController(text: cfg.supabaseAnonKey ?? '');
    _tenantIdCtrl = TextEditingController(text: cfg.tenantId ?? '');
    _branchIdCtrl = TextEditingController(
      text: (cfg.branchId?.isNotEmpty ?? false)
          ? cfg.branchId
          : controller.businessId,
    );
    _deviceNameCtrl = TextEditingController(text: cfg.deviceName ?? 'Main Device');
    _emailCtrl = TextEditingController();
    _passwordCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _anonKeyCtrl.dispose();
    _tenantIdCtrl.dispose();
    _branchIdCtrl.dispose();
    _deviceNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  SyncConfig _buildConfig(SyncConfig existing) {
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
      deviceId: existing.deviceId ??
          'dev_${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final controller = AppScope.read(context);
      final next = _buildConfig(controller.syncConfig);
      await controller.saveSyncConfig(next);
      setState(() {
        _isError = false;
        _message = 'Saved ${_selectedMode.label} mode.';
      });
    } catch (e) {
      setState(() {
        _isError = true;
        _message = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(_buildConfig(controller.syncConfig));
      final ok = await controller.syncEngine.testConnection();
      setState(() {
        _isError = !ok;
        _message = ok
            ? 'Supabase endpoint is reachable!'
            : 'Could not reach Supabase. Check URL, key, and internet.';
      });
    } catch (e) {
      setState(() {
        _isError = true;
        _message = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInAndSync() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _isError = true;
        _message = 'Enter Supabase email and password to sign in.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(_buildConfig(controller.syncConfig));
      await controller.syncEngine.signIn(email: email, password: password);
      final status = await controller.syncNow();
      setState(() {
        _isError = status.state == SyncState.error;
        _message = status.lastError ?? 'Signed in and synced: ${status.label}';
      });
    } catch (e) {
      setState(() {
        _isError = true;
        _message = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final controller = AppScope.read(context);
      await controller.saveSyncConfig(_buildConfig(controller.syncConfig));
      final status = await controller.syncNow();
      setState(() {
        _isError = status.state == SyncState.error;
        _message = status.lastError ?? 'Sync status: ${status.label}';
      });
    } catch (e) {
      setState(() {
        _isError = true;
        _message = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _statusColor(SyncState state) => switch (state) {
        SyncState.synced => const Color(0xFF0F766E),
        SyncState.syncing => const Color(0xFF1D4ED8),
        SyncState.offline => const Color(0xFFB54708),
        SyncState.error => const Color(0xFFB42318),
        _ => const Color(0xFF4D5B55),
      };

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final status = controller.syncStatus;
    final statusColor = _statusColor(status.state);

    return Scaffold(
      appBar: AppBar(title: const Text('Cloud Sync & Mode')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            status.realtimeConnected
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_outlined,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                status.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Realtime: ${status.realtimeConnected ? 'Connected' : 'Disconnected'}'
                                '${status.lastSyncedAt != null ? ' • Last sync: ${status.lastSyncedAt}' : ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF4D5B55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Operating Mode',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                RadioGroup<SyncMode>(
                  groupValue: _selectedMode,
                  onChanged: (value) {
                    if (value != null) setState(() => _selectedMode = value);
                  },
                  child: Column(
                    children: [
                      for (final mode in SyncMode.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Card(
                            child: RadioListTile<SyncMode>(
                              value: mode,
                              title: Text(
                                mode.label,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(mode.shortDescription),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_selectedMode != SyncMode.offlineOnly) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Supabase Connection',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Supabase Project URL',
                      hintText: _defaultSupabaseUrl,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _anonKeyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'Supabase Anon / Publishable Key',
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                        icon: Icon(
                          _obscureKey ? Icons.visibility : Icons.visibility_off,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _branchIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Branch ID',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _deviceNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Device Name',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<DeviceRole>(
                          initialValue: _deviceRole,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Device Role',
                          ),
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
                  const SizedBox(height: 18),
                  const Text(
                    'Supabase Auth Sign-In (for RLS Sync)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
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
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _signInAndSync,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Sign In & Sync'),
                    ),
                  ),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isError
                          ? const Color(0xFFFEF3F2)
                          : const Color(0xFFECFDF3),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _isError
                            ? const Color(0xFFFDA29B)
                            : const Color(0xFFABEFC6),
                      ),
                    ),
                    child: Text(
                      _message!,
                      style: TextStyle(
                        color: _isError
                            ? const Color(0xFFB42318)
                            : const Color(0xFF067647),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.save_rounded),
                      label: const Text('Save Settings'),
                    ),
                    if (_selectedMode != SyncMode.offlineOnly) ...[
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
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
