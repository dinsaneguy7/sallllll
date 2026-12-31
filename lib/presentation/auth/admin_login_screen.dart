import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../core/validation/validators.dart';
import '../../domain/services/auth_service.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, this.returnToCaller = false});

  /// When true, pops back to the caller with `true` on success (e.g. unlocking
  /// staff status toggles directly on the Owner Dashboard) instead of pushing
  /// [AppRoutes.setupHub].
  final bool returnToCaller;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pinCtrl = TextEditingController();
  final _ownerCodeCtrl = TextEditingController();
  final _loginIdCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String? _selectedOwnerId;
  bool _useShopAccount = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.read(context).owners.isEmpty) {
      _useShopAccount = true;
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _ownerCodeCtrl.dispose();
    _loginIdCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitShopAccount() async {
    final loginId = _loginIdCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (loginId.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter your Shop ID and password.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final controller = AppScope.read(context);
      final result = await controller.signInShopAccount(
        loginId: loginId,
        password: password,
      );
      _passwordCtrl.clear();
      if (!mounted) return;
      if (widget.returnToCaller) {
        Navigator.pop(context, true);
      } else if (result.needsLocalPinSetup) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.register,
          (route) => route.isFirst,
        );
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          result.isLive ? AppRoutes.dashboard : AppRoutes.setupHub,
          (route) => route.isFirst,
        );
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = AppScope.read(context);
    final owners = controller.owners;
    if (owners.isEmpty) {
      setState(() => _error = 'No admin registered yet.');
      return;
    }

    final typedCode = _ownerCodeCtrl.text.trim().toUpperCase();
    String ownerId = _selectedOwnerId ?? owners.first.id;
    if (typedCode.isNotEmpty) {
      final matched = owners.where((o) {
        final code = (o.ownerCode ?? '').trim().toUpperCase();
        return code == typedCode || o.id.toUpperCase() == typedCode;
      }).firstOrNull;
      if (matched == null) {
        setState(() => _error = 'Admin User ID "$typedCode" not found.');
        return;
      }
      ownerId = matched.id;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await controller.login(ownerId: ownerId, pin: _pinCtrl.text);
      _pinCtrl.clear();
      if (!mounted) return;
      if (widget.returnToCaller) {
        Navigator.pop(context, true);
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.setupHub,
          (route) => route.isFirst,
        );
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final owners = controller.owners;
    final effectiveOwnerId = _selectedOwnerId ?? (owners.isNotEmpty ? owners.first.id : null);

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Login')),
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
                          const SizedBox(height: 16),
                        ],
                        if (_useShopAccount) ...[
                          const Text(
                            'Sign in with Shop ID & Password',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _loginIdCtrl,
                            autofocus: true,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Shop ID',
                              hintText: 'e.g. salon1@kioskkhata.local',
                            ),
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
                            onSubmitted: (_) => _submitShopAccount(),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _submitting ? null : _submitShopAccount,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                _submitting ? 'Signing in...' : 'Sign In',
                              ),
                            ),
                          ),
                          if (owners.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => setState(() {
                                _useShopAccount = false;
                                _error = null;
                              }),
                              child: const Text('Use Admin PIN instead'),
                            ),
                          ],
                        ] else ...[
                          if (owners.length > 1) ...[
                            const Text(
                              'Select Admin',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            for (final owner in owners)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => setState(
                                      () => _selectedOwnerId = owner.id),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: owner.id == effectiveOwnerId
                                            ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                            : const Color(0xFFD0D9D5),
                                        width:
                                            owner.id == effectiveOwnerId ? 2 : 1,
                                      ),
                                      color: owner.id == effectiveOwnerId
                                          ? const Color(0xFFEAF5F3)
                                          : Colors.white,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                owner.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Text(
                                                owner.phone,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF5A6862),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (owner.id == effectiveOwnerId)
                                          Icon(
                                            Icons.check_circle,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                          ] else if (owners.isNotEmpty) ...[
                            Text(
                              'Signing in as ${owners.first.name}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _ownerCodeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: 'Admin User ID (optional)',
                              hintText: owners.isNotEmpty &&
                                      (owners.first.ownerCode ?? '').isNotEmpty
                                  ? 'e.g. ${owners.first.ownerCode}'
                                  : 'e.g. SAL-A01',
                              prefixIcon:
                                  const Icon(Icons.badge_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _pinCtrl,
                            obscureText: true,
                            autofocus: true,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Admin PIN (4–6 digits)',
                            ),
                            validator: Validators.pin,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _submitting ? null : _submit,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child:
                                  Text(_submitting ? 'Checking...' : 'Login'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => setState(() {
                              _useShopAccount = true;
                              _error = null;
                            }),
                            child: const Text(
                              'Sign in with Shop ID & Password',
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(
                            widget.returnToCaller
                                ? 'Cancel'
                                : 'Back to Welcome',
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
      ),
    );
  }
}
