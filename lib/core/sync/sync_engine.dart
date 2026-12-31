import 'dart:async';

import '../../domain/models/models.dart';
import '../db/app_database.dart';
import 'supabase_realtime_listener.dart';
import 'supabase_rest_client.dart';
import 'sync_config.dart';
import 'sync_mappers.dart';

enum SyncState {
  disabled,
  idle,
  syncing,
  synced,
  offline,
  error,
}

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    this.state = SyncState.idle,
    this.mode = SyncMode.hybrid,
    this.lastSyncedAt,
    this.lastError,
    this.realtimeConnected = false,
    this.hasPendingChanges = false,
  });

  final SyncState state;
  final SyncMode mode;
  final String? lastSyncedAt;
  final String? lastError;
  final bool realtimeConnected;
  final bool hasPendingChanges;

  String get label => switch (state) {
        SyncState.disabled =>
          mode == SyncMode.offlineOnly ? 'Offline Only' : 'Not Configured',
        SyncState.idle => 'Ready to Sync',
        SyncState.syncing => 'Syncing...',
        SyncState.synced => 'Synced',
        SyncState.offline => 'Offline (Queued)',
        SyncState.error => 'Sync Error',
      };

  SyncStatusSnapshot copyWith({
    SyncState? state,
    SyncMode? mode,
    String? lastSyncedAt,
    String? lastError,
    bool clearError = false,
    bool? realtimeConnected,
    bool? hasPendingChanges,
  }) {
    return SyncStatusSnapshot(
      state: state ?? this.state,
      mode: mode ?? this.mode,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      realtimeConnected: realtimeConnected ?? this.realtimeConnected,
      hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
    );
  }
}

typedef RestClientBuilder = SupabaseRestClient Function(
  SyncConfig config,
  String? accessToken,
);

/// Orchestrates KioskKhata v2.0 bidirectional sync between the local
/// [AppDatabase] and Supabase PostgreSQL + Realtime according to [SyncMode].
///
/// - `offlineOnly`: zero network calls.
/// - `hybrid` (default): local writes first, debounced background sync, graceful
///   offline fallback without blocking store operations.
/// - `cloudOnly`: requires active connectivity and throws [SyncException] when
///   unreachable or unconfigured.
class SyncEngine {
  SyncEngine({
    required this.db,
    this.onStatusChanged,
    this.onRemoteDataPulled,
    RestClientBuilder? restClientBuilder,
    this.debounceDuration = const Duration(milliseconds: 900),
    this.enableRealtime = true,
  }) : _restClientBuilder = restClientBuilder ?? _defaultRestBuilder;

  final AppDatabase db;
  final void Function(SyncStatusSnapshot status)? onStatusChanged;
  final Future<void> Function()? onRemoteDataPulled;
  final RestClientBuilder _restClientBuilder;
  final Duration debounceDuration;
  final bool enableRealtime;

  SyncConfig _config = const SyncConfig();
  String? _accessToken;
  SyncStatusSnapshot _status = const SyncStatusSnapshot();
  SupabaseRealtimeListener? _realtime;
  Timer? _debounceTimer;
  Timer? _realtimePullTimer;
  bool _syncInFlight = false;
  bool _syncQueued = false;

  SyncConfig get config => _config;
  SyncStatusSnapshot get status => _status;
  bool get hasAccessToken =>
      _accessToken != null && _accessToken!.trim().isNotEmpty;

  static SupabaseRestClient _defaultRestBuilder(
    SyncConfig config,
    String? accessToken,
  ) {
    return SupabaseRestClient(
      supabaseUrl: config.supabaseUrl!,
      anonKey: config.supabaseAnonKey!,
      accessToken: accessToken,
    );
  }

  void _emit(SyncStatusSnapshot next) {
    _status = next;
    onStatusChanged?.call(next);
  }

