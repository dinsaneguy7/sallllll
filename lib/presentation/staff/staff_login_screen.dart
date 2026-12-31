import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../core/location/geofence_helper.dart';
import '../../core/sync/sync_config.dart';
import '../../domain/services/staff_service.dart';
import '../auth/admin_login_screen.dart';
import 'staff_status_screen.dart';

/// Offline Staff Login using auto-generated Staff ID (e.g. `S-01`) + password.
/// On success, opens [StaffStatusScreen] so the staff member can update their
/// own attendance status (`in` / `break` / `leave`).
class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({super.key, this.initialStaffCode});

  final String? initialStaffCode;

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lonCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialStaffCode != null) {
      _codeCtrl.text = widget.initialStaffCode!;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    _latCtrl.dispose();
    _lonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = AppScope.read(context);
    final business = controller.business;
    final mode = controller.syncConfig.mode;

    if (mode != SyncMode.offlineOnly && (business?.hasGpsLocation ?? false)) {
      final deviceLat = double.tryParse(_latCtrl.text.trim());
      final deviceLon = double.tryParse(_lonCtrl.text.trim());
      final check = GeofenceHelper.evaluateStaffAccess(
        mode: mode,
        shopLat: business?.latitude,
        shopLon: business?.longitude,
        deviceLat: deviceLat,
        deviceLon: deviceLon,
        radiusMeters:
            business?.geofenceRadiusM ?? GeofenceHelper.defaultRadiusMeters,
      );
      if (!check.allowed) {
        setState(() => _error = check.message);
        return;
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final staff = await controller.authenticateStaff(
        staffCode: _codeCtrl.text,
        password: _passwordCtrl.text,
      );
      _passwordCtrl.clear();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => StaffStatusScreen(staffId: staff.id),
        ),
      );
    } on StaffException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff Login')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF5F3),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.badge_outlined,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Update Your Status',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Sign in with your Staff ID & password',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF52605A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        if (_error != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDECEC),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFF5B5B5)),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Color(0xFFB42318)),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          autofocus: widget.initialStaffCode == null,
                          decoration: const InputDecoration(
                            labelText: 'Staff ID',
                            hintText: 'e.g. SAL-S01',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter your Staff ID.'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordCtrl,
                          obscureText: _obscurePassword,
                          autofocus: widget.initialStaffCode != null,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter your password.'
                              : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (AppScope.of(context).syncConfig.mode !=
                                SyncMode.offlineOnly &&
                            (AppScope.of(context).business?.hasGpsLocation ??
                                false)) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F8F6),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFCDE2DC)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Shop Check-in Verification (within ${AppScope.of(context).business?.geofenceRadiusM ?? 10}m)',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F514B),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _latCtrl,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                        decoration: const InputDecoration(
                                          labelText: 'Latitude',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _lonCtrl,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                        decoration: const InputDecoration(
                                          labelText: 'Longitude',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _submitting ? null : _submit,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(_submitting ? 'Checking...' : 'Login'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () async {
                            final unlocked = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute<bool>(
                                builder: (_) => const AdminLoginScreen(
                                  returnToCaller: true,
                                ),
                              ),
                            );
                            if (unlocked == true && context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                          icon: const Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 18,
                          ),
                          label: const Text('Owner? Unlock with PIN'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Back to Dashboard'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
