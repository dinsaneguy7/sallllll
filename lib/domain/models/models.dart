import 'dart:convert';

class Business {
  const Business({
    required this.id,
    required this.name,
    required this.location,
    required this.phone,
    required this.openTime,
    required this.closeTime,
    required this.offDays,
    this.isLive = false,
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
  final String createdAt;
  final String updatedAt;

  Business copyWith({
    String? name,
    String? location,
    String? phone,
    String? openTime,
    String? closeTime,
    List<String>? offDays,
    bool? isLive,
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
    return Business(
      id: map['id'] as String,
      name: map['name'] as String,
      location: map['location'] as String,
      phone: map['phone'] as String,
      openTime: map['open_time'] as String,
      closeTime: map['close_time'] as String,
      offDays: offDays,
      isLive: (map['is_live'] as num? ?? 0) == 1,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }
}

class Owner {
  const Owner({
    required this.id,
    required this.businessId,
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
  final String? shiftStart;
  final String? shiftEnd;
  final bool providesAll;
  final String attendanceStatus;
  final bool isActive;
  final String createdAt;
  final String updatedAt;

  bool get usesBusinessHours =>
      (shiftStart == null || shiftStart!.isEmpty) &&
      (shiftEnd == null || shiftEnd!.isEmpty);

  Staff copyWith({
    String? name,
    String? phone,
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