  Future<void> configure(SyncConfig config, {String? accessToken}) async {
    _config = config;
    if (accessToken != null) {
      _accessToken = accessToken;
    }
    await stopRealtime();

    if (config.mode == SyncMode.offlineOnly || !config.isCloudReady) {
      _emit(
        _status.copyWith(
          state: SyncState.disabled,
          mode: config.mode,
          lastSyncedAt: config.lastSyncedAt,
          realtimeConnected: false,
          clearError: true,
        ),
      );
      return;
    }

    _emit(
      _status.copyWith(
        state: SyncState.idle,
        mode: config.mode,
        lastSyncedAt: config.lastSyncedAt,
        clearError: true,
      ),
    );
    await startRealtime();
  }

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  Future<String> signIn({
    required String email,
    required String password,
  }) async {
    if (!_config.hasCredentials) {
      throw SyncException('Enter Supabase URL and Anon Key first.');
    }
    final client = _restClientBuilder(_config, null);
    try {
      final token = await client.signInWithPassword(
        email: email,
        password: password,
      );
      _accessToken = token;
      if (_config.isCloudReady) {
        await startRealtime();
      }
      return token;
    } finally {
      client.dispose();
    }
  }

  Future<bool> testConnection() async {
    if (!_config.hasCredentials) return false;
    final client = _restClientBuilder(_config, _accessToken);
    try {
      return await client.checkHealth();
    } finally {
      client.dispose();
    }
  }

