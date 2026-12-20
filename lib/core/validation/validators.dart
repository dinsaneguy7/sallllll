/// Pure validation helpers shared across forms and domain services.
class Validators {
  static final RegExp _phoneRegex = RegExp(r'^[0-9]{10}$');
  static final RegExp _pinRegex = RegExp(r'^[0-9]{4,6}$');
  static final RegExp _timeRegex = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static const List<String> weekDays = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  static String? requiredText(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label is required.';
    }
    return null;
  }

  static String? phone10(String? value, {String label = 'Mobile number'}) {
    final cleaned = (value ?? '').trim();
    if (!_phoneRegex.hasMatch(cleaned)) {
      return '$label must be exactly 10 digits.';
    }
    return null;
  }

  static String? optionalEmail(String? value) {
    final cleaned = (value ?? '').trim();
    if (cleaned.isEmpty) return null;
    if (!_emailRegex.hasMatch(cleaned)) {
      return 'Enter a valid email address or leave it blank.';
    }
    return null;
  }

  static String? pin(String? value) {
    final cleaned = (value ?? '').trim();
    if (!_pinRegex.hasMatch(cleaned)) {
      return 'PIN must be 4 to 6 numeric digits.';
    }
    return null;
  }

  static String? timeHHMM(String? value, String label) {
    final cleaned = (value ?? '').trim();
    if (!_timeRegex.hasMatch(cleaned)) {
      return '$label must use 24-hour HH:MM format.';
    }
    return null;
  }

  static int? parseMinutes(String? hhmm) {
    if (hhmm == null || !_timeRegex.hasMatch(hhmm.trim())) return null;
    final parts = hhmm.trim().split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  static String? businessHours(String openTime, String closeTime) {
    final openErr = timeHHMM(openTime, 'Opening time');
    if (openErr != null) return openErr;
    final closeErr = timeHHMM(closeTime, 'Closing time');
    if (closeErr != null) return closeErr;
    if (parseMinutes(openTime)! >= parseMinutes(closeTime)!) {
      return 'Opening time must be earlier than closing time.';
    }
    return null;
  }

  static String? staffShift(String? start, String? end) {
    final s = (start ?? '').trim();
    final e = (end ?? '').trim();
    if (s.isEmpty && e.isEmpty) return null;
    if (s.isEmpty || e.isEmpty) {
      return 'Enter both shift start and end, or leave both blank for business hours.';
    }
    final sErr = timeHHMM(s, 'Shift start');
    if (sErr != null) return sErr;
    final eErr = timeHHMM(e, 'Shift end');
    if (eErr != null) return eErr;
    if (s == e) {
      return 'Shift start and shift end cannot be the same.';
    }
    return null;
  }

  static String? positiveInt(String? value, String label) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) {
      return '$label must be greater than 0.';
    }
    return null;
  }

  static String? nonNegativeInt(String? value, String label) {
    final cleaned = (value ?? '').trim();
    if (cleaned.isEmpty) return null;
    final parsed = int.tryParse(cleaned);
    if (parsed == null || parsed < 0) {
      return '$label cannot be negative.';
    }
    return null;
  }

  static String normalizeName(String value) => value.trim().toLowerCase();
}
