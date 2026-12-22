import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/models.dart';

/// Offline-first thumbnail widget for [ServiceNodeImage].
/// Prefers locally cached bytes (`cachedBase64`) so visuals render with zero
/// internet access, and falls back to `sourceUrl` if caching is still pending.
class ServiceImageThumbnail extends StatelessWidget {
  const ServiceImageThumbnail({
    super.key,
    required this.image,
    this.width = 44,
    this.height = 44,
    this.borderRadius = 8,
    this.fit = BoxFit.cover,
  });

  final ServiceNodeImage? image;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final img = image;
    if (img == null) {
      return _placeholder(Icons.image_outlined);
    }

    Widget content;
    if (img.isOfflineReady) {
      try {
        final bytes = base64Decode(img.cachedBase64!);
        content = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => _placeholder(Icons.broken_image_outlined),
        );
      } catch (_) {
        content = _placeholder(Icons.broken_image_outlined);
      }
    } else if (img.sourceUrl != null && img.sourceUrl!.isNotEmpty) {
      content = Image.network(
        img.sourceUrl!,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _placeholder(Icons.cloud_off_outlined),
      );
    } else {
      content = _placeholder(Icons.image_not_supported_outlined);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: content,
      ),
    );
  }

  Widget _placeholder(IconData icon) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3F1),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        icon,
        size: width * 0.5,
        color: const Color(0xFF0F766E),
      ),
    );
  }
}
