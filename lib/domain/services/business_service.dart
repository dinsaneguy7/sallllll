import '../../core/db/app_database.dart';
import '../../core/validation/validators.dart';
import '../models/models.dart';

class BusinessValidationException implements Exception {
  BusinessValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BusinessService {
  BusinessService(this._db);

  final AppDatabase _db;

  Future<Business> saveBusiness({
    required String businessId,
    required String name,
    required String location,
    required String phone,
    required String openTime,
    required String closeTime,
    required List<String> offDays,
  }) async {
    final nameErr = Validators.requiredText(name, 'Store name');
    if (nameErr != null) throw BusinessValidationException(nameErr);

    final locErr = Validators.requiredText(location, 'Location / address');
    if (locErr != null) throw BusinessValidationException(locErr);

    final phoneErr = Validators.phone10(phone, label: 'Shop phone');
    if (phoneErr != null) throw BusinessValidationException(phoneErr);

    final hoursErr = Validators.businessHours(openTime, closeTime);
    if (hoursErr != null) throw BusinessValidationException(hoursErr);

    final existing = await _db.getBusiness();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final sanitizedOffDays = offDays
        .where((d) => Validators.weekDays.contains(d))
        .toSet()
        .toList();

    final business = Business(
      id: existing?.id ?? businessId,
      name: name.trim(),
      location: location.trim(),
      phone: phone.trim(),
      openTime: openTime.trim(),
      closeTime: closeTime.trim(),
      offDays: sanitizedOffDays,
      isLive: existing?.isLive ?? false,
      createdAt: existing?.createdAt ?? nowIso,
      updatedAt: nowIso,
    );

    await _db.saveBusiness(business);
    return business;
  }
}
