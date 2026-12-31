import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/core/sync/supabase_realtime_listener.dart';
import 'package:kiosk_khata/core/sync/supabase_rest_client.dart';
import 'package:kiosk_khata/core/sync/sync_config.dart';
import 'package:kiosk_khata/core/sync/sync_engine.dart';
import 'package:kiosk_khata/core/sync/sync_mappers.dart';
import 'package:kiosk_khata/domain/models/models.dart';

void main() {
  const readyConfig = SyncConfig(
    mode: SyncMode.hybrid,
    supabaseUrl: 'https://utauiiigbpkaqheypemq.supabase.co',
    supabaseAnonKey: 'test-anon-key',
    tenantId: '11111111-1111-1111-1111-111111111111',
    branchId: 'biz_1',
    deviceId: 'dev_1',
    deviceName: 'Front Counter',
    deviceRole: DeviceRole.owner,
  );

  group('SyncConfig persistence', () {
    test('defaults to hybrid and persists updates in AppDatabase', () async {
      final db = InMemoryDatabase();
      final initial = await db.getSyncConfig();
      expect(initial.mode, SyncMode.hybrid);
      expect(initial.isCloudReady, isFalse);

      await db.saveSyncConfig(readyConfig);
      final restored = await db.getSyncConfig();
      expect(restored.isCloudReady, isTrue);
      expect(restored.supabaseUrl, readyConfig.supabaseUrl);
      expect(restored.branchId, 'biz_1');
    });
  });

  group('SyncMappers', () {
    test('round-trips Business, Staff, ServiceNode, QueueCustomer, AttendanceLog', () {
      const biz = Business(
        id: 'biz_1',
        name: 'Kathmandu Cuts',
        location: 'Thamel',
        phone: '9800000001',
        openTime: '09:00',
        closeTime: '20:00',
        offDays: ['Sat'],
        isLive: true,
        createdAt: '2026-12-30T08:00:00Z',
        updatedAt: '2026-12-30T09:00:00Z',
      );
      final bizBack = SyncMappers.businessFromRow(
        SyncMappers.businessToRow(biz, tenantId: 't1', branchId: 'biz_1'),
      );
      expect(bizBack.name, biz.name);
      expect(bizBack.offDays, ['Sat']);
      expect(bizBack.isLive, isTrue);

      const staff = Staff(
        id: 'st_1',
        businessId: 'biz_1',
        name: 'Aarav',
        phone: '9800000002',
        staffCode: 'S-01',
        providesAll: true,
        attendanceStatus: 'in',
        isActive: true,
        createdAt: '2026-12-30T08:00:00Z',
        updatedAt: '2026-12-30T09:00:00Z',
      );
      final staffBack = SyncMappers.staffFromRow(
        SyncMappers.staffToRow(staff, tenantId: 't1', branchId: 'biz_1'),
      );
      expect(staffBack.staffCode, 'S-01');
      expect(staffBack.providesAll, isTrue);

      const node = ServiceNode(
        id: 'node_1',
        businessId: 'biz_1',
        name: 'Haircut',
        hasChildren: false,
        ownPrice: 300,
        timeType: ServiceTimeType.fixed,
        durationMin: 20,
      );
      final nodeBack = SyncMappers.serviceNodeFromRow(
        SyncMappers.serviceNodeToRow(node, tenantId: 't1', branchId: 'biz_1'),
      );
      expect(nodeBack.ownPrice, 300);
      expect(nodeBack.timeType, ServiceTimeType.fixed);

      const customer = QueueCustomer(
        id: 'c_1',
        businessId: 'biz_1',
        serviceDate: '2026-12-30',
        tokenNumber: 1,
        tokenCode: 'T-001',
        name: 'Sita',
        serviceNodeId: 'node_1',
        serviceSelections: [
          QueueServiceSelection(
            serviceNodeId: 'node_1',
            status: QueueStatus.waiting,
          ),
        ],
        registeredAt: '2026-12-30T10:00:00Z',
        updatedAt: '2026-12-30T10:05:00Z',
      );
      final customerBack = SyncMappers.queueCustomerFromRow(
        SyncMappers.queueCustomerToRow(
          customer,
          tenantId: 't1',
          branchId: 'biz_1',
        ),
      );
      expect(customerBack.tokenCode, 'T-001');
      expect(customerBack.serviceSelections.length, 1);

      const log = AttendanceLog(
        id: 'log_1',
        businessId: 'biz_1',
        staffId: 'st_1',
        serviceDate: '2026-12-30',
        status: 'break',
        previousStatus: 'in',
        recordedAt: '2026-12-30T12:00:00Z',
        source: 'staff',
      );
      final logBack = SyncMappers.attendanceLogFromRow(
        SyncMappers.attendanceLogToRow(log, tenantId: 't1', branchId: 'biz_1'),
      );
      expect(logBack.status, 'break');
      expect(logBack.previousStatus, 'in');
    });
  });

  group('SyncEngine', () {
    test('offlineOnly makes zero network requests', () async {
      final db = InMemoryDatabase();
      var calls = 0;
      final engine = SyncEngine(
        db: db,
        enableRealtime: false,
        restClientBuilder: (cfg, token) => SupabaseRestClient(
          supabaseUrl: cfg.supabaseUrl!,
          anonKey: cfg.supabaseAnonKey!,
          httpClient: MockClient((_) async {
            calls++;
            return http.Response('[]', 200);
          }),
        ),
      );

      await engine.configure(readyConfig.copyWith(mode: SyncMode.offlineOnly));
      final status = await engine.syncNow();
      expect(status.state, SyncState.disabled);
      expect(calls, 0);
      await engine.dispose();
    });

    test('hybrid mode pushes local rows and pulls newer remote rows', () async {
      final db = InMemoryDatabase();
      await db.saveBusiness(const Business(
        id: 'biz_1',
        name: 'Local Shop',
        location: 'Patan',
        phone: '9800000001',
        openTime: '09:00',
        closeTime: '20:00',
        offDays: [],
        isLive: true,
        createdAt: '2026-12-30T08:00:00Z',
        updatedAt: '2026-12-30T08:00:00Z',
      ));

      final pushedTables = <String>[];
      final engine = SyncEngine(
        db: db,
        enableRealtime: false,
        restClientBuilder: (cfg, token) => SupabaseRestClient(
          supabaseUrl: cfg.supabaseUrl!,
          anonKey: cfg.supabaseAnonKey!,
          accessToken: token,
          httpClient: MockClient((request) async {
            if (request.method == 'POST') {
              pushedTables.add(request.url.pathSegments.last);
              return http.Response('', 201);
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/branches')) {
              return http.Response(
                jsonEncode([
                  {
                    'id': 'biz_1',
                    'tenant_id': cfg.tenantId,
                    'name': 'Remote Updated Shop',
                    'location': 'Patan',
                    'phone': '9800000001',
                    'open_time': '09:00',
                    'close_time': '20:00',
                    'off_days': [],
                    'override_reasons': Business.defaultOverrideReasons,
                    'is_live': true,
                    'created_at': '2026-12-30T08:00:00Z',
                    'updated_at': '2026-12-30T11:00:00Z',
                  },
                ]),
                200,
              );
            }
            return http.Response('[]', 200);
          }),
        ),
      );

      await engine.configure(readyConfig);
      final status = await engine.syncNow();
      expect(status.state, SyncState.synced);
      expect(pushedTables, contains('branches'));
      expect((await db.getBusiness())?.name, 'Remote Updated Shop');
      expect((await db.getSyncConfig()).lastSyncedAt, isNotNull);
      await engine.dispose();
    });

    test('hybrid mode auto-bumps offline token on 409 conflict and confirms online',
        () async {
      final db = InMemoryDatabase();
      const date = '2026-12-31';
      const ts = '2026-12-31T12:31:45Z';

      await db.saveDailyCounter(
        const DailyCounter(
          businessId: 'biz_1',
          serviceDate: date,
          lastTokenNumber: 30,
        ),
      );
      final offlineCustomer = QueueCustomer(
        id: 'cus_offline',
        businessId: 'biz_1',
        serviceDate: date,
        tokenNumber: 30,
        tokenCode: 'T-030',
        name: 'Offline Guest',
        serviceNodeId: 'leaf_1',
        status: QueueStatus.waiting,
        registeredAt: ts,
        updatedAt: ts,
      );
      await db.saveQueueCustomers([offlineCustomer]);

      final onlineRemoteRow = SyncMappers.queueCustomerToRow(
        QueueCustomer(
          id: 'cus_online',
          businessId: 'biz_1',
          serviceDate: date,
          tokenNumber: 30,
          tokenCode: 'T-030',
          name: 'Online Guest',
          serviceNodeId: 'leaf_1',
          status: QueueStatus.waiting,
          registeredAt: ts,
          updatedAt: ts,
        ),
        tenantId: readyConfig.tenantId!,
        branchId: readyConfig.branchId!,
      );

      var queuePushAttempts = 0;
      List<Map<String, dynamic>>? acceptedPushPayload;

      final engine = SyncEngine(
        db: db,
        enableRealtime: false,
        restClientBuilder: (cfg, token) => SupabaseRestClient(
          supabaseUrl: cfg.supabaseUrl!,
          anonKey: cfg.supabaseAnonKey!,
          accessToken: token,
          httpClient: MockClient((request) async {
            if (request.method == 'POST' &&
                request.url.path.endsWith('/queue_customers')) {
              queuePushAttempts++;
              if (queuePushAttempts == 1) {
                return http.Response(
                  jsonEncode({
                    'message':
                        'duplicate key value violates unique constraint (branch_id, service_date, token_number)',
                  }),
                  409,
                );
              }
              final decoded = jsonDecode(request.body) as List;
              acceptedPushPayload = decoded
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
              return http.Response('', 201);
            }
            if (request.method == 'POST') {
              return http.Response('', 201);
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/queue_customers')) {
              return http.Response(jsonEncode([onlineRemoteRow]), 200);
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/daily_counters')) {
              return http.Response(
                jsonEncode([
                  {
                    'tenant_id': cfg.tenantId,
                    'branch_id': cfg.branchId,
                    'service_date': date,
                    'last_token_number': 30,
                  },
                ]),
                200,
              );
            }
            return http.Response('[]', 200);
          }),
        ),
      );

      await engine.configure(readyConfig);
      final status = await engine.syncNow();
      expect(status.state, SyncState.synced);
      expect(queuePushAttempts, 2);

      // Pushed offline row was bumped from T-030 -> T-031 and logged
      final pushedOffline =
          acceptedPushPayload!.firstWhere((r) => r['id'] == 'cus_offline');
      expect(pushedOffline['token_number'], 31);
      expect(pushedOffline['token_code'], 'T-031');

      final localAll = await db.getQueueCustomers();
      final localOffline = localAll.firstWhere((c) => c.id == 'cus_offline');
      final localOnline = localAll.firstWhere((c) => c.id == 'cus_online');
      expect(localOnline.tokenCode, 'T-030');
      expect(localOffline.tokenCode, 'T-031');
      expect(
        localOffline.actionLogs.any((l) => l.action == 'token_auto_bumped'),
        isTrue,
      );
      expect(
        (await db.getDailyCounter('biz_1', date))?.lastTokenNumber,
        31,
      );
      await engine.dispose();
    });

    test('cloudOnly fails closed when unreachable', () async {
      final db = InMemoryDatabase();
      final engine = SyncEngine(
        db: db,
        enableRealtime: false,
        restClientBuilder: (cfg, token) => SupabaseRestClient(
          supabaseUrl: cfg.supabaseUrl!,
          anonKey: cfg.supabaseAnonKey!,
          httpClient: MockClient(
            (_) async => throw http.ClientException('no internet'),
          ),
        ),
      );

      await engine.configure(readyConfig.copyWith(mode: SyncMode.cloudOnly));
      await expectLater(
        () => engine.ensureCloudAvailableForWrite(),
        throwsA(isA<SyncException>()),
      );
      await engine.dispose();
    });
  });

  group('SupabaseRealtimeListener', () {
    test('builds valid wss Realtime URI', () {
      final listener = SupabaseRealtimeListener(
        supabaseUrl: 'https://utauiiigbpkaqheypemq.supabase.co',
        anonKey: 'anon-abc',
        branchId: 'biz_1',
        onChange: (_) {},
      );

      final uri = listener.buildWebSocketUri();
      expect(uri.scheme, 'wss');
      expect(uri.path, '/realtime/v1/websocket');
      expect(uri.queryParameters['apikey'], 'anon-abc');
      expect(uri.queryParameters['vsn'], '1.0.0');
    });
  });
}
