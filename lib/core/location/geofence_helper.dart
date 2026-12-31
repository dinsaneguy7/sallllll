import 'dart:math' as math;

import '../sync/sync_config.dart';

/// Pure-Dart Haversine geofence check (works on Android, Web, and VM tests
/// without native plugin overhead).
class GeofenceCheckResult {
  const GeofenceCheckResult({
    required this.allowed,
    required this.radiusMeters,
    this.distanceMeters,
    this.skipped = false,
    this.message,
  });

  final bool allowed;
  final int radiusMeters;
  final double? distanceMeters;
  final bool skipped;
  final String? message;
}

class GeofenceHelper {
  static const int defaultRadiusMeters = 10;
  static const double _earthRadiusMeters = 6371000.0;

  /// Computes great-circle distance in meters between two WGS84 coordinates.
  static double distanceMeters({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final rLat1 = _toRadians(lat1);
    final rLat2 = _toRadians(lat2);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusMeters * c;
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;

  /// Checks whether a staff device is allowed to sign in at the branch.
  ///
  /// - Always skipped in [SyncMode.offlineOnly].
  /// - Skipped if the branch has not yet recorded GPS coordinates.
  /// - Otherwise requires valid device coordinates within [radiusMeters].
  static GeofenceCheckResult evaluateStaffAccess({
    required SyncMode mode,
    required double? shopLat,
    required double? shopLon,
    required double? deviceLat,
    required double? deviceLon,
    int radiusMeters = defaultRadiusMeters,
  }) {
    final effectiveRadius = radiusMeters < 5 ? 5 : radiusMeters;

    if (mode == SyncMode.offlineOnly) {
      return GeofenceCheckResult(
        allowed: true,
        skipped: true,
        radiusMeters: effectiveRadius,
        message: 'Geofence skipped in offline-only mode.',
      );
    }

    if (shopLat == null || shopLon == null) {
      return GeofenceCheckResult(
        allowed: true,
        skipped: true,
        radiusMeters: effectiveRadius,
        message: 'Shop GPS location is not configured yet.',
      );
    }

    if (deviceLat == null || deviceLon == null) {
      return GeofenceCheckResult(
        allowed: false,
        radiusMeters: effectiveRadius,
        message:
            'Location verification is required to sign in on this staff device.',
      );
    }

    final dist = distanceMeters(
      lat1: shopLat,
      lon1: shopLon,
      lat2: deviceLat,
      lon2: deviceLon,
    );

    if (dist <= effectiveRadius) {
      return GeofenceCheckResult(
        allowed: true,
        distanceMeters: dist,
        radiusMeters: effectiveRadius,
        message: 'Inside shop area (${dist.round()}m of ${effectiveRadius}m).',
      );
    }

    return GeofenceCheckResult(
      allowed: false,
      distanceMeters: dist,
      radiusMeters: effectiveRadius,
      message:
          'You are ${dist.round()}m away from the shop. Move within ${effectiveRadius}m to sign in.',
    );
  }
}

/// Helper for globally unique tenant-prefixed user codes:
/// - Owner / Admin: `<PREFIX>-A01`
/// - Staff:         `<PREFIX>-S01`
class PrefixedCodeHelper {
  static final RegExp prefixPattern = RegExp(r'^[A-Z]{3}$');
  static final RegExp ownerCodePattern = RegExp(r'^[A-Z]{3}-A[0-9]{2,}$');
  static final RegExp staffCodePattern = RegExp(r'^[A-Z]{3}-S[0-9]{2,}$');

  static String derivePrefix(String shopName) {
    final letters = shopName.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
    if (letters.length >= 3) return letters.substring(0, 3);
    return letters.padRight(3, 'X');
  }

  static String formatOwnerCode(String prefix, int sequence) {
    final pfx = prefixPattern.hasMatch(prefix.toUpperCase())
        ? prefix.toUpperCase()
        : derivePrefix(prefix);
    return '$pfx-A${sequence.toString().padLeft(2, '0')}';
  }

  static String formatStaffCode(String prefix, int sequence) {
    final pfx = prefixPattern.hasMatch(prefix.toUpperCase())
        ? prefix.toUpperCase()
        : derivePrefix(prefix);
    return '$pfx-S${sequence.toString().padLeft(2, '0')}';
  }

  static String normalize(String raw) => raw.trim().toUpperCase();

  static String? extractPrefix(String code) {
    final normalized = normalize(code);
    if (normalized.length >= 4 && normalized[3] == '-') {
      final candidate = normalized.substring(0, 3);
      if (prefixPattern.hasMatch(candidate)) return candidate;
    }
    return null;
  }
}
