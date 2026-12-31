import 'sync_config.dart';

/// Build-time Supabase configuration injected via `--dart-define`.
///
/// Normal shop owners, staff, and kiosks never see or type Supabase URLs, keys,
/// or UUIDs. Defaults are compiled in at CI build time and can only be
/// overridden from the Superadmin-only `/superadmin` console.
class SupabaseBuildConfig {
  const SupabaseBuildConfig._();

  static const String defaultUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://utauiiigbpkaqheypemq.supabase.co',
  );

  static const String defaultAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String defaultSyncModeRaw = String.fromEnvironment(
    'SYNC_MODE_DEFAULT',
    defaultValue: 'hybrid',
  );

  static const String defaultTenantId = String.fromEnvironment(
    'DEFAULT_TENANT_ID',
    defaultValue: '',
  );

  static const String defaultBranchId = String.fromEnvironment(
    'DEFAULT_BRANCH_ID',
    defaultValue: '',
  );

  static SyncMode get defaultSyncMode =>
      SyncModeCodec.fromDb(defaultSyncModeRaw);

  static bool get hasCompiledCredentials =>
      defaultUrl.trim().isNotEmpty && defaultAnonKey.trim().isNotEmpty;

  /// Fills missing fields on [stored] from build-time `--dart-define` defaults
  /// without overwriting values explicitly saved by a Superadmin.
  static SyncConfig applyDefaults(
    SyncConfig stored, {
    String url = defaultUrl,
    String anonKey = defaultAnonKey,
    String tenantId = defaultTenantId,
    String branchId = defaultBranchId,
    SyncMode? fallbackMode,
  }) {
    final trimmedUrl = stored.supabaseUrl?.trim() ?? '';
    final trimmedKey = stored.supabaseAnonKey?.trim() ?? '';
    final trimmedTenant = stored.tenantId?.trim() ?? '';
    final trimmedBranch = stored.branchId?.trim() ?? '';

    return stored.copyWith(
      mode: fallbackMode ?? stored.mode,
      supabaseUrl: trimmedUrl.isNotEmpty
          ? trimmedUrl
          : (url.trim().isNotEmpty ? url.trim() : null),
      supabaseAnonKey: trimmedKey.isNotEmpty
          ? trimmedKey
          : (anonKey.trim().isNotEmpty ? anonKey.trim() : null),
      tenantId: trimmedTenant.isNotEmpty
          ? trimmedTenant
          : (tenantId.trim().isNotEmpty ? tenantId.trim() : null),
      branchId: trimmedBranch.isNotEmpty
          ? trimmedBranch
          : (branchId.trim().isNotEmpty ? branchId.trim() : null),
    );
  }
}
