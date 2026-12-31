import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kiosk_khata/core/location/geofence_helper.dart';
import 'package:kiosk_khata/core/sync/supabase_rest_client.dart';
import 'package:kiosk_khata/core/sync/sync_config.dart';
import 'package:kiosk_khata/core/sync/sync_mappers.dart';
import 'package:kiosk_khata/domain/models/models.dart';

void main() {
  group('PrefixedCodeHelper', () {
    test('derives 3-letter prefix and formats owner/staff codes', () {
      expect(PrefixedCodeHelper.derivePrefix('Salon1'), 'SAL');
      expect(PrefixedCodeHelper.derivePrefix('A-1'), 'AXX');
      expect(PrefixedCodeHelper.formatOwnerCode('sal', 1), 'SAL-A01');
      expect(PrefixedCodeHelper.formatStaffCode('SAL', 3), 'SAL-S03');
      expect(PrefixedCodeHelper.extractPrefix('sal-s02'), 'SAL');
      expect(PrefixedCodeHelper.extractPrefix('invalid'), isNull);
    });
  });

  group('GeofenceHelper', () {
    const shopLat = 27.717245;
    const shopLon = 85.323961;

    test('computes Haversine distance accurately', () {
      expect(
        GeofenceHelper.distanceMeters(
          lat1: shopLat,
          lon1: shopLon,
          lat2: shopLat,
          lon2: shopLon,
        ),
        closeTo(0, 0.01),
      );
      // ~0.00005 deg lat is ~5.6m
      final nearby = GeofenceHelper.distanceMeters(
        lat1: shopLat,
        lon1: shopLon,
        lat2: shopLat + 0.00005,
        lon2: shopLon,
      );
      expect(nearby, lessThan(10));
    });

    test('skips geofence in offline_only mode', () {
      final res = GeofenceHelper.evaluateStaffAccess(
        mode: SyncMode.offlineOnly,
        shopLat: shopLat,
        shopLon: shopLon,
        deviceLat: null,
        deviceLon: null,
      );
      expect(res.allowed, isTrue);
      expect(res.skipped, isTrue);
    });

    test('fails closed when device GPS missing in cloud/hybrid mode', () {
      final res = GeofenceHelper.evaluateStaffAccess(
        mode: SyncMode.cloudOnly,
        shopLat: shopLat,
        shopLon: shopLon,
        deviceLat: null,
        deviceLon: null,
      );
      expect(res.allowed, isFalse);
    });

    test('allows staff inside 10m radius and blocks outside', () {
      final inside = GeofenceHelper.evaluateStaffAccess(
        mode: SyncMode.hybrid,
        shopLat: shopLat,
        shopLon: shopLon,
        deviceLat: shopLat + 0.00005,
        deviceLon: shopLon,
        radiusMeters: 10,
      );
      expect(inside.allowed, isTrue);

      final outside = GeofenceHelper.evaluateStaffAccess(
        mode: SyncMode.hybrid,
        shopLat: shopLat,
        shopLon: shopLon,
        deviceLat: shopLat + 0.0005,
        deviceLon: shopLon,
        radiusMeters: 10,
      );
      expect(outside.allowed, isFalse);
    });
  });

  group('v2.2 Models & SyncMappers', () {
    test('maps Business GPS geofence and Owner ownerCode cleanly', () {
      const biz = Business(
        id: 'br_sal',
        name: 'Salon1',
        location: 'Kathmandu',
        phone: '9800000000',
        openTime: '09:00',
        closeTime: '20:00',
        offDays: [],
        latitude: 27.717245,
        longitude: 85.323961,
        geofenceRadiusM: 15,
        createdAt: '2026-12-31T00:00:00Z',
        updatedAt: '2026-12-31T00:00:00Z',
      );
      final bizRow = SyncMappers.businessToRow(
        biz,
        tenantId: 'ten_1',
        branchId: 'br_sal',
      );
      expect(bizRow['latitude'], 27.717245);
      expect(bizRow['longitude'], 85.323961);
      expect(bizRow['geofence_radius_m'], 15);
      final bizBack = SyncMappers.businessFromRow(bizRow);
      expect(bizBack.geofenceRadiusM, 15);
      expect(bizBack.hasGpsLocation, isTrue);

      const owner = Owner(
        id: 'own_1',
        businessId: 'br_sal',
        ownerCode: 'SAL-A01',
        name: 'Admin',
        phone: '9800000001',
        address: 'Main',
        pinHash: 'h',
        pinSalt: 's',
        isPrimary: true,
        servesCustomers: false,
        createdAt: '2026-12-31T00:00:00Z',
      );
      final ownerRow = SyncMappers.ownerToRow(
        owner,
        tenantId: 'ten_1',
        branchId: 'br_sal',
      );
      expect(ownerRow['owner_code'], 'SAL-A01');
      final ownerBack = SyncMappers.ownerFromRow(ownerRow);
      expect(ownerBack.ownerCode, 'SAL-A01');
    });
  });

  group('Public QR Kiosk RPC client', () {
    test('calls get_public_kiosk_menu and create_public_kiosk_ticket', () async {
      final calls = <String>[];
      final client = SupabaseRestClient(
        supabaseUrl: 'https://example.supabase.co',
        anonKey: 'anon_key',
        httpClient: MockClient((req) async {
          calls.add(req.url.path);
          if (req.url.path.endsWith('/rpc/get_public_kiosk_menu')) {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            expect(body['p_prefix'], 'SAL');
            return http.Response(
              jsonEncode({
                'tenant': {'name': 'Salon1', 'prefix': 'SAL'},
                'branch': {'name': 'Main', 'location': 'KTM'},
                'services': [],
                'staff': [],
                'staff_permissions': [],
                'queue_summary': {'waiting_count': 2, 'serving_count': 1},
              }),
              200,
            );
          }
          if (req.url.path.endsWith('/rpc/create_public_kiosk_ticket')) {
            return http.Response(
              jsonEncode({
                'token_number': 3,
                'token_code': 'T-003',
                'customer_name': 'Sita',
                'service_name': 'Haircut',
                'position_in_queue': 3,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final menu = await client.getPublicKioskMenu('sal');
      expect((menu['tenant'] as Map)['prefix'], 'SAL');

      final ticket = await client.createPublicKioskTicket(
        prefix: 'sal',
        customerName: 'Sita',
        serviceNodeId: 'svc_1',
      );
      expect(ticket['token_code'], 'T-003');
      expect(calls.length, 2);
    });
  });
}