  /// Marks local data as dirty and schedules a debounced background sync when
  /// running in `hybrid` or `cloudOnly` mode.
  void schedulePush() {
    if (!_config.isCloudReady) return;
    _emit(_status.copyWith(hasPendingChanges: true));
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      unawaited(syncNow());
    });
  }

  /// Throws when `mode == SyncMode.cloudOnly` and cloud sync is unavailable.
  Future<void> ensureCloudAvailableForWrite() async {
    if (!_config.mode.requiresOnline) return;
    if (!_config.isCloudReady) {
      throw SyncException(
        'Cloud-Only mode requires Supabase URL, key, tenant ID, and branch ID.',
      );
    }
    final ok = await testConnection();
    if (!ok) {
      _emit(
        _status.copyWith(
          state: SyncState.offline,
          lastError: 'Internet connection required in Cloud-Only mode.',
        ),
      );
      throw SyncException(
        'Cloud-Only mode is active and Supabase is unreachable.',
        isOffline: true,
      );
    }
  }

  /// Executes a full bidirectional sync: push local state -> pull remote deltas.
  Future<SyncStatusSnapshot> syncNow() async {
    if (_config.mode == SyncMode.offlineOnly || !_config.isCloudReady) {
      final disabled = _status.copyWith(
        state: SyncState.disabled,
        mode: _config.mode,
        realtimeConnected: false,
      );
      _emit(disabled);
      return disabled;
    }

    if (_syncInFlight) {
      _syncQueued = true;
      return _status;
    }

    _syncInFlight = true;
    _emit(_status.copyWith(state: SyncState.syncing, clearError: true));

    final client = _restClientBuilder(_config, _accessToken);
    try {
      await _pushAll(client);
      await _pullAll(client);

      final syncedAt = DateTime.now().toUtc().toIso8601String();
      _config = _config.copyWith(lastSyncedAt: syncedAt);
      await db.saveSyncConfig(_config);

      final okStatus = _status.copyWith(
        state: SyncState.synced,
        mode: _config.mode,
        lastSyncedAt: syncedAt,
        hasPendingChanges: false,
        clearError: true,
      );
      _emit(okStatus);
      await onRemoteDataPulled?.call();
      return okStatus;
    } on SyncException catch (e) {
      final next = _status.copyWith(
        state: e.isOffline ? SyncState.offline : SyncState.error,
        lastError: e.message,
      );
      _emit(next);
      return next;
    } catch (e) {
      final next = _status.copyWith(
        state: SyncState.error,
        lastError: e.toString(),
      );
      _emit(next);
      return next;
    } finally {
      client.dispose();
      _syncInFlight = false;
      if (_syncQueued) {
        _syncQueued = false;
        unawaited(syncNow());
      }
    }
  }

  Future<void> _pushAll(SupabaseRestClient client) async {
    final tenantId = _config.tenantId!.trim();
    final branchId = _config.branchId!.trim();
    final deviceId = _config.deviceId;

    final business = await db.getBusiness();
    if (business != null) {
      await client.upsertRows(
        'branches',
        [
          SyncMappers.businessToRow(
            business,
            tenantId: tenantId,
            branchId: branchId,
            deviceId: deviceId,
          ),
        ],
        onConflict: 'id',
      );
    }

    final staff = await db.getStaff(includeInactive: true);
    if (staff.isNotEmpty) {
      await client.upsertRows(
        'staff',
        staff
            .map((s) => SyncMappers.staffToRow(
                  s,
                  tenantId: tenantId,
                  branchId: branchId,
                  deviceId: deviceId,
                ))
            .toList(),
        onConflict: 'id',
      );
    }

    final owners = await db.getOwners();
    if (owners.isNotEmpty) {
      await client.upsertRows(
        'owners',
        owners
            .map((o) => SyncMappers.ownerToRow(
                  o,
                  tenantId: tenantId,
                  branchId: branchId,
                  deviceId: deviceId,
                ))
            .toList(),
        onConflict: 'id',
      );
    }

    final nodes = await db.getServiceNodes(includeInactive: true);
    if (nodes.isNotEmpty) {
      await client.upsertRows(
        'service_nodes',
        nodes
            .map((n) => SyncMappers.serviceNodeToRow(
                  n,
                  tenantId: tenantId,
                  branchId: branchId,
                  deviceId: deviceId,
                ))
            .toList(),
        onConflict: 'id',
      );
    }

    final images = await db.getServiceNodeImages();
    if (images.isNotEmpty) {
      await client.upsertRows(
        'service_node_images',
        images
            .map((img) => SyncMappers.serviceNodeImageToRow(
                  img,
                  tenantId: tenantId,
                  branchId: branchId,
                ))
            .toList(),
        onConflict: 'id',
      );
    }

    final permissions = await db.getPermissions();
    if (permissions.isNotEmpty) {
      await client.upsertRows(
        'staff_service_permissions',
        permissions
            .map((p) => SyncMappers.permissionToRow(
                  p,
                  tenantId: tenantId,
                  branchId: branchId,
                ))
            .toList(),
        onConflict: 'staff_id,service_node_id',
      );
    }

    final customers = await db.getQueueCustomers();
    if (customers.isNotEmpty) {
      await _pushQueueCustomersWithAutoBump(
        client,
        tenantId: tenantId,
        branchId: branchId,
        deviceId: deviceId,
      );
    }

    final logs = await db.getAttendanceLogs();
    if (logs.isNotEmpty) {
      await client.upsertRows(
        'attendance_logs',
        logs
            .map((l) => SyncMappers.attendanceLogToRow(
                  l,
                  tenantId: tenantId,
                  branchId: branchId,
                  deviceId: deviceId,
                ))
            .toList(),
        onConflict: 'id',
      );
    }
  }

  /// Pushes `daily_counters` and `queue_customers`. If Supabase rejects with
  /// HTTP 409 because another device already claimed the same
  /// `(branch_id, service_date, token_number)` while this device was offline,
  /// pulls the authoritative remote state, auto-bumps colliding offline tokens
  /// to the next free number (logging the change in `actionLogs`), updates the
  /// counter, and retries cleanly.
  Future<void> _pushQueueCustomersWithAutoBump(
    SupabaseRestClient client, {
    required String tenantId,
    required String branchId,
    required String? deviceId,
  }) async {
    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final customers = await db.getQueueCustomers();
      if (customers.isEmpty) return;

      final seenDates = <String>{};
      for (final c in customers) {
        if (seenDates.add(c.serviceDate)) {
          final counter = await db.getDailyCounter(
            c.businessId,
            c.serviceDate,
          );
          if (counter != null) {
            await client.upsertRows(
              'daily_counters',
              [
                SyncMappers.dailyCounterToRow(
                  counter,
                  tenantId: tenantId,
                  branchId: branchId,
                ),
              ],
              onConflict: 'branch_id,service_date',
            );
          }
        }
      }

      try {
        await client.upsertRows(
          'queue_customers',
          customers
              .map((c) => SyncMappers.queueCustomerToRow(
                    c,
                    tenantId: tenantId,
                    branchId: branchId,
                    deviceId: deviceId,
                  ))
              .toList(),
          onConflict: 'id',
        );
        return;
      } on SyncException catch (e) {
        if (e.statusCode != 409 || attempt == maxAttempts) {
          rethrow;
        }
        final bumped = await _resolveTokenCollisions(
          client,
          tenantId: tenantId,
          branchId: branchId,
        );
        if (bumped == 0) rethrow;
      }
    }
  }

  /// Resolves `(serviceDate, tokenNumber)` collisions against remote rows by
  /// bumping colliding local offline tickets to the next available token number
  /// and recording an audit entry in `actionLogs`.
  Future<int> _resolveTokenCollisions(
    SupabaseRestClient client, {
    required String tenantId,
    required String branchId,
  }) async {
    final remoteCounterRows = await client.fetchRows(
      'daily_counters',
      tenantId: tenantId,
      branchId: branchId,
    );
    final remoteCustomerRows = await client.fetchRows(
      'queue_customers',
      tenantId: tenantId,
      branchId: branchId,
    );

    final remoteCustomers =
        remoteCustomerRows.map(SyncMappers.queueCustomerFromRow).toList();
    final localCustomers = await db.getQueueCustomers();

    // Map (serviceDate -> tokenNumber -> remoteId)
    final remoteOwnerByToken = <String, Map<int, String>>{};
    final maxTokenByDate = <String, int>{};

    void noteMax(String date, int num) {
      final current = maxTokenByDate[date] ?? 0;
      if (num > current) maxTokenByDate[date] = num;
    }

    for (final rc in remoteCustomers) {
      remoteOwnerByToken.putIfAbsent(rc.serviceDate, () => {})[rc.tokenNumber] =
          rc.id;
      noteMax(rc.serviceDate, rc.tokenNumber);
    }
    for (final row in remoteCounterRows) {
      final dc = SyncMappers.dailyCounterFromRow(row);
      noteMax(dc.serviceDate, dc.lastTokenNumber);
    }
    for (final lc in localCustomers) {
      noteMax(lc.serviceDate, lc.tokenNumber);
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updatedCustomers = <QueueCustomer>[];
    final bumpedDates = <String, String>{}; // serviceDate -> businessId

    // Deterministic order: earliest registeredAt gets the lower bumped token.
    final sortedLocal = List<QueueCustomer>.from(localCustomers)
      ..sort((a, b) => a.registeredAt.compareTo(b.registeredAt));

    for (final lc in sortedLocal) {
      final claimedBy = remoteOwnerByToken[lc.serviceDate]?[lc.tokenNumber];
      if (claimedBy != null && claimedBy != lc.id) {
        final nextNum = (maxTokenByDate[lc.serviceDate] ?? 0) + 1;
        maxTokenByDate[lc.serviceDate] = nextNum;
        final nextCode = 'T-${nextNum.toString().padLeft(3, '0')}';
        final logEntry = QueueActionLog(
          action: 'token_auto_bumped',
          timestamp: nowIso,
          reason:
              'Token auto-bumped from ${lc.tokenCode} to $nextCode after offline sync conflict (confirmed online).',
        );
        updatedCustomers.add(
          lc.copyWith(
            tokenNumber: nextNum,
            tokenCode: nextCode,
            actionLogs: [...lc.actionLogs, logEntry],
            updatedAt: nowIso,
          ),
        );
        bumpedDates[lc.serviceDate] = lc.businessId;
      }
    }

    if (updatedCustomers.isEmpty) return 0;

    await db.saveQueueCustomers(updatedCustomers);
    for (final entry in bumpedDates.entries) {
      final date = entry.key;
      final bizId = entry.value;
      await db.saveDailyCounter(
        DailyCounter(
          businessId: bizId,
          serviceDate: date,
          lastTokenNumber: maxTokenByDate[date] ?? 0,
        ),
      );
    }
    return updatedCustomers.length;
  }

  Future<void> _pullAll(SupabaseRestClient client) async {
    final tenantId = _config.tenantId!.trim();
    final branchId = _config.branchId!.trim();
    final since = _config.lastSyncedAt;

    // 1. Branches -> Business (last-write-wins by updatedAt)
    final branchRows = await client.fetchRows(
      'branches',
      tenantId: tenantId,
      branchId: branchId,
      branchColumn: 'id',
      updatedSinceIso: since,
    );
    if (branchRows.isNotEmpty) {
      final remote = SyncMappers.businessFromRow(branchRows.first);
      final local = await db.getBusiness();
      if (local == null || remote.updatedAt.compareTo(local.updatedAt) >= 0) {
        await db.saveBusiness(remote);
      }
    }

    // 2. Staff
    final staffRows = await client.fetchRows(
      'staff',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    if (staffRows.isNotEmpty) {
      final localById = {
        for (final s in await db.getStaff(includeInactive: true)) s.id: s,
      };
      for (final row in staffRows) {
        final remote = SyncMappers.staffFromRow(row);
        final local = localById[remote.id];
        if (local == null || remote.updatedAt.compareTo(local.updatedAt) >= 0) {
          await db.saveStaff(remote);
        }
      }
    }

    // 3. Owners
    final ownerRows = await client.fetchRows(
      'owners',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    for (final row in ownerRows) {
      await db.saveOwner(SyncMappers.ownerFromRow(row));
    }

    // 4. Service Nodes
    final nodeRows = await client.fetchRows(
      'service_nodes',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    if (nodeRows.isNotEmpty) {
      await db.saveServiceNodes(
        nodeRows.map(SyncMappers.serviceNodeFromRow).toList(),
      );
    }

    // 5. Service Node Images
    final imgRows = await client.fetchRows(
      'service_node_images',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    if (imgRows.isNotEmpty) {
      final byNode = <String, List<ServiceNodeImage>>{};
      for (final r in imgRows) {
        final img = SyncMappers.serviceNodeImageFromRow(r);
        byNode.putIfAbsent(img.serviceNodeId, () => []).add(img);
      }
      for (final entry in byNode.entries) {
        await db.replaceServiceNodeImages(entry.key, entry.value);
      }
    }

    // 6. Staff Permissions
    final permRows = await client.fetchRows(
      'staff_service_permissions',
      tenantId: tenantId,
      branchId: branchId,
    );
    if (permRows.isNotEmpty) {
      final byStaff = <String, List<StaffServicePermission>>{};
      for (final r in permRows) {
        final perm = SyncMappers.permissionFromRow(r);
        byStaff.putIfAbsent(perm.staffId, () => []).add(perm);
      }
      for (final entry in byStaff.entries) {
        await db.replaceStaffPermissions(entry.key, entry.value);
      }
    }

    // 7. Daily Counters
    final counterRows = await client.fetchRows(
      'daily_counters',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    for (final r in counterRows) {
      final remote = SyncMappers.dailyCounterFromRow(r);
      final local = await db.getDailyCounter(
        remote.businessId,
        remote.serviceDate,
      );
      if (local == null || remote.lastTokenNumber > local.lastTokenNumber) {
        await db.saveDailyCounter(remote);
      }
    }

    // 8. Queue Customers (last-write-wins by updatedAt)
    final customerRows = await client.fetchRows(
      'queue_customers',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
    );
    if (customerRows.isNotEmpty) {
      final localById = {
        for (final c in await db.getQueueCustomers()) c.id: c,
      };
      final toSave = <QueueCustomer>[];
      for (final row in customerRows) {
        final remote = SyncMappers.queueCustomerFromRow(row);
        final local = localById[remote.id];
        if (local == null || remote.updatedAt.compareTo(local.updatedAt) >= 0) {
          toSave.add(remote);
        }
      }
      if (toSave.isNotEmpty) {
        await db.saveQueueCustomers(toSave);
      }
    }

    // 9. Attendance Logs (append-only)
    final logRows = await client.fetchRows(
      'attendance_logs',
      tenantId: tenantId,
      branchId: branchId,
      updatedSinceIso: since,
      timestampColumn: 'created_at',
    );
    for (final row in logRows) {
      await db.saveAttendanceLog(SyncMappers.attendanceLogFromRow(row));
    }
  }

  Future<void> startRealtime() async {
    if (!enableRealtime || !_config.isCloudReady) return;
    await stopRealtime();
    final listener = SupabaseRealtimeListener(
      supabaseUrl: _config.supabaseUrl!,
      anonKey: _config.supabaseAnonKey!,
      branchId: _config.branchId!.trim(),
      accessToken: _accessToken,
      onChange: (_) => _scheduleRealtimePull(),
      onConnectionChanged: (connected) {
        _emit(_status.copyWith(realtimeConnected: connected));
      },
    );
    _realtime = listener;
    await listener.start();
  }

  void _scheduleRealtimePull() {
    _realtimePullTimer?.cancel();
    _realtimePullTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(syncNow());
    });
  }

  Future<void> stopRealtime() async {
    _realtimePullTimer?.cancel();
    _realtimePullTimer = null;
    final current = _realtime;
    _realtime = null;
    if (current != null) {
      await current.dispose();
    }
  }

  Future<void> dispose() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await stopRealtime();
  }
}
