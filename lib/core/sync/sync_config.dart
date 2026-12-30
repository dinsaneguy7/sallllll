import 'dart:convert';

/// Storage / sync operating mode for KioskKhata v2.0.
///
/// - [offlineOnly]: 100% local on-device operation. Zero network calls.
/// - [hybrid]: Default. Offline-first local writes + automatic background
///   sync to Supabase when online (with Realtime delta updates).
/// - [cloudOnly]: Direct Supabase reads/writes. Requires active connectivity
///   and fails closed rather than silently diverging locally.
enum SyncMode {
  offlineOnly,
  hybrid,
  cloudOnly,
}

extension SyncModeCodec on SyncMode {
  String get dbValue => switch (this) {
        SyncMode.offlineOnly => 'offline_only',
        SyncMode.hybrid => 'hybrid',
        SyncMode.cloudOnly => 'cloud_only',
      };

  String get label => switch (this) {
        SyncMode.offlineOnly => 'Offline Only',
        SyncMode.hybrid => 'Hybrid (Recommended)',
        SyncMode.cloudOnly => 'Cloud Only',
      };

  String get shortDescription => switch (this) {
        SyncMode.offlineOnly =>
          'All data stays on this device only. No internet required.',
        SyncMode.hybrid =>
          'Works offline-first and automatically syncs with Supabase when online.',
        SyncMode.cloudOnly =>
          'Always reads and writes directly to Supabase across all devices.',
      };

  bool get usesLocalDatabase =>
      this == SyncMode.offlineOnly || this == SyncMode.hybrid;

  bool get usesCloudSync =>
      this == SyncMode.hybrid || this == SyncMode.cloudOnly;

  bool get requiresOnline => this == SyncMode.cloudOnly;

  static SyncMode fromDb(String? raw) => switch (raw) {
        'offline_only' => SyncMode.offlineOnly,
        'cloud_only' => SyncMode.cloudOnly,
        _ => SyncMode.hybrid,
      };
}

/// Role assigned to this physical device within a multi-branch SaaS tenant.
enum DeviceRole {
  kiosk,
  owner,
  staff,
}

extension DeviceRoleCodec on DeviceRole {
  String get dbValue => switch (this) {
        DeviceRole.kiosk => 'kiosk',
        DeviceRole.owner => 'owner',
        DeviceRole.staff => 'staff',
      };

  static DeviceRole fromDb(String? raw) => switch (raw) {
        'kiosk' => DeviceRole.kiosk,
        'staff' => DeviceRole.staff,
        _ => DeviceRole.owner,
      };
}

/// Per-device runtime configuration for KioskKhata v2.0 sync & multi-branch routing.
class SyncConfig {
  const SyncConfig({
    this.mode = SyncMode.hybrid,
    this.supabaseUrl,
    this.supabaseAnonKey,
    this.tenantId,
    this.branchId,
    this.deviceId,
    this.deviceName,
    this.deviceRole = DeviceRole.owner,
    this.lastSyncedAt,
  });

  final SyncMode mode;
  final String? supabaseUrl;
  final String? supabaseAnonKey;
  final String? tenantId;
  final String? branchId;
  final String? deviceId;
  final String? deviceName;
  final DeviceRole deviceRole;
  final String? lastSyncedAt;

  /// True when the Supabase URL and publishable/anon key are both provided.
  bool get hasCredentials =>
      (supabaseUrl?.trim().isNotEmpty ?? false) &&
      (supabaseAnonKey?.trim().isNotEmpty ?? false);

  /// True when cloud sync can actually execute against a specific tenant branch.
  bool get isCloudReady =>
      mode.usesCloudSync &&
      hasCredentials &&
      (tenantId?.trim().isNotEmpty ?? false) &&
      (branchId?.trim().isNotEmpty ?? false);

  SyncConfig copyWith({
    SyncMode? mode,
    String? supabaseUrl,
    bool clearSupabaseUrl = false,
    String? supabaseAnonKey,
    bool clearSupabaseAnonKey = false,
    String? tenantId,
    bool clearTenantId = false,
    String? branchId,
    bool clearBranchId = false,
    String? deviceId,
    String? deviceName,
    DeviceRole? deviceRole,
    String? lastSyncedAt,
    bool clearLastSyncedAt = false,
  }) {
    return SyncConfig(
      mode: mode ?? this.mode,
      supabaseUrl: clearSupabaseUrl ? null : (supabaseUrl ?? this.supabaseUrl),
      supabaseAnonKey: clearSupabaseAnonKey
          ? null
          : (supabaseAnonKey ?? this.supabaseAnonKey),
      tenantId: clearTenantId ? null : (tenantId ?? this.tenantId),
      branchId: clearBranchId ? null : (branchId ?? this.branchId),
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      deviceRole: deviceRole ?? this.deviceRole,
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.dbValue,
        'supabase_url': supabaseUrl,
        'supabase_anon_key': supabaseAnonKey,
        'tenant_id': tenantId,
        'branch_id': branchId,
        'device_id': deviceId,
        'device_name': deviceName,
        'device_role': deviceRole.dbValue,
        'last_synced_at': lastSyncedAt,
      };

  String toEncodedJson() => jsonEncode(toJson());

  factory SyncConfig.fromJson(Map<String, dynamic> map) => SyncConfig(
        mode: SyncModeCodec.fromDb(map['mode'] as String?),
        supabaseUrl: map['supabase_url'] as String?,
        supabaseAnonKey: map['supabase_anon_key'] as String?,
        tenantId: map['tenant_id'] as String?,
        branchId: map['branch_id'] as String?,
        deviceId: map['device_id'] as String?,
        deviceName: map['device_name'] as String?,
        deviceRole: DeviceRoleCodec.fromDb(map['device_role'] as String?),
        lastSyncedAt: map['last_synced_at'] as String?,
      );

  factory SyncConfig.fromEncodedJson(String raw) =>
      SyncConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
