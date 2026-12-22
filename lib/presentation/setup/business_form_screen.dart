import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../core/validation/validators.dart';
import '../../domain/services/business_service.dart';

class BusinessFormScreen extends StatefulWidget {
  const BusinessFormScreen({super.key, this.wizardMode = false});

  final bool wizardMode;

  @override
  State<BusinessFormScreen> createState() => _BusinessFormScreenState();
}

class _BusinessFormScreenState extends State<BusinessFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _openCtrl = TextEditingController(text: '09:00');
  final _closeCtrl = TextEditingController(text: '20:00');
  final Set<String> _offDays = {};
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final business = AppScope.read(context).business;
    if (business != null) {
      _nameCtrl.text = business.name;
      _locationCtrl.text = business.location;
      _phoneCtrl.text = business.phone;
      _openCtrl.text = business.openTime;
      _closeCtrl.text = business.closeTime;
      _offDays.addAll(business.offDays);
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    _phoneCtrl.dispose();
    _openCtrl.dispose();
    _closeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime(TextEditingController ctrl) async {
    final mins = Validators.parseMinutes(ctrl.text) ?? 540;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: mins ~/ 60, minute: mins % 60),
    );
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    setState(() => ctrl.text = '$hh:$mm');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final hoursErr = Validators.businessHours(_openCtrl.text, _closeCtrl.text);
    if (hoursErr != null) {
      setState(() => _error = hoursErr);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AppScope.read(context).saveBusiness(
        name: _nameCtrl.text,
        location: _locationCtrl.text,
        phone: _phoneCtrl.text,
        openTime: _openCtrl.text,
        closeTime: _closeCtrl.text,
        offDays: _offDays.toList(),
      );
      if (!mounted) return;
      if (widget.wizardMode) {
        Navigator.pushReplacementNamed(context, AppRoutes.services);
      } else {
        Navigator.pop(context);
      }
    } on BusinessValidationException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Store Details')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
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
                      decoration: const InputDecoration(
                        labelText: 'Store / Business Name *',
                      ),
                      validator: (v) => Validators.requiredText(v, 'Store name'),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _locationCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Location / Address *',
                      ),
                      validator: (v) =>
                          Validators.requiredText(v, 'Location / address'),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Shop Phone (10 digits) *',
                      ),
                      validator: (v) =>
                          Validators.phone10(v, label: 'Shop phone'),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _openCtrl,
                            decoration: InputDecoration(
                              labelText: 'Opening Time *',
                              hintText: '09:00',
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.access_time),
                                onPressed: () => _pickTime(_openCtrl),
                              ),
                            ),
                            validator: (v) =>
                                Validators.timeHHMM(v, 'Opening time'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _closeCtrl,
                            decoration: InputDecoration(
                              labelText: 'Closing Time *',
                              hintText: '20:00',
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.access_time),
                                onPressed: () => _pickTime(_closeCtrl),
                              ),
                            ),
                            validator: (v) =>
                                Validators.timeHHMM(v, 'Closing time'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Weekly Off-Days (Optional)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: Validators.weekDays.map((day) {
                        final selected = _offDays.contains(day);
                        return FilterChip(
                          label: Text(day),
                          selected: selected,
                          onSelected: (v) {
                            setState(() {
                              if (v) {
                                _offDays.add(day);
                              } else {
                                _offDays.remove(day);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _saving
                              ? 'Saving...'
                              : (widget.wizardMode
                                  ? 'Save & Continue to Services'
                                  : 'Save Store Details'),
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
