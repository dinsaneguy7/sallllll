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
    double? latitude,
    double? longitude,
    bool clearGpsLocation = false,
    int? geofenceRadiusM,
  }) async {
    final nameErr = Validators.requiredText(name, 'Store name');
    if (nameErr != null) throw BusinessValidationException(nameErr);

    final locErr = Validators.requiredText(location, 'Location / address');
    if (locErr != null) throw BusinessValidationException(locErr);

    final phoneErr = Validators.phone10(phone, label: 'Shop phone');
    if (phoneErr != null) throw BusinessValidationException(phoneErr);

    final hoursErr = Validators.businessHours(openTime, closeTime);
    if (hoursErr != null) throw BusinessValidationException(hoursErr);

    if (latitude != null && (latitude < -90 || latitude > 90)) {
      throw BusinessValidationException(
          'Latitude must be between -90 and 90.');
    }
    if (longitude != null && (longitude < -180 || longitude > 180)) {
      throw BusinessValidationException(
          'Longitude must be between -180 and 180.');
    }
    if ((latitude == null) != (longitude == null)) {
      throw BusinessValidationException(
          'Enter both latitude and longitude for shop GPS location.');
    }

    final existing = await _db.getBusiness();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final sanitizedOffDays = offDays
        .where((d) => Validators.weekDays.contains(d))
        .toSet()
        .toList();
    final effectiveRadius =
        (geofenceRadiusM ?? existing?.geofenceRadiusM ?? 10).clamp(5, 5000);

    final business = Business(
      id: existing?.id ?? businessId,
      name: name.trim(),
      location: location.trim(),
      phone: phone.trim(),
      openTime: openTime.trim(),
      closeTime: closeTime.trim(),
      offDays: sanitizedOffDays,
      isLive: existing?.isLive ?? false,
      overrideReasons:
          existing?.overrideReasons ?? Business.defaultOverrideReasons,
      latitude: clearGpsLocation ? null : (latitude ?? existing?.latitude),
      longitude: clearGpsLocation ? null : (longitude ?? existing?.longitude),
      geofenceRadiusM: effectiveRadius,
      createdAt: existing?.createdAt ?? nowIso,
      updatedAt: nowIso,
    );

    await _db.saveBusiness(business);
    return business;
  }
}
