import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/core/sync/supabase_build_config.dart';
import 'package:kiosk_khata/core/sync/supabase_rest_client.dart';
import 'package:kiosk_khata/core/sync/sync_config.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/staff_service.dart';

void main() {
  group('SupabaseBuildConfig', () {
    test('fills missing fields from defaults without overwriting saved values',
        () {
      const stored = SyncConfig(
        mode: SyncMode.offlineOnly,
        supabaseUrl: 'https://override.supabase.co',
        supabaseAnonKey: '',
        tenantId: '',
        branchId: 'branch_local',
      );

      final resolved = SupabaseBuildConfig.applyDefaults(
        stored,
        url: 'https://default.supabase.co',
        anonKey: 'anon_default_key',
        tenantId: 'tenant_default',
        branchId: 'branch_default',
      );

      expect(resolved.mode, SyncMode.offlineOnly);
      expect(resolved.supabaseUrl, 'https://override.supabase.co');
      expect(resolved.supabaseAnonKey, 'anon_default_key');
      expect(resolved.tenantId, 'tenant_default');
      expect(resolved.branchId, 'branch_local');
    });
  });

  group('Offline duplicate staff-code guard', () {
    test('detects duplicate active staff codes case-insensitively', () {
      const now = '2026-12-31T00:00:00Z';
      final list = [
        const Staff(
          id: 's1',
          businessId: 'b1',
          name: 'Aarav',
          phone: '9800000001',
          staffCode: 'S-01',
          providesAll: true,
          attendanceStatus: 'in',
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
        const Staff(
          id: 's2',
          businessId: 'b1',
          name: 'Bina',
          phone: '9800000002',
          staffCode: 's-01',
          providesAll: true,
          attendanceStatus: 'in',
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
        const Staff(
          id: 's3',
          businessId: 'b1',
          name: 'Old',
          phone: '9800000003',
          staffCode: 'S-01',
          providesAll: true,
          attendanceStatus: 'leave',
          isActive: false,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final dups = StaffService.findDuplicateStaffCodes(list);
      expect(dups.keys, ['S-01']);
      expect(dups['S-01']!.length, 2);
      expect(StaffService.nextStaffCode(list), 'S-02');
    });

    test('saveStaff rejects duplicate staffCode and authenticateStaff fails closed',
        () async {
      final db = InMemoryDatabase();
      final service = StaffService(db);

      final s1 = await service.saveStaff(
        businessId: 'b1',
        name: 'Aarav',
        phone: '9800000001',
        staffCode: 'S-01',
        password: '1234',
        providesAll: true,
      );
      expect(s1.staffCode, 'S-01');

      expect(
        () => service.saveStaff(
          businessId: 'b1',
          name: 'Bina',
          phone: '9800000002',
          staffCode: 's-01',
          password: '5678',
          providesAll: true,
        ),
        throwsA(isA<StaffException>()),
      );

      // Simulate offline sync collision inserting a duplicate directly in DB
      await db.saveStaff(
        Staff(
          id: 's2',
          businessId: s1.businessId,
          name: 'Synced Bina',
          phone: '9800000002',
          staffCode: s1.staffCode,
          passwordHash: s1.passwordHash,
          passwordSalt: s1.passwordSalt,
          providesAll: s1.providesAll,
          attendanceStatus: s1.attendanceStatus,
          isActive: true,
          createdAt: s1.createdAt,
          updatedAt: s1.updatedAt,
        ),
      );

      expect(
        () => service.authenticateStaff(staffCode: 'S-01', password: '1234'),
        throwsA(
          isA<StaffException>().having(
            (e) => e.message,
            'message',
            contains('Duplicate Staff ID'),
          ),
        ),
      );
    });
  });

  group('SupabaseRestClient superadmin helpers', () {
    test('callRpc, selectRows, insertRow, and patchRows hit expected endpoints',
        () async {
      final calls = <String>[];
      final mock = MockClient((req) async {
        calls.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''}');
        if (req.url.path.endsWith('/functions/v1/provision-tenant')) {
          return http.Response(
            jsonEncode({
              'login_email': 'everest-salon@kioskkhata.local',
              'password': 'KK-AB12-CD34',
            }),
            201,
          );
        }
        if (req.url.path.endsWith('/rpc/is_superadmin')) {
          return http.Response('true', 200);
        }
        if (req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {'id': 't1', 'name': 'Demo', 'slug': 'demo'},
            ]),
            200,
          );
        }
        if (req.method == 'POST') {
          return http.Response(
            jsonEncode([
              {'id': 't2', 'name': 'New Shop', 'slug': 'new-shop'},
            ]),
            201,
          );
        }
        if (req.method == 'PATCH') {
          return http.Response('', 204);
        }
        return http.Response('not found', 404);
      });

      final client = SupabaseRestClient(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'anon',
        accessToken: 'jwt_superadmin',
        httpClient: mock,
      );

      final isSuper = await client.callRpc('is_superadmin');
      expect(isSuper, isTrue);

      final tenants = await client.selectRows(
        'tenants',
        orderBy: 'created_at.desc',
      );
      expect(tenants.single['slug'], 'demo');

      final created = await client.insertRow('tenants', {
        'name': 'New Shop',
        'slug': 'new-shop',
      });
      expect(created['id'], 't2');

      await client.patchRows(
        'branches',
        match: {'id': 'eq.br_1'},
        values: {'sync_mode_default': 'offline_only'},
      );

      final provisioned = await client.invokeFunction(
        'provision-tenant',
        body: {'name': 'Everest Salon'},
      );
      expect(provisioned['login_email'], 'everest-salon@kioskkhata.local');
      expect(provisioned['password'], 'KK-AB12-CD34');

      expect(calls[0], 'POST /rest/v1/rpc/is_superadmin');
      expect(calls[1], 'GET /rest/v1/tenants?select=%2A&order=created_at.desc');
      expect(calls[2], 'POST /rest/v1/tenants');
      expect(calls[3], 'PATCH /rest/v1/branches?id=eq.br_1');
      expect(calls[4], 'POST /functions/v1/provision-tenant');
      client.dispose();
    });
  });
}
