import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../core/validation/validators.dart';
import '../../domain/services/auth_service.dart';

class AdminRegisterScreen extends StatefulWidget {
  const AdminRegisterScreen({super.key, this.isCoOwnerMode = false});

  final bool isCoOwnerMode;

  @override
  State<AdminRegisterScreen> createState() => _AdminRegisterScreenState();
}

class _AdminRegisterScreenState extends State<AdminRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  bool _servesCustomers = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final controller = AppScope.read(context);
    final pin = _pinCtrl.text;
    final confirmPin = _confirmPinCtrl.text;

    try {
      await controller.registerOwner(
        name: _nameCtrl.text,
        phone: _phoneCtrl.text,
        email: _emailCtrl.text,
        address: _addressCtrl.text,
        pin: pin,
        confirmPin: confirmPin,
        servesCustomers: _servesCustomers,
        allowAdditionalOwner: widget.isCoOwnerMode,
      );
      _pinCtrl.clear();
      _confirmPinCtrl.clear();
      if (!mounted) return;
      if (widget.isCoOwnerMode) {
        Navigator.pop(context, true);
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.business,
          (route) => route.isFirst,
          arguments: {'fromRegister': true},
        );
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isCoOwnerMode ? 'Add Co-Owner' : 'Admin Register';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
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
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Full Name *'),
                      validator: (v) => Validators.requiredText(v, 'Full name'),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration:
                          const InputDecoration(labelText: 'Mobile Number (10 digits) *'),
                      validator: Validators.phone10,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration:
                          const InputDecoration(labelText: 'Email (Optional)'),
                      validator: Validators.optionalEmail,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Address *'),
                      validator: (v) => Validators.requiredText(v, 'Address'),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: SwitchListTile(
                        title: const Text('Also serves customers?'),
                        subtitle: const Text(
                          'Creates a linked staff record so services can be assigned.',
                        ),
                        value: _servesCustomers,
                        onChanged: (v) => setState(() => _servesCustomers = v),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _pinCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Admin PIN (4–6 digits) *',
                        helperText: 'Stored securely as a salted hash only.',
                      ),
                      validator: Validators.pin,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmPinCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration:
                          const InputDecoration(labelText: 'Confirm PIN *'),
                      validator: (v) {
                        final pinErr = Validators.pin(v);
                        if (pinErr != null) return pinErr;
                        if ((v ?? '').trim() != _pinCtrl.text.trim()) {
                          return 'PIN and Confirm PIN do not match.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _saving
                              ? 'Saving...'
                              : (widget.isCoOwnerMode
                                  ? 'Add Co-Owner'
                                  : 'Save & Continue'),
                        ),
                      ),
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
}
