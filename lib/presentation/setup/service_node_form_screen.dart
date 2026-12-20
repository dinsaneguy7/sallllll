import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app.dart';
import '../../core/validation/validators.dart';
import '../../domain/models/models.dart';
import '../../domain/services/service_tree_service.dart';

class ServiceNodeFormScreen extends StatefulWidget {
  const ServiceNodeFormScreen({
    super.key,
    required this.parentId,
    this.existingNode,
  });

  final String? parentId;
  final ServiceNode? existingNode;

  @override
  State<ServiceNodeFormScreen> createState() => _ServiceNodeFormScreenState();
}

class _ServiceNodeFormScreenState extends State<ServiceNodeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _commonPriceCtrl = TextEditingController();
  final _ownPriceCtrl = TextEditingController();
  final _durationCtrl = TextEditingController();
  final _minCtrl = TextEditingController();
  final _maxCtrl = TextEditingController();
  final _bufferCtrl = TextEditingController(text: '0');

  bool _hasChildren = false;
  bool _samePrice = false;
  ServiceTimeType _timeType = ServiceTimeType.fixed;
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final n = widget.existingNode;
    if (n != null) {
      _nameCtrl.text = n.name;
      _hasChildren = n.hasChildren;
      _samePrice = n.samePrice;
      if (n.commonPrice != null) _commonPriceCtrl.text = '${n.commonPrice}';
      if (n.ownPrice != null) _ownPriceCtrl.text = '${n.ownPrice}';
      if (n.timeType != null) _timeType = n.timeType!;
      if (n.durationMin != null) _durationCtrl.text = '${n.durationMin}';
      if (n.minMin != null) _minCtrl.text = '${n.minMin}';
      if (n.maxMin != null) _maxCtrl.text = '${n.maxMin}';
      _bufferCtrl.text = '${n.bufferMin}';
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _commonPriceCtrl.dispose();
    _ownPriceCtrl.dispose();
    _durationCtrl.dispose();
    _minCtrl.dispose();
    _maxCtrl.dispose();
    _bufferCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AppScope.read(context).saveServiceNode(
        existingId: widget.existingNode?.id,
        parentId: widget.parentId,
        name: _nameCtrl.text,
        hasChildren: _hasChildren,
        samePrice: _samePrice,
        commonPrice: int.tryParse(_commonPriceCtrl.text.trim()),
        ownPrice: int.tryParse(_ownPriceCtrl.text.trim()),
        timeType: _hasChildren ? null : _timeType,
        durationMin: int.tryParse(_durationCtrl.text.trim()),
        minMin: int.tryParse(_minCtrl.text.trim()),
        maxMin: int.tryParse(_maxCtrl.text.trim()),
        bufferMin: int.tryParse(_bufferCtrl.text.trim()) ?? 0,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } on ServiceTreeException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allNodes = AppScope.of(context).serviceNodes;
    final inherited =
        ServiceTreeService.inheritedPriceAncestor(allNodes, widget.parentId);
    final isEditing = widget.existingNode != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Service Node' : 'Add Service Node'),
      ),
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
                        labelText: 'Service / Category Name *',
                      ),
                      validator: (v) =>
                          Validators.requiredText(v, 'Service name'),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: SwitchListTile(
                        title: const Text('Does this have subcategories?'),
                        subtitle: const Text(
                          'Turn ON for a category branch, OFF for a bookable final item.',
                        ),
                        value: _hasChildren,
                        onChanged: (v) => setState(() => _hasChildren = v),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_hasChildren) ...[
                      Card(
                        child: SwitchListTile(
                          title: const Text(
                            'Do all subcategories have the same price?',
                          ),
                          subtitle: const Text(
                            'Children inherit this common price automatically.',
                          ),
                          value: _samePrice,
                          onChanged: (v) => setState(() => _samePrice = v),
                        ),
                      ),
                      if (_samePrice) ...[
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _commonPriceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Common Price *',
                          ),
                          validator: (v) => _samePrice
                              ? Validators.positiveInt(v, 'Common price')
                              : null,
                        ),
                      ],
                    ] else ...[
                      if (inherited != null)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF5F3),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFB5DDD6)),
                          ),
                          child: Text(
                            'Price inherited from "${inherited.name}": ${inherited.commonPrice}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0F514B),
                            ),
                          ),
                        )
                      else
                        TextFormField(
                          controller: _ownPriceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Price *',
                          ),
                          validator: (v) =>
                              Validators.positiveInt(v, 'Price'),
                        ),
                      const SizedBox(height: 18),
                      const Text(
                        'Time Rule *',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        children: [
                          ChoiceChip(
                            label: const Text('Fixed Duration'),
                            selected: _timeType == ServiceTimeType.fixed,
                            onSelected: (_) => setState(
                              () => _timeType = ServiceTimeType.fixed,
                            ),
                          ),
                          ChoiceChip(
                            label: const Text('Dynamic Range + Buffer'),
                            selected: _timeType == ServiceTimeType.dynamicRange,
                            onSelected: (_) => setState(
                              () => _timeType = ServiceTimeType.dynamicRange,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_timeType == ServiceTimeType.fixed)
                        TextFormField(
                          controller: _durationCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Duration (minutes) *',
                          ),
                          validator: (v) =>
                              Validators.positiveInt(v, 'Duration'),
                        )
                      else ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _minCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Min (min) *',
                                ),
                                validator: (v) =>
                                    Validators.positiveInt(v, 'Min time'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _maxCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Max (min) *',
                                ),
                                validator: (v) =>
                                    Validators.positiveInt(v, 'Max time'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _bufferCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Buffer (min, optional)',
                            helperText: 'Added to max time for worst-case ETA.',
                          ),
                          validator: (v) =>
                              Validators.nonNegativeInt(v, 'Buffer'),
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(_saving ? 'Saving...' : 'Save Item'),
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
