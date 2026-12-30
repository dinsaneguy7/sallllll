import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/sync/sync_config.dart';

void main() {
  group('SyncMode', () {
    test('defaults to hybrid when unknown value decoded', () {
      expect(SyncModeCodec.fromDb(null), SyncMode.hybrid);
      expect(SyncModeCodec.fromDb('unknown'), SyncMode.hybrid);
    });

    test('round-trips all modes and capability flags', () {
      for (final mode in SyncMode.values) {
        expect(SyncModeCodec.fromDb(mode.dbValue), mode);
      }
      expect(SyncMode.offlineOnly.usesLocalDatabase, isTrue);
      expect(SyncMode.offlineOnly.usesCloudSync, isFalse);
      expect(SyncMode.offlineOnly.requiresOnline, isFalse);

      expect(SyncMode.hybrid.usesLocalDatabase, isTrue);
      expect(SyncMode.hybrid.usesCloudSync, isTrue);
      expect(SyncMode.hybrid.requiresOnline, isFalse);

      expect(SyncMode.cloudOnly.usesLocalDatabase, isFalse);
      expect(SyncMode.cloudOnly.usesCloudSync, isTrue);
      expect(SyncMode.cloudOnly.requiresOnline, isTrue);
    });
  });

  group('SyncConfig', () {
    test('computes isCloudReady only when mode, credentials, and scope exist', () {
      const empty = SyncConfig();
      expect(empty.mode, SyncMode.hybrid);
      expect(empty.hasCredentials, isFalse);
      expect(empty.isCloudReady, isFalse);

      const configured = SyncConfig(
        mode: SyncMode.hybrid,
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'anon-key',
        tenantId: 'tenant-1',
        branchId: 'branch-1',
      );
      expect(configured.hasCredentials, isTrue);
      expect(configured.isCloudReady, isTrue);

      final offline = configured.copyWith(mode: SyncMode.offlineOnly);
      expect(offline.isCloudReady, isFalse);
    });

    test('serializes and deserializes cleanly', () {
      const config = SyncConfig(
        mode: SyncMode.cloudOnly,
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'anon-key',
        tenantId: 'tenant-1',
        branchId: 'branch-1',
        deviceId: 'dev-1',
        deviceName: 'Front Kiosk',
        deviceRole: DeviceRole.kiosk,
        lastSyncedAt: '2026-12-30T17:00:00Z',
      );

      final restored = SyncConfig.fromEncodedJson(config.toEncodedJson());
      expect(restored.mode, SyncMode.cloudOnly);
      expect(restored.supabaseUrl, config.supabaseUrl);
      expect(restored.supabaseAnonKey, config.supabaseAnonKey);
      expect(restored.tenantId, config.tenantId);
      expect(restored.branchId, config.branchId);
      expect(restored.deviceId, config.deviceId);
      expect(restored.deviceName, config.deviceName);
      expect(restored.deviceRole, DeviceRole.kiosk);
      expect(restored.lastSyncedAt, config.lastSyncedAt);
    });
  });
}
