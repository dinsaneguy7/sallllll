import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../domain/services/image_cache_service.dart';

/// Full-screen live camera capture page for walk-in customers (`v1.9`).
/// Uses the device/webcam directly via `camera` (`enableAudio: false`) instead
/// of a file upload dialog, returning a compressed base64 string on capture.
class CustomerCameraCaptureScreen extends StatefulWidget {
  const CustomerCameraCaptureScreen({super.key});

  @override
  State<CustomerCameraCaptureScreen> createState() =>
      _CustomerCameraCaptureScreenState();
}

class _CustomerCameraCaptureScreenState
    extends State<CustomerCameraCaptureScreen> {
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIndex = 0;
  CameraController? _controller;
  bool _initializing = true;
  bool _takingPicture = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera({int? cameraIndex}) async {
    setState(() {
      _initializing = true;
      _error = null;
    });

    final old = _controller;
    _controller = null;
    await old?.dispose();

    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializing = false;
          _error = 'No camera was found on this device.';
        });
        return;
      }

      if (cameraIndex != null) {
        _selectedCameraIndex = cameraIndex % _cameras.length;
      } else {
        final frontIdx = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
        );
        _selectedCameraIndex = frontIdx >= 0 ? frontIdx : 0;
      }

      final controller = CameraController(
        _cameras[_selectedCameraIndex],
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('access');
      setState(() {
        _initializing = false;
        _error = denied
            ? 'Camera permission was blocked. Please allow camera access and tap Retry.'
            : (e.description ?? 'Could not start the camera.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = 'Could not open the camera on this device.';
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializing || _takingPicture) return;
    await _initCamera(cameraIndex: _selectedCameraIndex + 1);
  }

  Future<void> _takePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _takingPicture) {
      return;
    }

    setState(() {
      _takingPicture = true;
      _error = null;
    });

    final cacheService = AppScope.read(context).imageCacheService;
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      final encoded = cacheService.encodeUploadBytes(
        bytes,
        fileName: file.name,
      );
      if (!mounted) return;
      Navigator.pop(context, encoded.cachedBase64);
    } on ImageCacheException catch (e) {
      if (!mounted) return;
      setState(() {
        _takingPicture = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _takingPicture = false;
        _error = 'Could not capture photo. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final canPreview = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Take Your Photo'),
        actions: [
          if (_cameras.length > 1)
            IconButton(
              tooltip: 'Switch camera',
              onPressed: _initializing || _takingPicture ? null : _switchCamera,
              icon: const Icon(Icons.cameraswitch_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_initializing)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 14),
                    Text(
                      'Starting camera...',
                      style: TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                  ],
                ),
              )
            else if (_error != null && !canPreview)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        size: 56,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _initCamera(),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                          ),
                          OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                            ),
                            child: const Text('Back'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else if (canPreview)
              Center(child: CameraPreview(controller)),

            if (canPreview)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xCC000000), Color(0x00000000)],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_error != null) ...[
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFEE4E2),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const Text(
                        'Tap the button to take your photo',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: _takingPicture ? null : _takePhoto,
                        child: Container(
                          width: 82,
                          height: 82,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                          ),
                          child: Container(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                            child: _takingPicture
                                ? const Center(
                                    child: SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: Color(0xFF0F766E),
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 34,
                                    color: Color(0xFF0F514B),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
