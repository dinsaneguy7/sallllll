import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../app/routes.dart';
import '../../core/sync/sync_config.dart';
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
  final _latCtrl = TextEditingController();
  final _lonCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '10');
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
      if (business.latitude != null) {
        _latCtrl.text = business.latitude!.toStringAsFixed(6);
      }
      if (business.longitude != null) {
        _lonCtrl.text = business.longitude!.toStringAsFixed(6);
      }
      _radiusCtrl.text = business.geofenceRadiusM.toString();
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
    _latCtrl.dispose();
    _lonCtrl.dispose();
    _radiusCtrl.dispose();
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

    final latText = _latCtrl.text.trim();
    final lonText = _lonCtrl.text.trim();
    double? lat;
    double? lon;
    if (latText.isNotEmpty || lonText.isNotEmpty) {
      lat = double.tryParse(latText);
      lon = double.tryParse(lonText);
      if (lat == null || lon == null) {
        setState(() => _error = 'Enter valid latitude and longitude numbers.');
        return;
      }
    }
    final radius = int.tryParse(_radiusCtrl.text.trim()) ?? 10;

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
        latitude: lat,
        longitude: lon,
        clearGpsLocation: latText.isEmpty && lonText.isEmpty,
        geofenceRadiusM: radius,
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
                    if (AppScope.of(context).syncConfig.mode.usesCloudSync) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F8F6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCDE2DC)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 18,
                                  color: Color(0xFF0F766E),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Shop Check-in Area (GPS Geofence)',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Staff signing in on their own phones must be within this radius of your shop.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF52605A),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _latCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                      signed: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Latitude',
                                      hintText: '27.717245',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lonCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                      signed: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Longitude',
                                      hintText: '85.323961',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _radiusCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Allowed Radius (meters)',
                                hintText: '10',
                                helperText: 'Default: 10m (range 5–5000m)',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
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
