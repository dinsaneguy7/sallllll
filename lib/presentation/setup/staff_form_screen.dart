import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../core/validation/validators.dart';
import '../../domain/models/models.dart';
import '../../domain/services/staff_service.dart';

class StaffFormScreen extends StatefulWidget {
  const StaffFormScreen({super.key, this.existingStaff});

  final Staff? existingStaff;

  @override
  State<StaffFormScreen> createState() => _StaffFormScreenState();
}

class _StaffFormScreenState extends State<StaffFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _shiftStartCtrl = TextEditingController();
  final _shiftEndCtrl = TextEditingController();
  bool _providesAll = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.existingStaff;
    if (s != null) {
      _nameCtrl.text = s.name;
      _phoneCtrl.text = s.phone;
      _shiftStartCtrl.text = s.shiftStart ?? '';
      _shiftEndCtrl.text = s.shiftEnd ?? '';
      _providesAll = s.providesAll;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _shiftStartCtrl.dispose();
    _shiftEndCtrl.dispose();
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
    final shiftErr =
        Validators.staffShift(_shiftStartCtrl.text, _shiftEndCtrl.text);
    if (shiftErr != null) {
      setState(() => _error = shiftErr);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AppScope.read(context).saveStaff(
        existingId: widget.existingStaff?.id,
        name: _nameCtrl.text,
        phone: _phoneCtrl.text,
        shiftStart: _shiftStartCtrl.text,
        shiftEnd: _shiftEndCtrl.text,
        providesAll: _providesAll,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } on StaffException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingStaff != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Staff Member' : 'Add Staff Member'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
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
                    const Text(
                      'No login account or PIN is created for staff members.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF5D6B65)),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Name *'),
                      validator: (v) => Validators.requiredText(v, 'Staff name'),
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
                        labelText: 'Mobile Number (10 digits) *',
                      ),
                      validator: Validators.phone10,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _shiftStartCtrl,
                            decoration: InputDecoration(
                              labelText: 'Shift Start (Optional)',
                              hintText: 'HH:MM',
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.access_time),
                                onPressed: () => _pickTime(_shiftStartCtrl),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _shiftEndCtrl,
                            decoration: InputDecoration(
                              labelText: 'Shift End (Optional)',
                              hintText: 'HH:MM',
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.access_time),
                                onPressed: () => _pickTime(_shiftEndCtrl),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Leave both shift fields blank to follow store opening/closing hours.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B7772)),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: SwitchListTile(
                        title: const Text('Provides all services?'),
                        subtitle: const Text(
                          'Automatically includes every active final service item.',
                        ),
                        value: _providesAll,
                        onChanged: (v) => setState(() => _providesAll = v),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(_saving ? 'Saving...' : 'Save Staff'),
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
