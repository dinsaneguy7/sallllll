import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/app_controller.dart';
import 'package:kiosk_khata/domain/services/auth_service.dart';
import 'package:kiosk_khata/domain/services/staff_service.dart';

void main() {
  group('StaffService IDs & authentication', () {
    late InMemoryDatabase db;
    late StaffService staffSvc;

    setUp(() {
      db = InMemoryDatabase();
      staffSvc = StaffService(db);
    });

    test('auto-generates sequential staff codes S-01, S-02', () async {
      final s1 = await staffSvc.saveStaff(
        businessId: 'biz_1',
        name: 'Asha',
        phone: '9800000001',
        password: 'secret',
        providesAll: true,
      );
      final s2 = await staffSvc.saveStaff(
        businessId: 'biz_1',
        name: 'Bikash',
        phone: '9800000002',
        providesAll: false,
      );

      expect(s1.staffCode, 'S-01');
      expect(s1.hasPassword, isTrue);
      expect(s1.passwordHash, isNot('secret'));
      expect(s1.passwordSalt, isNotNull);

      expect(s2.staffCode, 'S-02');
      expect(s2.hasPassword, isFalse);
    });

    test('preserves existing password on edit when blank and allows reset',
        () async {
      final s1 = await staffSvc.saveStaff(
        businessId: 'biz_1',
        name: 'Asha',
        phone: '9800000001',
        password: 'initialPassword',
        providesAll: true,
      );

      final edited = await staffSvc.saveStaff(
        existingId: s1.id,
        businessId: 'biz_1',
        name: 'Asha Sharma',
        phone: '9800000001',
        providesAll: true,
      );
      expect(edited.staffCode, 'S-01');
      expect(edited.passwordHash, s1.passwordHash);
      expect(edited.passwordSalt, s1.passwordSalt);

      final authed = await staffSvc.authenticateStaff(
        staffCode: 's-01',
        password: 'initialPassword',
      );
      expect(authed.id, s1.id);

      await staffSvc.saveStaff(
        existingId: s1.id,
        businessId: 'biz_1',
        name: 'Asha Sharma',
        phone: '9800000001',
        password: 'newPassword',
        providesAll: true,
      );

      await expectLater(
        () => staffSvc.authenticateStaff(
          staffCode: 'S-01',
          password: 'initialPassword',
        ),
        throwsA(isA<StaffException>()),
      );

      final reauthed = await staffSvc.authenticateStaff(
        staffCode: 'S-01',
        password: 'newPassword',
      );
      expect(reauthed.id, s1.id);
    });

    test('rejects short password, missing password, and unknown ID', () async {
      await expectLater(
        () => staffSvc.saveStaff(
          businessId: 'biz_1',
          name: 'Bad',
          phone: '9800000003',
          password: '123',
          providesAll: false,
        ),
        throwsA(isA<StaffException>()),
      );

      final s1 = await staffSvc.saveStaff(
        businessId: 'biz_1',
        name: 'NoPwd',
        phone: '9800000004',
        providesAll: false,
      );

      await expectLater(
        () => staffSvc.authenticateStaff(
          staffCode: s1.staffCode!,
          password: 'anything',
        ),
        throwsA(isA<StaffException>()),
      );

      await expectLater(
        () => staffSvc.authenticateStaff(
          staffCode: 'S-99',
          password: 'secret',
        ),
        throwsA(isA<StaffException>()),
      );
    });

    test('E-014: owner-linked staff receives auto-generated staff_code',
        () async {
      final authSvc = AuthService(db);
      final owner = await authSvc.registerOwner(
        businessId: 'biz_1',
        name: 'Sita Owner',
        phone: '9800000099',
        address: 'Main Road',
        pin: '1234',
        confirmPin: '1234',
        servesCustomers: true,
      );

      expect(owner.staffId, isNotNull);
      final allStaff = await db.getStaff();
      final ownerStaff =
          allStaff.where((s) => s.id == owner.staffId).firstOrNull;
      expect(ownerStaff, isNotNull);
      expect(ownerStaff!.staffCode, 'S-01');
    });

    test('E-014: AppController.refresh backfills missing staff_code', () async {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await db.saveStaff(
        Staff(
          id: 'stf_legacy',
          businessId: 'biz_1',
          name: 'Legacy Owner Staff',
          phone: '9800000088',
          providesAll: false,
          attendanceStatus: 'in',
          isActive: true,
          createdAt: nowIso,
          updatedAt: nowIso,
        ),
      );

      final controller = await AppController.initialize(db);
      expect(controller.staffList, hasLength(1));
      expect(controller.staffList.first.staffCode, 'S-01');
      final persisted = await db.getStaff();
      expect(persisted.first.staffCode, 'S-01');
    });
  });
}
