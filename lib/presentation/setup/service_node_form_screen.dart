import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/app.dart';
import '../../core/validation/validators.dart';
import '../../domain/models/models.dart';
import '../../domain/services/image_cache_service.dart';
import '../../domain/services/service_tree_service.dart';
import '../widgets/service_image_thumbnail.dart';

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

  final _imagePicker = ImagePicker();

  bool _hasChildren = false;
  bool _samePrice = false;
  bool _sameVisuals = false;
  ServiceTimeType _timeType = ServiceTimeType.fixed;
  List<ServiceNodeImage> _images = [];
  bool _initialized = false;
  bool _saving = false;
  bool _loadingImage = false;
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
      _sameVisuals = n.sameVisuals;
      if (n.commonPrice != null) _commonPriceCtrl.text = '${n.commonPrice}';
      if (n.ownPrice != null) _ownPriceCtrl.text = '${n.ownPrice}';
      if (n.timeType != null) _timeType = n.timeType!;
      if (n.durationMin != null) _durationCtrl.text = '${n.durationMin}';
      if (n.minMin != null) _minCtrl.text = '${n.minMin}';
      if (n.maxMin != null) _maxCtrl.text = '${n.maxMin}';
      _bufferCtrl.text = '${n.bufferMin}';
      final allImages = AppScope.read(context).serviceNodeImages;
      _images = allImages.where((i) => i.serviceNodeId == n.id).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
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
      final controller = AppScope.read(context);
      final inheritedVisuals = ServiceTreeService.inheritedVisualsAncestor(
        controller.serviceNodes,
        widget.parentId,
      );
      final ownsVisuals =
          inheritedVisuals == null && (!_hasChildren || _sameVisuals);

      await controller.saveServiceNode(
        existingId: widget.existingNode?.id,
        parentId: widget.parentId,
        name: _nameCtrl.text,
        hasChildren: _hasChildren,
        samePrice: _samePrice,
        sameVisuals: _sameVisuals,
        commonPrice: int.tryParse(_commonPriceCtrl.text.trim()),
        ownPrice: int.tryParse(_ownPriceCtrl.text.trim()),
        timeType: _hasChildren ? null : _timeType,
        durationMin: int.tryParse(_durationCtrl.text.trim()),
        minMin: int.tryParse(_minCtrl.text.trim()),
        maxMin: int.tryParse(_maxCtrl.text.trim()),
        bufferMin: int.tryParse(_bufferCtrl.text.trim()) ?? 0,
        images: ownsVisuals ? _images : null,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } on ServiceTreeException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickUploadImage() async {
    setState(() {
      _loadingImage = true;
      _error = null;
    });
    final cacheService = AppScope.read(context).imageCacheService;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 75,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final result = cacheService.encodeUploadBytes(
        bytes,
        fileName: picked.name,
      );
      if (!mounted) return;
      setState(() {
        _images = [
          ..._images,
          ServiceNodeImage(
            id: 'img_${DateTime.now().microsecondsSinceEpoch}',
            serviceNodeId: widget.existingNode?.id ?? '',
            sourceType: ImageSourceType.upload,
            cachedBase64: result.cachedBase64,
            cacheStatus: result.cacheStatus,
            mimeType: result.mimeType,
            sortOrder: _images.length,
            createdAt: DateTime.now().toUtc().toIso8601String(),
          ),
        ];
      });
    } on ImageCacheException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not read the selected image.');
      }
    } finally {
      if (mounted) setState(() => _loadingImage = false);
    }
  }

  Future<void> _addImageFromUrl() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => const _AddImageUrlDialog(),
    );
    if (url == null || url.isEmpty || !mounted) return;

    setState(() {
      _loadingImage = true;
      _error = null;
    });
    try {
      final cacheService = AppScope.read(context).imageCacheService;
      final result = await cacheService.fetchAndCacheUrl(url);
      if (!mounted) return;
      setState(() {
        _images = [
          ..._images,
          ServiceNodeImage(
            id: 'img_${DateTime.now().microsecondsSinceEpoch}',
            serviceNodeId: widget.existingNode?.id ?? '',
            sourceType: ImageSourceType.url,
            sourceUrl: url,
            cachedBase64: result.cachedBase64,
            cacheStatus: result.cacheStatus,
            mimeType: result.mimeType,
            sortOrder: _images.length,
            createdAt: DateTime.now().toUtc().toIso8601String(),
          ),
        ];
      });
      if (result.warning != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.warning!)),
        );
      }
    } on ImageCacheException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loadingImage = false);
    }
  }

  Future<void> _retryCache(int index) async {
    final target = _images[index];
    if (target.sourceUrl == null || target.sourceUrl!.isEmpty) return;
    setState(() {
      _loadingImage = true;
      _error = null;
    });
    try {
      final cacheService = AppScope.read(context).imageCacheService;
      final result = await cacheService.fetchAndCacheUrl(target.sourceUrl!);
      if (!mounted) return;
      setState(() {
        final updated = [..._images];
        updated[index] = target.copyWith(
          cachedBase64: result.cachedBase64,
          cacheStatus: result.cacheStatus,
          mimeType: result.mimeType,
        );
        _images = updated;
      });
      if (result.warning != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.warning!)),
        );
      }
    } on ImageCacheException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loadingImage = false);
    }
  }

  void _removeImage(int index) {
    setState(() {
      final updated = [..._images]..removeAt(index);
      _images = updated;
    });
  }

  void _moveImage(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _images.length) return;
    setState(() {
      final updated = [..._images];
      final item = updated.removeAt(index);
      updated.insert(next, item);
      _images = updated;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final allNodes = controller.serviceNodes;
    final inherited =
        ServiceTreeService.inheritedPriceAncestor(allNodes, widget.parentId);
    final inheritedVisuals =
        ServiceTreeService.inheritedVisualsAncestor(allNodes, widget.parentId);
    final inheritedImages = inheritedVisuals == null
        ? const <ServiceNodeImage>[]
        : (controller.serviceNodeImages
            .where((i) => i.serviceNodeId == inheritedVisuals.id)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));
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
                      ],
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _bufferCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Buffer (min, optional)',
                          helperText:
                              'Passive wait time (frees staff to serve others during buffer).',
                        ),
                        validator: (v) =>
                            Validators.nonNegativeInt(v, 'Buffer'),
                      ),
                      const SizedBox(height: 18),
                      _buildVisualsSection(
                        inheritedVisuals: inheritedVisuals,
                        inheritedImages: inheritedImages,
                      ),
                    ],
                    if (_hasChildren) ...[
                      const SizedBox(height: 14),
                      _buildVisualsSection(
                        inheritedVisuals: inheritedVisuals,
                        inheritedImages: inheritedImages,
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: (_saving || _loadingImage) ? null : _save,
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

  Widget _buildVisualsSection({
    required ServiceNode? inheritedVisuals,
    required List<ServiceNodeImage> inheritedImages,
  }) {
    if (inheritedVisuals != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF5F3),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFB5DDD6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Visuals inherited from "${inheritedVisuals.name}" (${inheritedImages.length} image(s))',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F514B),
              ),
            ),
            if (inheritedImages.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: inheritedImages.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ServiceImageThumbnail(
                    image: inheritedImages[i],
                    width: 72,
                    height: 72,
                    borderRadius: 10,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final showGallery = !_hasChildren || _sameVisuals;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasChildren)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Same visuals for all subcategories?'),
                subtitle: const Text(
                  'Children inherit these images automatically.',
                ),
                value: _sameVisuals,
                onChanged: (v) => setState(() => _sameVisuals = v),
              )
            else
              const Text(
                'Service Visuals (optional)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
            if (showGallery) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loadingImage ? null : _pickUploadImage,
                    icon: const Icon(Icons.upload_outlined),
                    label: const Text('Upload Image'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _loadingImage ? null : _addImageFromUrl,
                    icon: const Icon(Icons.link),
                    label: const Text('Add Link'),
                  ),
                  if (_loadingImage)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
              if (_images.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _images.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, index) {
                      final img = _images[index];
                      return Column(
                        children: [
                          Stack(
                            children: [
                              ServiceImageThumbnail(
                                image: img,
                                width: 88,
                                height: 88,
                                borderRadius: 10,
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: InkWell(
                                  onTap: () => _removeImage(index),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: const BoxDecoration(
                                      color: Color(0xCC000000),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (index > 0)
                                InkWell(
                                  onTap: () => _moveImage(index, -1),
                                  child: const Icon(
                                    Icons.arrow_left,
                                    size: 18,
                                  ),
                                ),
                              InkWell(
                                onTap: img.isOfflineReady
                                    ? null
                                    : () => _retryCache(index),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: img.isOfflineReady
                                        ? const Color(0xFFEAF5F3)
                                        : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    img.isOfflineReady ? 'Offline' : 'Retry',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: img.isOfflineReady
                                          ? const Color(0xFF0F766E)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ),
                              if (index < _images.length - 1)
                                InkWell(
                                  onTap: () => _moveImage(index, 1),
                                  child: const Icon(
                                    Icons.arrow_right,
                                    size: 18,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _AddImageUrlDialog extends StatefulWidget {
  const _AddImageUrlDialog();

  @override
  State<_AddImageUrlDialog> createState() => _AddImageUrlDialogState();
}

class _AddImageUrlDialogState extends State<_AddImageUrlDialog> {
  final _urlCtrl = TextEditingController();

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Image Link'),
      content: TextField(
        controller: _urlCtrl,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          labelText: 'Image URL (https://...)',
          hintText: 'https://example.com/service.jpg',
          helperText: 'Downloaded and saved locally for offline use.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _urlCtrl.text.trim()),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
