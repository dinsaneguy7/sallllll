import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/readiness_service.dart';

void main() {
  group('ReadinessService', () {
    test('flags missing store, owner, leaves, and staff as blocking errors', () {
      final report = ReadinessService.evaluate(
        business: null,
        owners: const [],
        nodes: const [],
        staffList: const [],
        permissions: const [],
      );

      expect(report.isReady, isFalse);
      expect(report.errors.length, 4);
    });

    test('passes ready with warning when shift exceeds store hours', () {
      final biz = Business(
        id: 'b1',
        name: 'Shop',
        location: 'Road 1',
        phone: '9800000000',
        openTime: '09:00',
        closeTime: '18:00',
        offDays: const ['Sat'],
        createdAt: 't',
        updatedAt: 't',
      );
      final owner = Owner(
        id: 'o1',
        businessId: 'b1',
        name: 'Admin',
        phone: '9800000001',
        address: 'Addr',
        pinHash: 'hash',
        pinSalt: 'salt',
        isPrimary: true,
        servesCustomers: false,
        createdAt: 't',
      );
      final leaf = ServiceNode(
        id: 'l1',
        businessId: 'b1',
        name: 'Haircut',
        hasChildren: false,
        ownPrice: 250,
        timeType: ServiceTimeType.fixed,
        durationMin: 20,
      );
      final staff = Staff(
        id: 's1',
        businessId: 'b1',
        name: 'Bikash',
        phone: '9800000002',
        shiftStart: '08:00',
        shiftEnd: '17:00',
        providesAll: true,
        createdAt: 't',
        updatedAt: 't',
      );

      final report = ReadinessService.evaluate(
        business: biz,
        owners: [owner],
        nodes: [leaf],
        staffList: [staff],
        permissions: const [],
      );

      expect(report.isReady, isTrue);
      expect(report.warnings.length, 1);
      expect(report.warnings.first.message, contains('outside store hours'));
    });
  });
}
