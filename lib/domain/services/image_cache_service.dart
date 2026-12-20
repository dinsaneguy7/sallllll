import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/models.dart';

class ImageCacheException implements Exception {
  ImageCacheException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ImageCacheResult {
  const ImageCacheResult({
    this.cachedBase64,
    this.mimeType,
    required this.cacheStatus,
    this.warning,
  });

  final String? cachedBase64;
  final String? mimeType;
  final ImageCacheStatus cacheStatus;
  final String? warning;
}

/// Validates uploaded images and fetches/caches URL-based service visuals
/// locally so they render 100% offline after initial download.
class ImageCacheService {
  ImageCacheService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Max raw image size (2 MB) to keep offline local storage responsive.
  static const int maxBytes = 2 * 1024 * 1024;
  static const Duration fetchTimeout = Duration(seconds: 10);

  static String? validateImageUrl(String? rawUrl) {
    final trimmed = (rawUrl ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Image URL is required.';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return 'Enter a valid http:// or https:// image URL.';
    }
    return null;
  }

  static String? detectMimeType(
    Uint8List bytes, {
    String? contentTypeHeader,
    String? fileName,
  }) {
    if (contentTypeHeader != null && contentTypeHeader.trim().isNotEmpty) {
      final clean = contentTypeHeader.split(';').first.trim().toLowerCase();
      if (clean.startsWith('image/')) return clean;
    }

    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }

    final lowerName = (fileName ?? '').toLowerCase();
    if (lowerName.endsWith('.jpg') || lowerName.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lowerName.endsWith('.png')) return 'image/png';
    if (lowerName.endsWith('.webp')) return 'image/webp';
    if (lowerName.endsWith('.gif')) return 'image/gif';
    return null;
  }

  /// Validates and encodes user-uploaded image bytes for offline storage.
  ImageCacheResult encodeUploadBytes(Uint8List bytes, {String? fileName}) {
    if (bytes.isEmpty) {
      throw ImageCacheException('Selected image is empty.');
    }
    if (bytes.length > maxBytes) {
      throw ImageCacheException(
        'Image is too large (max 2 MB). Please choose a smaller image.',
      );
    }
    final mime = detectMimeType(bytes, fileName: fileName) ?? 'image/jpeg';
    return ImageCacheResult(
      cachedBase64: base64Encode(bytes),
      mimeType: mime,
      cacheStatus: ImageCacheStatus.cached,
    );
  }

  /// Fetches an image URL once and caches the bytes locally for offline use.
  /// If offline or blocked by CORS on Web, returns [ImageCacheStatus.pendingCache]
  /// gracefully without throwing.
  Future<ImageCacheResult> fetchAndCacheUrl(String rawUrl) async {
    final err = validateImageUrl(rawUrl);
    if (err != null) {
      throw ImageCacheException(err);
    }
    final url = rawUrl.trim();
    try {
      final response = await _client.get(Uri.parse(url)).timeout(fetchTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return ImageCacheResult(
          cacheStatus: ImageCacheStatus.pendingCache,
          warning:
              'Saved link, but could not download for offline use (HTTP ${response.statusCode}).',
        );
      }
      final bytes = response.bodyBytes;
      if (bytes.isEmpty) {
        return const ImageCacheResult(
          cacheStatus: ImageCacheStatus.failed,
          warning: 'The link returned an empty response.',
        );
      }
      if (bytes.length > maxBytes) {
        throw ImageCacheException(
          'Linked image is too large (max 2 MB) to cache offline.',
        );
      }
      final mime = detectMimeType(
        bytes,
        contentTypeHeader: response.headers['content-type'],
        fileName: url,
      );
      if (mime == null) {
        return const ImageCacheResult(
          cacheStatus: ImageCacheStatus.pendingCache,
          warning:
              'Saved link, but response did not look like a standard image.',
        );
      }
      return ImageCacheResult(
        cachedBase64: base64Encode(bytes),
        mimeType: mime,
        cacheStatus: ImageCacheStatus.cached,
      );
    } on ImageCacheException {
      rethrow;
    } catch (_) {
      return const ImageCacheResult(
        cacheStatus: ImageCacheStatus.pendingCache,
        warning:
            'Saved link only (offline or blocked by host). Tap retry when online.',
      );
    }
  }
}
