import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/services/auth_service.dart';

void main() {
  group('AuthService', () {
    late InMemoryDatabase db;
    late AuthService auth;

    setUp(() {
      db = InMemoryDatabase();
      auth = AuthService(db);
    });

    test('registers primary owner with hashed PIN and optional linked staff', () async {
      final owner = await auth.registerOwner(
        businessId: 'biz_1',
        name: 'Asha',
        phone: '9800000001',
        email: 'asha@example.com',
        address: 'Main Street',
        pin: '1234',
        confirmPin: '1234',
        servesCustomers: true,
      );

      expect(owner.isPrimary, isTrue);
      expect(owner.pinHash, isNot(equals('1234')));
      expect(owner.pinSalt, isNotEmpty);
      expect(owner.staffId, isNotNull);

      final staff = await db.getStaff();
      expect(staff.length, 1);
      expect(staff.first.id, owner.staffId);
    });

    test('blocks second unauthenticated owner registration', () async {
      await auth.registerOwner(
        businessId: 'biz_1',
        name: 'Asha',
        phone: '9800000001',
        address: 'Main Street',
        pin: '1234',
        confirmPin: '1234',
        servesCustomers: false,
      );

      expect(
        () => auth.registerOwner(
          businessId: 'biz_1',
          name: 'Ravi',
          phone: '9800000002',
          address: 'Side Street',
          pin: '5678',
          confirmPin: '5678',
          servesCustomers: false,
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('allows login with valid PIN and locks briefly after 5 wrong attempts', () async {
      final owner = await auth.registerOwner(
        businessId: 'biz_1',
        name: 'Asha',
        phone: '9800000001',
        address: 'Main Street',
        pin: '2468',
        confirmPin: '2468',
        servesCustomers: false,
      );

      final loggedIn = await auth.login(ownerId: owner.id, pin: '2468');
      expect(loggedIn.id, owner.id);

      for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
        await expectLater(
          auth.login(ownerId: owner.id, pin: '0000'),
          throwsA(isA<AuthException>()),
        );
      }
      expect(auth.remainingCooldown, isNotNull);
    });
  });
}
