import '../../core/db/app_database.dart';
import '../../core/security/pin_hasher.dart';
import '../../core/validation/validators.dart';
import '../models/models.dart';
import 'staff_service.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService(this._db);

  final AppDatabase _db;
  int _consecutiveFailures = 0;
  DateTime? _cooldownUntil;

  static const int maxFailedAttempts = 5;
  static const Duration cooldownDuration = Duration(seconds: 30);

  Duration? get remainingCooldown {
    if (_cooldownUntil == null) return null;
    final diff = _cooldownUntil!.difference(DateTime.now());
    if (diff.isNegative || diff == Duration.zero) {
      _cooldownUntil = null;
      _consecutiveFailures = 0;
      return null;
    }
    return diff;
  }

  Future<Owner> registerOwner({
    required String businessId,
    required String name,
    required String phone,
    String? email,
    required String address,
    required String pin,
    required String confirmPin,
    required bool servesCustomers,
    bool allowAdditionalOwner = false,
  }) async {
    final existing = await _db.getOwners();
    if (existing.isNotEmpty && !allowAdditionalOwner) {
      throw AuthException(
        'Store already has an admin. Please login to add a co-owner.',
      );
    }

    final nameErr = Validators.requiredText(name, 'Full name');
    if (nameErr != null) throw AuthException(nameErr);

    final phoneErr = Validators.phone10(phone);
    if (phoneErr != null) throw AuthException(phoneErr);

    final emailErr = Validators.optionalEmail(email);
    if (emailErr != null) throw AuthException(emailErr);

    final addressErr = Validators.requiredText(address, 'Address');
    if (addressErr != null) throw AuthException(addressErr);

    final pinErr = Validators.pin(pin);
    if (pinErr != null) throw AuthException(pinErr);

    if (pin.trim() != confirmPin.trim()) {
      throw AuthException('PIN and Confirm PIN do not match.');
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final salt = PinHasher.generateSalt();
    final hash = PinHasher.hashPin(pin.trim(), salt);

    String? linkedStaffId;
    if (servesCustomers) {
      final allStaff = await _db.getStaff(includeInactive: true);
      final staffCode = StaffService.nextStaffCode(allStaff);
      linkedStaffId = _newId('stf');
      await _db.saveStaff(
        Staff(
          id: linkedStaffId,
          businessId: businessId,
          name: name.trim(),
          phone: phone.trim(),
          staffCode: staffCode,
          providesAll: false,
          attendanceStatus: 'in',
          isActive: true,
          createdAt: nowIso,
          updatedAt: nowIso,
        ),
      );
    }

    final owner = Owner(
      id: _newId('own'),
      businessId: businessId,
      name: name.trim(),
      phone: phone.trim(),
      email: (email ?? '').trim().isEmpty ? null : email!.trim(),
      address: address.trim(),
      pinHash: hash,
      pinSalt: salt,
      isPrimary: existing.isEmpty,
      servesCustomers: servesCustomers,
      staffId: linkedStaffId,
      createdAt: nowIso,
    );

    await _db.saveOwner(owner);
    return owner;
  }

  Future<Owner> login({
    required String ownerId,
    required String pin,
  }) async {
    final cooldown = remainingCooldown;
    if (cooldown != null) {
      throw AuthException(
        'Too many wrong attempts. Try again in ${cooldown.inSeconds + 1}s.',
      );
    }

    final pinErr = Validators.pin(pin);
    if (pinErr != null) throw AuthException(pinErr);

    final owners = await _db.getOwners();
    Owner? owner;
    for (final o in owners) {
      if (o.id == ownerId) {
        owner = o;
        break;
      }
    }
    if (owner == null) {
      throw AuthException('Selected admin account was not found.');
    }

    final valid = PinHasher.verifyPin(pin.trim(), owner.pinSalt, owner.pinHash);
    if (!valid) {
      _consecutiveFailures++;
      if (_consecutiveFailures >= maxFailedAttempts) {
        _cooldownUntil = DateTime.now().add(cooldownDuration);
        throw AuthException(
          'Too many wrong attempts. Please wait ${cooldownDuration.inSeconds}s.',
        );
      }
      final left = maxFailedAttempts - _consecutiveFailures;
      throw AuthException('Incorrect PIN. $left attempts remaining.');
    }

    _consecutiveFailures = 0;
    _cooldownUntil = null;
    return owner;
  }

  static String _newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}';
}
