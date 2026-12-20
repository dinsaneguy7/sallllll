import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/image_cache_service.dart';

void main() {
  group('ImageCacheService', () {
    test('validates http and https URLs only', () {
      expect(ImageCacheService.validateImageUrl(''), isNotNull);
      expect(ImageCacheService.validateImageUrl('ftp://example.com/a.jpg'), isNotNull);
      expect(ImageCacheService.validateImageUrl('not-a-url'), isNotNull);
      expect(ImageCacheService.validateImageUrl('https://example.com/a.jpg'), isNull);
      expect(ImageCacheService.validateImageUrl('http://example.com/a.png'), isNull);
    });

    test('encodes valid upload bytes and detects MIME type', () {
      final pngBytes = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      ]);
      final service = ImageCacheService();
      final result = service.encodeUploadBytes(pngBytes, fileName: 'hair.png');

      expect(result.cacheStatus, ImageCacheStatus.cached);
      expect(result.mimeType, 'image/png');
      expect(result.cachedBase64, base64Encode(pngBytes));
    });

    test('rejects oversized uploads (> 2 MB)', () {
      final bigBytes = Uint8List(ImageCacheService.maxBytes + 1);
      final service = ImageCacheService();

      expect(
        () => service.encodeUploadBytes(bigBytes, fileName: 'big.jpg'),
        throwsA(isA<ImageCacheException>()),
      );
    });

    test('fetches and caches URL response bytes offline', () async {
      final jpgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      final mockClient = MockClient((_) async {
        return http.Response.bytes(
          jpgBytes,
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      });

      final service = ImageCacheService(client: mockClient);
      final result = await service.fetchAndCacheUrl('https://example.com/cut.jpg');

      expect(result.cacheStatus, ImageCacheStatus.cached);
      expect(result.mimeType, 'image/jpeg');
      expect(result.cachedBase64, base64Encode(jpgBytes));
      expect(result.warning, isNull);
    });

    test('falls back to pendingCache gracefully when offline or blocked', () async {
      final mockClient = MockClient((_) async {
        throw Exception('Network unreachable');
      });

      final service = ImageCacheService(client: mockClient);
      final result = await service.fetchAndCacheUrl('https://example.com/cut.jpg');

      expect(result.cacheStatus, ImageCacheStatus.pendingCache);
      expect(result.cachedBase64, isNull);
      expect(result.warning, isNotNull);
    });
  });
}
