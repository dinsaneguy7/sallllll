import 'dart:convert';

class Business {
  static const List<String> defaultOverrideReasons = [
    'Preferred staff is busy',
    'Preferred staff is on break / away',
    'Customer agreed to switch staff',
    'Service skill mismatch',
    'Urgent walk-in request',
  ];

  const Business({
    required this.id,
    required this.name,
    required this.location,
    required this.phone,
    required this.openTime,
    required this.closeTime,
    required this.offDays,
    this.isLive = false,
    this.overrideReasons = defaultOverrideReasons,
    this.latitude,
    this.longitude,
    this.geofenceRadiusM = 10,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String location;
  final String phone;
  final String openTime;
  final String closeTime;
  final List<String> offDays;
  final bool isLive;
  /// Pre-added staff-override reasons used when a different staff starts a
  /// service that had a preferred staff selected (`v1.5`).
  final List<String> overrideReasons;
  /// Optional exact shop GPS coordinates (used for staff geofence in hybrid/cloud_only).
  final double? latitude;
  final double? longitude;
  /// Configurable staff check-in geofence radius in meters (default 10m).
  final int geofenceRadiusM;
  final String createdAt;
  final String updatedAt;

  bool get hasGpsLocation => latitude != null && longitude != null;

  List<String> get effectiveOverrideReasons =>
      overrideReasons.isEmpty ? defaultOverrideReasons : overrideReasons;

  Business copyWith({
    String? name,
    String? location,
    String? phone,
    String? openTime,
    String? closeTime,
    List<String>? offDays,
    bool? isLive,
    List<String>? overrideReasons,
    double? latitude,
    double? longitude,
    bool clearGpsLocation = false,
    int? geofenceRadiusM,
    String? updatedAt,
  }) {
    return Business(
      id: id,
      name: name ?? this.name,
      location: location ?? this.location,
      phone: phone ?? this.phone,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      offDays: offDays ?? this.offDays,
      isLive: isLive ?? this.isLive,
      overrideReasons: overrideReasons ?? this.overrideReasons,
      latitude: clearGpsLocation ? null : (latitude ?? this.latitude),
      longitude: clearGpsLocation ? null : (longitude ?? this.longitude),
      geofenceRadiusM: geofenceRadiusM ?? this.geofenceRadiusM,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'location': location,
        'phone': phone,
        'open_time': openTime,
        'close_time': closeTime,
        'off_days_json': jsonEncode(offDays),
        'is_live': isLive ? 1 : 0,
        'override_reasons_json': jsonEncode(effectiveOverrideReasons),
        'latitude': latitude,
        'longitude': longitude,
        'geofence_radius_m': geofenceRadiusM,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Business.fromJson(Map<String, dynamic> map) {
    final rawOff = map['off_days_json'];
    List<String> offDays = [];
    if (rawOff is String && rawOff.isNotEmpty) {
      final decoded = jsonDecode(rawOff);
      if (decoded is List) {
        offDays = decoded.map((e) => e.toString()).toList();
      }
    }
    final rawReasons = map['override_reasons_json'];
    List<String> overrideReasons = defaultOverrideReasons;
    if (rawReasons is String && rawReasons.isNotEmpty) {
      final decoded = jsonDecode(rawReasons);
      if (decoded is List && decoded.isNotEmpty) {
        overrideReasons = decoded
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }
    return Business(
      id: map['id'] as String,
      name: map['name'] as String,
      location: map['location'] as String,
      phone: map['phone'] as String,
      openTime: map['open_time'] as String,
      closeTime: map['close_time'] as String,
      offDays: offDays,
      isLive: (map['is_live'] as num? ?? 0) == 1,
      overrideReasons: overrideReasons,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      geofenceRadiusM: (map['geofence_radius_m'] as num?)?.toInt() ?? 10,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }
}

class Owner {
  const Owner({
    required this.id,
    required this.businessId,
    this.ownerCode,
    required this.name,
    required this.phone,
    this.email,
    required this.address,
    required this.pinHash,
    required this.pinSalt,
    required this.isPrimary,
    required this.servesCustomers,
    this.staffId,
    required this.createdAt,
  });

  final String id;
  final String businessId;
  /// Globally unique prefixed owner/admin code, e.g. `SAL-A01`.
  final String? ownerCode;
  final String name;
  final String phone;
  final String? email;
  final String address;
  final String pinHash;
  final String pinSalt;
  final bool isPrimary;
  final bool servesCustomers;
  final String? staffId;
  final String createdAt;

  Owner copyWith({
    String? ownerCode,
    String? name,
    String? phone,
    String? email,
    String? address,
    bool? servesCustomers,
    String? staffId,
  }) {
    return Owner(
      id: id,
      businessId: businessId,
      ownerCode: ownerCode ?? this.ownerCode,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      pinHash: pinHash,
      pinSalt: pinSalt,
      isPrimary: isPrimary,
      servesCustomers: servesCustomers ?? this.servesCustomers,
      staffId: staffId ?? this.staffId,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'owner_code': ownerCode,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'pin_hash': pinHash,
        'pin_salt': pinSalt,
        'is_primary': isPrimary ? 1 : 0,
        'serves_customers': servesCustomers ? 1 : 0,
        'staff_id': staffId,
        'created_at': createdAt,
      };

  factory Owner.fromJson(Map<String, dynamic> map) => Owner(
        id: map['id'] as String,
        businessId: map['business_id'] as String,
        ownerCode: map['owner_code'] as String?,
        name: map['name'] as String,
        phone: map['phone'] as String,
        email: map['email'] as String?,
        address: map['address'] as String,
        pinHash: map['pin_hash'] as String,
        pinSalt: map['pin_salt'] as String,
        isPrimary: (map['is_primary'] as num? ?? 0) == 1,
        servesCustomers: (map['serves_customers'] as num? ?? 0) == 1,
        staffId: map['staff_id'] as String?,
        createdAt: map['created_at'] as String,
      );
}

class Staff {
  const Staff({
    required this.id,
    required this.businessId,
    required this.name,
    required this.phone,
    this.staffCode,
    this.passwordHash,
    this.passwordSalt,
    this.shiftStart,
    this.shiftEnd,
    required this.providesAll,
    this.attendanceStatus = 'in',
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String name;
  final String phone;
  /// Auto-generated human-readable login ID (e.g. `S-01`).
  final String? staffCode;
  final String? passwordHash;
  final String? passwordSalt;
  final String? shiftStart;
  final String? shiftEnd;
  final bool providesAll;
  final String attendanceStatus;
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  bool get hasPassword =>
      passwordHash != null &&
      passwordHash!.isNotEmpty &&
      passwordSalt != null &&
      passwordSalt!.isNotEmpty;

  bool get usesBusinessHours =>
      (shiftStart == null || shiftStart!.isEmpty) &&
      (shiftEnd == null || shiftEnd!.isEmpty);

  Staff copyWith({
    String? name,
    String? phone,
    String? staffCode,
    String? passwordHash,
    String? passwordSalt,
    bool clearPassword = false,
    String? shiftStart,
    String? shiftEnd,
    bool clearShift = false,
    bool? providesAll,
    String? attendanceStatus,
    bool? isActive,
    String? updatedAt,
  }) {
    return Staff(
      id: id,
      businessId: businessId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      staffCode: staffCode ?? this.staffCode,
      passwordHash: clearPassword ? null : (passwordHash ?? this.passwordHash),
      passwordSalt: clearPassword ? null : (passwordSalt ?? this.passwordSalt),
      shiftStart: clearShift ? null : (shiftStart ?? this.shiftStart),
      shiftEnd: clearShift ? null : (shiftEnd ?? this.shiftEnd),
      providesAll: providesAll ?? this.providesAll,
      attendanceStatus: attendanceStatus ?? this.attendanceStatus,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'name': name,
        'phone': phone,
        'staff_code': staffCode,
        'password_hash': passwordHash,
        'password_salt': passwordSalt,
        'shift_start': shiftStart,
        'shift_end': shiftEnd,
        'provides_all': providesAll ? 1 : 0,
        'attendance_status': attendanceStatus,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Staff.fromJson(Map<String, dynamic> map) => Staff(
        id: map['id'] as String,
        businessId: map['business_id'] as String,
        name: map['name'] as String,
        phone: map['phone'] as String,
        staffCode: map['staff_code'] as String?,
        passwordHash: map['password_hash'] as String?,
        passwordSalt: map['password_salt'] as String?,
        shiftStart: map['shift_start'] as String?,
        shiftEnd: map['shift_end'] as String?,
        providesAll: (map['provides_all'] as num? ?? 0) == 1,
        attendanceStatus: (map['attendance_status'] as String?) ?? 'in',
        isActive: (map['is_active'] as num? ?? 1) == 1,
        createdAt: map['created_at'] as String,
        updatedAt: map['updated_at'] as String,
      );
}

enum ServiceTimeType { fixed, dynamicRange }

enum ImageSourceType { upload, url }

enum ImageCacheStatus { cached, pendingCache, failed }

class ServiceNodeImage {
  const ServiceNodeImage({
    required this.id,
    required this.serviceNodeId,
    required this.sourceType,
    this.sourceUrl,
    this.cachedBase64,
    required this.cacheStatus,
    this.mimeType,
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String serviceNodeId;
  final ImageSourceType sourceType;
  final String? sourceUrl;
  final String? cachedBase64;
  final ImageCacheStatus cacheStatus;
  final String? mimeType;
  final int sortOrder;
  final String createdAt;

  bool get isOfflineReady =>
      cacheStatus == ImageCacheStatus.cached &&
      cachedBase64 != null &&
      cachedBase64!.isNotEmpty;

  ServiceNodeImage copyWith({
    String? serviceNodeId,
    String? cachedBase64,
    ImageCacheStatus? cacheStatus,
    String? mimeType,
    int? sortOrder,
  }) {
    return ServiceNodeImage(
      id: id,
      serviceNodeId: serviceNodeId ?? this.serviceNodeId,
      sourceType: sourceType,
      sourceUrl: sourceUrl,
      cachedBase64: cachedBase64 ?? this.cachedBase64,
      cacheStatus: cacheStatus ?? this.cacheStatus,
      mimeType: mimeType ?? this.mimeType,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'service_node_id': serviceNodeId,
        'source_type': sourceType == ImageSourceType.upload ? 'upload' : 'url',
        'source_url': sourceUrl,
        'cached_base64': cachedBase64,
        'cache_status': switch (cacheStatus) {
          ImageCacheStatus.cached => 'cached',
          ImageCacheStatus.pendingCache => 'pending_cache',
          ImageCacheStatus.failed => 'failed',
        },
        'mime_type': mimeType,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };

  factory ServiceNodeImage.fromJson(Map<String, dynamic> map) {
    final rawSource = map['source_type'] as String? ?? 'upload';
    final rawStatus = map['cache_status'] as String? ?? 'cached';
    return ServiceNodeImage(
      id: map['id'] as String,
      serviceNodeId: map['service_node_id'] as String,
      sourceType: rawSource == 'url'
          ? ImageSourceType.url
          : ImageSourceType.upload,
      sourceUrl: map['source_url'] as String?,
      cachedBase64: map['cached_base64'] as String?,
      cacheStatus: switch (rawStatus) {
        'pending_cache' => ImageCacheStatus.pendingCache,
        'failed' => ImageCacheStatus.failed,
        _ => ImageCacheStatus.cached,
      },
      mimeType: map['mime_type'] as String?,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

class ServiceNode {
  const ServiceNode({
    required this.id,
    required this.businessId,
    this.parentId,
    required this.name,
    required this.hasChildren,
    this.samePrice = false,
    this.sameVisuals = false,
    this.commonPrice,
    this.ownPrice,
    this.timeType,
    this.durationMin,
    this.minMin,
    this.maxMin,
    this.bufferMin = 0,
    this.sortOrder = 0,
    this.isActive = true,
  });

  final String id;
  final String businessId;
  final String? parentId;
  final String name;
  final bool hasChildren;
  final bool samePrice;
  final bool sameVisuals;
  final int? commonPrice;
  final int? ownPrice;
  final ServiceTimeType? timeType;
  final int? durationMin;
  final int? minMin;
  final int? maxMin;
  final int bufferMin;
  final int sortOrder;
  final bool isActive;

  bool get isLeaf => !hasChildren;

  ServiceNode copyWith({
    String? name,
    bool? hasChildren,
    bool? samePrice,
    bool? sameVisuals,
    int? commonPrice,
    bool clearCommonPrice = false,
    int? ownPrice,
    bool clearOwnPrice = false,
    ServiceTimeType? timeType,
    bool clearTimeRule = false,
    int? durationMin,
    int? minMin,
    int? maxMin,
    int? bufferMin,
    int? sortOrder,
    bool? isActive,
  }) {
    return ServiceNode(
      id: id,
      businessId: businessId,
      parentId: parentId,
      name: name ?? this.name,
      hasChildren: hasChildren ?? this.hasChildren,
      samePrice: samePrice ?? this.samePrice,
      sameVisuals: sameVisuals ?? this.sameVisuals,
      commonPrice:
          clearCommonPrice ? null : (commonPrice ?? this.commonPrice),
      ownPrice: clearOwnPrice ? null : (ownPrice ?? this.ownPrice),
      timeType: clearTimeRule ? null : (timeType ?? this.timeType),
      durationMin: clearTimeRule ? null : (durationMin ?? this.durationMin),
      minMin: clearTimeRule ? null : (minMin ?? this.minMin),
      maxMin: clearTimeRule ? null : (maxMin ?? this.maxMin),
      bufferMin: clearTimeRule ? 0 : (bufferMin ?? this.bufferMin),
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'parent_id': parentId,
        'name': name,
        'has_children': hasChildren ? 1 : 0,
        'same_price': samePrice ? 1 : 0,
        'same_visuals': sameVisuals ? 1 : 0,
        'common_price': commonPrice,
        'own_price': ownPrice,
        'time_type': timeType == null
            ? null
            : (timeType == ServiceTimeType.fixed ? 'fixed' : 'dynamic'),
        'duration_min': durationMin,
        'min_min': minMin,
        'max_min': maxMin,
        'buffer_min': bufferMin,
        'sort_order': sortOrder,
        'is_active': isActive ? 1 : 0,
      };

  factory ServiceNode.fromJson(Map<String, dynamic> map) {
    final rawType = map['time_type'] as String?;
    ServiceTimeType? type;
    if (rawType == 'fixed') type = ServiceTimeType.fixed;
    if (rawType == 'dynamic') type = ServiceTimeType.dynamicRange;
    return ServiceNode(
      id: map['id'] as String,
      businessId: map['business_id'] as String,
      parentId: map['parent_id'] as String?,
      name: map['name'] as String,
      hasChildren: (map['has_children'] as num? ?? 0) == 1,
      samePrice: (map['same_price'] as num? ?? 0) == 1,
      sameVisuals: (map['same_visuals'] as num? ?? 0) == 1,
      commonPrice: (map['common_price'] as num?)?.toInt(),
      ownPrice: (map['own_price'] as num?)?.toInt(),
      timeType: type,
      durationMin: (map['duration_min'] as num?)?.toInt(),
      minMin: (map['min_min'] as num?)?.toInt(),
      maxMin: (map['max_min'] as num?)?.toInt(),
      bufferMin: (map['buffer_min'] as num?)?.toInt() ?? 0,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isActive: (map['is_active'] as num? ?? 1) == 1,
    );
  }
}

class StaffServicePermission {
  const StaffServicePermission({
    required this.staffId,
    required this.serviceNodeId,
    required this.createdAt,
  });

  final String staffId;
  final String serviceNodeId;
  final String createdAt;

  Map<String, dynamic> toJson() => {
        'staff_id': staffId,
        'service_node_id': serviceNodeId,
        'created_at': createdAt,
      };

  factory StaffServicePermission.fromJson(Map<String, dynamic> map) =>
      StaffServicePermission(
        staffId: map['staff_id'] as String,
        serviceNodeId: map['service_node_id'] as String,
        createdAt: map['created_at'] as String,
      );
}

enum TriState { unchecked, mixed, checked }

class ReadinessIssue {
  const ReadinessIssue({required this.message, this.section});

  final String message;
  final String? section;
}

class ReadinessReport {
  const ReadinessReport({
    required this.errors,
    required this.warnings,
  });

  final List<ReadinessIssue> errors;
  final List<ReadinessIssue> warnings;

  bool get isReady => errors.isEmpty;
}

class DurationRange {
  const DurationRange({required this.bestMin, required this.worstMin});

  final int bestMin;
  final int worstMin;

  String formatLabel() {
    if (bestMin == worstMin) return '$bestMin min';
    return '$bestMin–$worstMin min';
  }
}

enum QueueStatus { waiting, active, buffering, onHold, done, left }

extension QueueStatusCodec on QueueStatus {
  String get dbValue => switch (this) {
        QueueStatus.waiting => 'waiting',
        QueueStatus.active => 'active',
        QueueStatus.buffering => 'buffering',
        QueueStatus.onHold => 'on_hold',
        QueueStatus.done => 'done',
        QueueStatus.left => 'left',
      };

  static QueueStatus fromDb(String? raw) => switch (raw) {
        'active' => QueueStatus.active,
        'buffering' => QueueStatus.buffering,
        'on_hold' => QueueStatus.onHold,
        'done' => QueueStatus.done,
        'left' => QueueStatus.left,
        _ => QueueStatus.waiting,
      };
}

class DailyCounter {
  const DailyCounter({
    required this.businessId,
    required this.serviceDate,
    required this.lastTokenNumber,
  });

  final String businessId;
  final String serviceDate;
  final int lastTokenNumber;

  Map<String, dynamic> toJson() => {
        'business_id': businessId,
        'service_date': serviceDate,
        'last_token_number': lastTokenNumber,
      };

  factory DailyCounter.fromJson(Map<String, dynamic> map) => DailyCounter(
        businessId: map['business_id'] as String,
        serviceDate: map['service_date'] as String,
        lastTokenNumber: (map['last_token_number'] as num?)?.toInt() ?? 0,
      );
}

/// Immutable attendance punch event recorded whenever a staff member switches
/// between `in` (clock-in / return from break), `break`, and `leave` (`v1.10`).
class AttendanceLog {
  const AttendanceLog({
    required this.id,
    required this.businessId,
    required this.staffId,
    required this.serviceDate,
    required this.status,
    this.previousStatus,
    required this.recordedAt,
    this.source = 'staff',
    this.note,
  });

  final String id;
  final String businessId;
  final String staffId;
  final String serviceDate;
  /// `'in' | 'break' | 'leave'`
  final String status;
  final String? previousStatus;
  final String recordedAt;
  /// `'staff' | 'owner' | 'system'`
  final String source;
  final String? note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'staff_id': staffId,
        'service_date': serviceDate,
        'status': status,
        'previous_status': previousStatus,
        'recorded_at': recordedAt,
        'source': source,
        'note': note,
      };

  factory AttendanceLog.fromJson(Map<String, dynamic> map) => AttendanceLog(
        id: map['id'] as String,
        businessId: map['business_id'] as String,
        staffId: map['staff_id'] as String,
        serviceDate: map['service_date'] as String,
        status: (map['status'] as String?) ?? 'in',
        previousStatus: map['previous_status'] as String?,
        recordedAt: map['recorded_at'] as String,
        source: (map['source'] as String?) ?? 'staff',
        note: map['note'] as String?,
      );
}

/// A single bookable leaf service selected by a walk-in customer, along with
/// its own optional preferred staff member (`null` = Anyone / Fastest),
/// individual start/buffer/complete lifecycle, and preferred-staff override audit (`v1.5`).
class QueueServiceSelection {
  const QueueServiceSelection({
    required this.serviceNodeId,
    this.preferredStaffId,
    this.assignedStaffId,
    this.status = QueueStatus.waiting,
    this.startedAt,
    this.bufferStartedAt,
    this.completedAt,
    this.overrideReason,
    this.overrideOriginalStaffId,
  });

  final String serviceNodeId;
  final String? preferredStaffId;
  final String? assignedStaffId;
  /// Individual service progress: `waiting` | `active` | `buffering` | `done`.
  final QueueStatus status;
  final String? startedAt;
  final String? bufferStartedAt;
  final String? completedAt;
  /// Required pre-added reason when a staff other than `preferredStaffId` starts this service.
  final String? overrideReason;
  final String? overrideOriginalStaffId;

  QueueServiceSelection copyWith({
    String? serviceNodeId,
    String? preferredStaffId,
    bool clearPreferredStaff = false,
    String? assignedStaffId,
    bool clearAssignedStaff = false,
    QueueStatus? status,
    String? startedAt,
    bool clearStartedAt = false,
    String? bufferStartedAt,
    bool clearBufferStartedAt = false,
    String? completedAt,
    String? overrideReason,
    String? overrideOriginalStaffId,
    bool clearOverride = false,
  }) {
    return QueueServiceSelection(
      serviceNodeId: serviceNodeId ?? this.serviceNodeId,
      preferredStaffId: clearPreferredStaff
          ? null
          : (preferredStaffId ?? this.preferredStaffId),
      assignedStaffId: clearAssignedStaff
          ? null
          : (assignedStaffId ?? this.assignedStaffId),
      status: status ?? this.status,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      bufferStartedAt: clearBufferStartedAt
          ? null
          : (bufferStartedAt ?? this.bufferStartedAt),
      completedAt: completedAt ?? this.completedAt,
      overrideReason:
          clearOverride ? null : (overrideReason ?? this.overrideReason),
      overrideOriginalStaffId: clearOverride
          ? null
          : (overrideOriginalStaffId ?? this.overrideOriginalStaffId),
    );
  }

  Map<String, dynamic> toJson() => {
        'service_node_id': serviceNodeId,
        'preferred_staff_id': preferredStaffId,
        'assigned_staff_id': assignedStaffId,
        'status': status.dbValue,
        'started_at': startedAt,
        'buffer_started_at': bufferStartedAt,
        'completed_at': completedAt,
        'override_reason': overrideReason,
        'override_original_staff_id': overrideOriginalStaffId,
      };

  factory QueueServiceSelection.fromJson(
    Map<String, dynamic> map, {
    QueueStatus fallbackStatus = QueueStatus.waiting,
    String? fallbackStartedAt,
    String? fallbackCompletedAt,
  }) {
    final rawStatus = map['status'] as String?;
    return QueueServiceSelection(
      serviceNodeId: map['service_node_id'] as String,
      preferredStaffId: map['preferred_staff_id'] as String?,
      assignedStaffId: map['assigned_staff_id'] as String?,
      status: rawStatus == null
          ? fallbackStatus
          : QueueStatusCodec.fromDb(rawStatus),
      startedAt: (map['started_at'] as String?) ?? fallbackStartedAt,
      bufferStartedAt: map['buffer_started_at'] as String?,
      completedAt: (map['completed_at'] as String?) ?? fallbackCompletedAt,
      overrideReason: map['override_reason'] as String?,
      overrideOriginalStaffId: map['override_original_staff_id'] as String?,
    );
  }
}

enum PaymentStatus { unpaid, paid }

extension PaymentStatusCodec on PaymentStatus {
  String get dbValue => switch (this) {
        PaymentStatus.unpaid => 'unpaid',
        PaymentStatus.paid => 'paid',
      };

  static PaymentStatus fromDb(String? raw, {QueueStatus? customerStatus}) {
    if (raw == 'paid') return PaymentStatus.paid;
    if (raw == 'unpaid') return PaymentStatus.unpaid;
    // Backwards compatibility: legacy `done` records without `payment_status`
    // are treated as already settled so they don't flood "Ready to Pay".
    return customerStatus == QueueStatus.done
        ? PaymentStatus.paid
        : PaymentStatus.unpaid;
  }
}

enum DiscountType { none, fixed, percent, custom }

extension DiscountTypeCodec on DiscountType {
  String get dbValue => switch (this) {
        DiscountType.none => 'none',
        DiscountType.fixed => 'fixed',
        DiscountType.percent => 'percent',
        DiscountType.custom => 'custom',
      };

  static DiscountType fromDb(String? raw) => switch (raw) {
        'fixed' => DiscountType.fixed,
        'percent' => DiscountType.percent,
        'custom' => DiscountType.custom,
        _ => DiscountType.none,
      };
}

enum PaymentMethod { cash, qr, card, other }

extension PaymentMethodCodec on PaymentMethod {
  String get dbValue => switch (this) {
        PaymentMethod.cash => 'cash',
        PaymentMethod.qr => 'qr',
        PaymentMethod.card => 'card',
        PaymentMethod.other => 'other',
      };

  String get label => switch (this) {
        PaymentMethod.cash => 'Cash',
        PaymentMethod.qr => 'QR / Online',
        PaymentMethod.card => 'Card',
        PaymentMethod.other => 'Other',
      };

  static PaymentMethod fromDb(String? raw) => switch (raw) {
        'qr' => PaymentMethod.qr,
        'card' => PaymentMethod.card,
        'other' => PaymentMethod.other,
        _ => PaymentMethod.cash,
      };
}

class PricingBreakdown {
  const PricingBreakdown({
    required this.subtotalAmount,
    required this.discountType,
    required this.discountValue,
    required this.discountAmount,
    required this.finalAmount,
  });

  final int subtotalAmount;
  final DiscountType discountType;
  final double discountValue;
  /// Positive = discount deducted from subtotal. Negative = custom surcharge above subtotal.
  final int discountAmount;
  final int finalAmount;
}

class QueueCustomer {
  const QueueCustomer({
    required this.id,
    required this.businessId,
    required this.serviceDate,
    required this.tokenNumber,
    required this.tokenCode,
    required this.name,
    this.photoBase64,
    required this.serviceNodeId,
    this.preferredStaffId,
    this.assignedStaffId,
    this.serviceSelections = const [],
    this.status = QueueStatus.waiting,
    this.paymentStatus = PaymentStatus.unpaid,
    this.subtotalAmount,
    this.discountType = DiscountType.none,
    this.discountValue = 0,
    this.discountAmount,
    this.finalAmount,
    this.paymentMethod,
    this.paymentNote,
    this.paidAt,
    required this.registeredAt,
    this.startedAt,
    this.completedAt,
    this.leftAt,
    this.actionLogs = const [],
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String serviceDate;
  final int tokenNumber;
  final String tokenCode;
  final String name;
  /// Optional tap-to-capture customer photo stored offline as compressed base64 (`v1.9`).
  /// Lets non-techy walk-in customers skip typing a name. Not face recognition.
  final String? photoBase64;
  /// Primary service node ID (always equals `effectiveServiceSelections.first.serviceNodeId`).
  final String serviceNodeId;
  final String? preferredStaffId;
  final String? assignedStaffId;
  /// Ordered list of 1+ selected services with per-service staff preferences (`v1.3`).
  final List<QueueServiceSelection> serviceSelections;
  final QueueStatus status;
  /// Combined customer-level payment status (`v1.8`). Customers pay once for all services together.
  final PaymentStatus paymentStatus;
  final int? subtotalAmount;
  final DiscountType discountType;
  final double discountValue;
  /// Positive = discount deducted; negative = custom total above subtotal.
  final int? discountAmount;
  final int? finalAmount;
  final PaymentMethod? paymentMethod;
  final String? paymentNote;
  final String? paidAt;
  final String registeredAt;
  final String? startedAt;
  final String? completedAt;
  final String? leftAt;
  /// Audit notes for Undo Start / Cancel Service / Payment actions (`v1.7`–`v1.8`).
  final List<String> actionLogs;
  final String updatedAt;

  /// Backwards-compatible accessor returning [serviceSelections] when present,
  /// or synthesizing a single entry from the legacy `v1.2` fields.
  List<QueueServiceSelection> get effectiveServiceSelections {
    if (serviceSelections.isNotEmpty) return serviceSelections;
    return [
      QueueServiceSelection(
        serviceNodeId: serviceNodeId,
        preferredStaffId: preferredStaffId,
        assignedStaffId: assignedStaffId,
      ),
    ];
  }

  bool get hasPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  bool usesServiceNode(String nodeId) =>
      effectiveServiceSelections.any((s) => s.serviceNodeId == nodeId);

  bool referencesStaff(String staffId) {
    if (assignedStaffId == staffId || preferredStaffId == staffId) return true;
    return effectiveServiceSelections.any(
      (s) => s.preferredStaffId == staffId || s.assignedStaffId == staffId,
    );
  }

  QueueCustomer copyWith({
    int? tokenNumber,
    String? tokenCode,
    String? name,
    String? photoBase64,
    bool clearPhoto = false,
    String? serviceNodeId,
    String? preferredStaffId,
    bool clearPreferredStaff = false,
    String? assignedStaffId,
    bool clearAssignedStaff = false,
    List<QueueServiceSelection>? serviceSelections,
    QueueStatus? status,
    PaymentStatus? paymentStatus,
    int? subtotalAmount,
    DiscountType? discountType,
    double? discountValue,
    int? discountAmount,
    int? finalAmount,
    PaymentMethod? paymentMethod,
    String? paymentNote,
    String? paidAt,
    String? startedAt,
    String? completedAt,
    String? leftAt,
    List<String>? actionLogs,
    String? updatedAt,
  }) {
    final nextSelections = serviceSelections ?? this.serviceSelections;
    return QueueCustomer(
      id: id,
      businessId: businessId,
      serviceDate: serviceDate,
      tokenNumber: tokenNumber ?? this.tokenNumber,
      tokenCode: tokenCode ?? this.tokenCode,
      name: name ?? this.name,
      photoBase64: clearPhoto ? null : (photoBase64 ?? this.photoBase64),
      serviceNodeId: serviceNodeId ?? this.serviceNodeId,
      preferredStaffId: clearPreferredStaff
          ? null
          : (preferredStaffId ?? this.preferredStaffId),
      assignedStaffId: clearAssignedStaff
          ? null
          : (assignedStaffId ?? this.assignedStaffId),
      serviceSelections: nextSelections,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      discountAmount: discountAmount ?? this.discountAmount,
      finalAmount: finalAmount ?? this.finalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentNote: paymentNote ?? this.paymentNote,
      paidAt: paidAt ?? this.paidAt,
      registeredAt: registeredAt,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      leftAt: leftAt ?? this.leftAt,
      actionLogs: actionLogs ?? this.actionLogs,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    final selections = effectiveServiceSelections;
    return {
      'id': id,
      'business_id': businessId,
      'service_date': serviceDate,
      'token_number': tokenNumber,
      'token_code': tokenCode,
      'name': name,
      'photo_base64': photoBase64,
      'service_node_id': selections.first.serviceNodeId,
      'preferred_staff_id': selections.first.preferredStaffId,
      'assigned_staff_id': assignedStaffId,
      'service_selections_json':
          jsonEncode(selections.map((s) => s.toJson()).toList()),
      'status': status.dbValue,
      'payment_status': paymentStatus.dbValue,
      'subtotal_amount': subtotalAmount,
      'discount_type': discountType.dbValue,
      'discount_value': discountValue,
      'discount_amount': discountAmount,
      'final_amount': finalAmount,
      'payment_method': paymentMethod?.dbValue,
      'payment_note': paymentNote,
      'paid_at': paidAt,
      'registered_at': registeredAt,
      'started_at': startedAt,
      'completed_at': completedAt,
      'left_at': leftAt,
      'action_logs_json': jsonEncode(actionLogs),
      'updated_at': updatedAt,
    };
  }

  factory QueueCustomer.fromJson(Map<String, dynamic> map) {
    final legacyServiceId = map['service_node_id'] as String;
    final legacyPrefId = map['preferred_staff_id'] as String?;
    final legacyAssignedId = map['assigned_staff_id'] as String?;
    final legacyStatus = QueueStatusCodec.fromDb(map['status'] as String?);
    final legacyStartedAt = map['started_at'] as String?;
    final legacyCompletedAt = map['completed_at'] as String?;
    final selectionFallbackStatus =
        legacyStatus == QueueStatus.left ? QueueStatus.waiting : legacyStatus;
    List<QueueServiceSelection> parsedSelections = const [];
    final rawSelections = map['service_selections_json'];
    if (rawSelections is String && rawSelections.isNotEmpty) {
      final decoded = jsonDecode(rawSelections);
      if (decoded is List) {
        parsedSelections = decoded
            .whereType<Map>()
            .map(
              (e) => QueueServiceSelection.fromJson(
                Map<String, dynamic>.from(e),
                fallbackStatus: selectionFallbackStatus,
                fallbackStartedAt: legacyStartedAt,
                fallbackCompletedAt: legacyCompletedAt,
              ),
            )
            .toList();
      }
    }
    if (parsedSelections.isEmpty) {
      parsedSelections = [
        QueueServiceSelection(
          serviceNodeId: legacyServiceId,
          preferredStaffId: legacyPrefId,
          assignedStaffId: legacyAssignedId,
          status: selectionFallbackStatus,
          startedAt: legacyStartedAt,
          completedAt: legacyCompletedAt,
        ),
      ];
    }
    List<String> parsedActionLogs = const [];
    final rawActionLogs = map['action_logs_json'];
    if (rawActionLogs is String && rawActionLogs.isNotEmpty) {
      final decodedLogs = jsonDecode(rawActionLogs);
      if (decodedLogs is List) {
        parsedActionLogs = decodedLogs.map((e) => e.toString()).toList();
      }
    }
    final rawPayMethod = map['payment_method'] as String?;
    return QueueCustomer(
      id: map['id'] as String,
      businessId: map['business_id'] as String,
      serviceDate: map['service_date'] as String,
      tokenNumber: (map['token_number'] as num?)?.toInt() ?? 1,
      tokenCode: map['token_code'] as String,
      name: map['name'] as String,
      photoBase64: map['photo_base64'] as String?,
      serviceNodeId: parsedSelections.first.serviceNodeId,
      preferredStaffId: parsedSelections.first.preferredStaffId,
      assignedStaffId: legacyAssignedId,
      serviceSelections: parsedSelections,
      status: legacyStatus,
      paymentStatus: PaymentStatusCodec.fromDb(
        map['payment_status'] as String?,
        customerStatus: legacyStatus,
      ),
      subtotalAmount: (map['subtotal_amount'] as num?)?.toInt(),
      discountType: DiscountTypeCodec.fromDb(map['discount_type'] as String?),
      discountValue: (map['discount_value'] as num?)?.toDouble() ?? 0,
      discountAmount: (map['discount_amount'] as num?)?.toInt(),
      finalAmount: (map['final_amount'] as num?)?.toInt(),
      paymentMethod:
          rawPayMethod == null ? null : PaymentMethodCodec.fromDb(rawPayMethod),
      paymentNote: map['payment_note'] as String?,
      paidAt: map['paid_at'] as String?,
      registeredAt: map['registered_at'] as String,
      startedAt: map['started_at'] as String?,
      completedAt: map['completed_at'] as String?,
      leftAt: map['left_at'] as String?,
      actionLogs: parsedActionLogs,
      updatedAt: map['updated_at'] as String,
    );
  }
}

enum QueueEtaStatus { estimated, noEligibleStaff }

class ServiceSelectionEstimate {
  const ServiceSelectionEstimate({
    required this.serviceNodeId,
    required this.status,
    this.preferredStaffId,
    this.staffId,
    this.bestAt,
    this.worstAt,
  });

  final String serviceNodeId;
  final QueueEtaStatus status;
  final String? preferredStaffId;
  final String? staffId;
  final DateTime? bestAt;
  final DateTime? worstAt;
}

class StaffQueuePreview {
  const StaffQueuePreview({
    required this.staff,
    required this.isBusy,
    required this.isRunningLate,
    required this.minWaitMin,
    required this.worstWaitMin,
    required this.nextFreeBestAt,
    required this.nextFreeWorstAt,
    required this.projectedQueueNumber,
    required this.waitingAheadCount,
  });

  final Staff staff;
  final bool isBusy;
  final bool isRunningLate;
  final int minWaitMin;
  final int worstWaitMin;
  final DateTime nextFreeBestAt;
  final DateTime nextFreeWorstAt;
  /// 1-based position this customer would take in this staff member's line.
  final int projectedQueueNumber;
  final int waitingAheadCount;

  String get shortAvailabilityLabel {
    if (!isBusy && waitingAheadCount == 0 && minWaitMin == 0) {
      return 'Free now • #1 in line';
    }
    if (isRunningLate) {
      return 'Late • #$projectedQueueNumber in line';
    }
    final waitText = minWaitMin == 0 ? 'Free soon' : 'Min ~$minWaitMin min';
    return '${isBusy ? 'Busy' : 'Waiting'} ($waitText) • #$projectedQueueNumber in line';
  }
}

class QueueEstimate {
  const QueueEstimate({
    required this.status,
    this.staffId,
    this.bestAt,
    this.worstAt,
    this.queuePosition = 0,
    this.canStart = false,
    this.isRunningLate = false,
    this.selectionEstimates = const [],
    required this.statusBadge,
  });

  final QueueEtaStatus status;
  final String? staffId;
  final DateTime? bestAt;
  final DateTime? worstAt;
  final int queuePosition;
  final bool canStart;
  final bool isRunningLate;
  final List<ServiceSelectionEstimate> selectionEstimates;
  final String statusBadge;
}

class QueueSnapshot {
  const QueueSnapshot({
    required this.serviceDate,
    required this.todayCustomers,
    required this.estimates,
    required this.presentStaff,
    required this.busyStaffIds,
    required this.activeCount,
    required this.waitingCount,
    this.holdCount = 0,
    required this.doneCount,
    required this.leftCount,
    this.nextCustomer,
  });

  final String serviceDate;
  final List<QueueCustomer> todayCustomers;
  final Map<String, QueueEstimate> estimates;
  final List<Staff> presentStaff;
  final Set<String> busyStaffIds;
  final int activeCount;
  final int waitingCount;
  final int holdCount;
  final int doneCount;
  final int leftCount;
  final QueueCustomer? nextCustomer;

  List<QueueCustomer> get activeCustomers => todayCustomers
      .where((c) => c.status == QueueStatus.active)
      .toList()
    ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

  List<QueueCustomer> get waitingCustomers => todayCustomers
      .where((c) => c.status == QueueStatus.waiting)
      .toList()
    ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

  List<QueueCustomer> get onHoldCustomers => todayCustomers
      .where((c) => c.status == QueueStatus.onHold)
      .toList()
    ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

  List<QueueCustomer> get unpaidDoneCustomers => todayCustomers
      .where(
        (c) =>
            c.status == QueueStatus.done &&
            c.paymentStatus == PaymentStatus.unpaid,
      )
      .toList()
    ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

  List<QueueCustomer> get paidTodayCustomers => todayCustomers
      .where(
        (c) =>
            c.status == QueueStatus.done &&
            c.paymentStatus == PaymentStatus.paid,
      )
      .toList()
    ..sort((a, b) => a.tokenNumber.compareTo(b.tokenNumber));

  int get paidTodayTotal => paidTodayCustomers.fold<int>(
        0,
        (sum, c) => sum + (c.finalAmount ?? 0),
      );

  QueueCustomer? activeForStaff(String staffId) {
    for (final c in todayCustomers) {
      if (c.status != QueueStatus.active) continue;
      final selections = c.effectiveServiceSelections;
      if (selections.any(
        (s) => s.status == QueueStatus.active && s.assignedStaffId == staffId,
      )) {
        return c;
      }
      if (c.assignedStaffId == staffId &&
          !selections.any((s) => s.status == QueueStatus.active)) {
        return c;
      }
    }
    return null;
  }

  QueueServiceSelection? activeSelectionForStaff(String staffId) {
    for (final c in todayCustomers) {
      if (c.status != QueueStatus.active) continue;
      for (final s in c.effectiveServiceSelections) {
        if (s.status == QueueStatus.active && s.assignedStaffId == staffId) {
          return s;
        }
      }
    }
    return null;
  }

  QueueCustomer? firstWaitingForStaff(String staffId) {
    for (final c in waitingCustomers) {
      final est = estimates[c.id];
      if (est != null &&
          est.status == QueueEtaStatus.estimated &&
          est.staffId == staffId) {
        return c;
      }
    }
    return null;
  }
}
