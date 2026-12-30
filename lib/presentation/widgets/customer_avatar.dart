import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Displays an optional locally-stored customer photo (`photoBase64`, `v1.9`).
/// When tapped (and [enableZoom] is true), opens a full preview dialog so staff
/// can quickly recognize walk-in customers who registered by photo instead of typing a name.
class CustomerAvatar extends StatelessWidget {
  const CustomerAvatar({
    super.key,
    required this.photoBase64,
    this.size = 34,
    this.borderRadius = 999,
    this.label,
    this.enableZoom = true,
  });

  final String? photoBase64;
  final double size;
  final double borderRadius;
  final String? label;
  final bool enableZoom;

  @override
  Widget build(BuildContext context) {
    final raw = photoBase64;
    if (raw == null || raw.isEmpty) {
      return const SizedBox.shrink();
    }

    Uint8List? bytes;
    try {
      bytes = base64Decode(raw);
    } catch (_) {
      return const SizedBox.shrink();
    }

    final avatar = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: const Color(0xFFEAF3F1),
          child: Icon(
            Icons.person_outline_rounded,
            size: size * 0.55,
            color: const Color(0xFF0F766E),
          ),
        ),
      ),
    );

    if (!enableZoom) return avatar;

    final imageBytes = bytes;
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420, maxWidth: 420),
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label ?? 'Customer Photo',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      child: avatar,
    );
  }
}
