import 'dart:convert';

import '../../domain/models/models.dart';

/// Pure bidirectional mappers between KioskKhata v1.10 local Dart models and
/// Supabase PostgreSQL v2.0 multi-tenant/multi-branch rows.
class SyncMappers {
  static String _nowIso() => DateTime.now().toUtc().toIso8601String();

  static List<String> _stringList(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    if (raw is String && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    }
    return const [];
  }

  static List<Map<String, dynamic>> _mapList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (raw is String && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return const [];
  }

  static bool _asBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return fallback;
  }

  // ── Business <-> branches ──────────────────────────────────────────────────

  static Map<String, dynamic> businessToRow(
    Business b, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    return {
      'id': branchId,
      'tenant_id': tenantId,
      'name': b.name,
      'location': b.location,
      'phone': b.phone,
      'open_time': b.openTime,
      'close_time': b.closeTime,
      'off_days': b.offDays,
      'override_reasons': b.effectiveOverrideReasons,
      'is_live': b.isLive,
      'latitude': b.latitude,
      'longitude': b.longitude,
      'geofence_radius_m': b.geofenceRadiusM,
      'last_modified_by_device': deviceId,
      'created_at': b.createdAt,
      'updated_at': b.updatedAt,
    };
  }

  static Business businessFromRow(Map<String, dynamic> r) {
    return Business(
      id: r['id'] as String,
      name: r['name'] as String,
      location: r['location'] as String,
      phone: r['phone'] as String,
      openTime: r['open_time'] as String,
      closeTime: r['close_time'] as String,
      offDays: _stringList(r['off_days']),
      isLive: _asBool(r['is_live']),
      overrideReasons: _stringList(r['override_reasons']).isEmpty
          ? Business.defaultOverrideReasons
          : _stringList(r['override_reasons']),
      latitude: (r['latitude'] as num?)?.toDouble(),
      longitude: (r['longitude'] as num?)?.toDouble(),
      geofenceRadiusM: (r['geofence_radius_m'] as num?)?.toInt() ?? 10,
      createdAt: (r['created_at'] as String?) ?? _nowIso(),
      updatedAt: (r['updated_at'] as String?) ?? _nowIso(),
    );
  }

  // ── Owner <-> owners ───────────────────────────────────────────────────────

  static Map<String, dynamic> ownerToRow(
    Owner o, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    return {
      'id': o.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'owner_code': o.ownerCode,
      'name': o.name,
      'phone': o.phone,
      'email': o.email,
      'address': o.address,
      'pin_hash': o.pinHash,
      'pin_salt': o.pinSalt,
      'is_primary': o.isPrimary,
      'serves_customers': o.servesCustomers,
      'staff_id': o.staffId,
      'last_modified_by_device': deviceId,
      'created_at': o.createdAt,
    };
  }

  static Owner ownerFromRow(Map<String, dynamic> r) {
    return Owner(
      id: r['id'] as String,
      businessId: (r['branch_id'] as String?) ?? '',
      ownerCode: r['owner_code'] as String?,
      name: r['name'] as String,
      phone: r['phone'] as String,
      email: r['email'] as String?,
      address: r['address'] as String,
      pinHash: r['pin_hash'] as String,
      pinSalt: r['pin_salt'] as String,
      isPrimary: _asBool(r['is_primary']),
      servesCustomers: _asBool(r['serves_customers']),
      staffId: r['staff_id'] as String?,
      createdAt: (r['created_at'] as String?) ?? _nowIso(),
    );
  }

  // ── Staff <-> staff ────────────────────────────────────────────────────────

  static Map<String, dynamic> staffToRow(
    Staff s, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    return {
      'id': s.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'name': s.name,
      'phone': s.phone,
      'staff_code': s.staffCode,
      'password_hash': s.passwordHash,
      'password_salt': s.passwordSalt,
      'shift_start': s.shiftStart,
      'shift_end': s.shiftEnd,
      'provides_all': s.providesAll,
      'attendance_status': s.attendanceStatus,
      'is_active': s.isActive,
      'last_modified_by_device': deviceId,
      'created_at': s.createdAt,
      'updated_at': s.updatedAt,
    };
  }

  static Staff staffFromRow(Map<String, dynamic> r) {
    return Staff(
      id: r['id'] as String,
      businessId: (r['branch_id'] as String?) ?? '',
      ownerCode: r['owner_code'] as String?,
      name: r['name'] as String,
      phone: r['phone'] as String,
      staffCode: r['staff_code'] as String?,
      passwordHash: r['password_hash'] as String?,
      passwordSalt: r['password_salt'] as String?,
      shiftStart: r['shift_start'] as String?,
      shiftEnd: r['shift_end'] as String?,
      providesAll: _asBool(r['provides_all']),
      attendanceStatus: (r['attendance_status'] as String?) ?? 'in',
      isActive: _asBool(r['is_active'], fallback: true),
      createdAt: (r['created_at'] as String?) ?? _nowIso(),
      updatedAt: (r['updated_at'] as String?) ?? _nowIso(),
    );
  }

  // ── ServiceNode <-> service_nodes ──────────────────────────────────────────

  static Map<String, dynamic> serviceNodeToRow(
    ServiceNode n, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    return {
      'id': n.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'parent_id': n.parentId,
      'name': n.name,
      'has_children': n.hasChildren,
      'same_price': n.samePrice,
      'same_visuals': n.sameVisuals,
      'common_price': n.commonPrice,
      'own_price': n.ownPrice,
      'time_type': n.timeType == null
          ? null
          : (n.timeType == ServiceTimeType.fixed ? 'fixed' : 'dynamic'),
      'duration_min': n.durationMin,
      'min_min': n.minMin,
      'max_min': n.maxMin,
      'buffer_min': n.bufferMin,
      'sort_order': n.sortOrder,
      'is_active': n.isActive,
      'last_modified_by_device': deviceId,
    };
  }

  static ServiceNode serviceNodeFromRow(Map<String, dynamic> r) {
    final rawType = r['time_type'] as String?;
    ServiceTimeType? timeType;
    if (rawType == 'fixed') timeType = ServiceTimeType.fixed;
    if (rawType == 'dynamic') timeType = ServiceTimeType.dynamicRange;
    return ServiceNode(
      id: r['id'] as String,
      businessId: (r['branch_id'] as String?) ?? '',
      parentId: r['parent_id'] as String?,
      name: r['name'] as String,
      hasChildren: _asBool(r['has_children']),
      samePrice: _asBool(r['same_price']),
      sameVisuals: _asBool(r['same_visuals']),
      commonPrice: (r['common_price'] as num?)?.toInt(),
      ownPrice: (r['own_price'] as num?)?.toInt(),
      timeType: timeType,
      durationMin: (r['duration_min'] as num?)?.toInt(),
      minMin: (r['min_min'] as num?)?.toInt(),
      maxMin: (r['max_min'] as num?)?.toInt(),
      bufferMin: (r['buffer_min'] as num?)?.toInt() ?? 0,
      sortOrder: (r['sort_order'] as num?)?.toInt() ?? 0,
      isActive: _asBool(r['is_active'], fallback: true),
    );
  }

  // ── ServiceNodeImage <-> service_node_images ───────────────────────────────

  static Map<String, dynamic> serviceNodeImageToRow(
    ServiceNodeImage img, {
    required String tenantId,
    required String branchId,
  }) {
    return {
      'id': img.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'service_node_id': img.serviceNodeId,
      'source_type': img.sourceType == ImageSourceType.upload ? 'upload' : 'url',
      'source_url': img.sourceUrl,
      'cached_base64': img.cachedBase64,
      'cache_status': switch (img.cacheStatus) {
        ImageCacheStatus.cached => 'cached',
        ImageCacheStatus.pendingCache => 'pending_cache',
        ImageCacheStatus.failed => 'failed',
      },
      'mime_type': img.mimeType,
      'sort_order': img.sortOrder,
      'created_at': img.createdAt,
    };
  }

  static ServiceNodeImage serviceNodeImageFromRow(Map<String, dynamic> r) {
    final rawSource = (r['source_type'] as String?) ?? 'upload';
    final rawStatus = (r['cache_status'] as String?) ?? 'cached';
    return ServiceNodeImage(
      id: r['id'] as String,
      serviceNodeId: r['service_node_id'] as String,
      sourceType:
          rawSource == 'url' ? ImageSourceType.url : ImageSourceType.upload,
      sourceUrl: r['source_url'] as String?,
      cachedBase64: r['cached_base64'] as String?,
      cacheStatus: switch (rawStatus) {
        'pending_cache' => ImageCacheStatus.pendingCache,
        'failed' => ImageCacheStatus.failed,
        _ => ImageCacheStatus.cached,
      },
      mimeType: r['mime_type'] as String?,
      sortOrder: (r['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: (r['created_at'] as String?) ?? '',
    );
  }

  // ── StaffServicePermission <-> staff_service_permissions ───────────────────

  static Map<String, dynamic> permissionToRow(
    StaffServicePermission p, {
    required String tenantId,
    required String branchId,
  }) {
    return {
      'tenant_id': tenantId,
      'branch_id': branchId,
      'staff_id': p.staffId,
      'service_node_id': p.serviceNodeId,
      'created_at': p.createdAt,
    };
  }

  static StaffServicePermission permissionFromRow(Map<String, dynamic> r) {
    return StaffServicePermission(
      staffId: r['staff_id'] as String,
      serviceNodeId: r['service_node_id'] as String,
      createdAt: (r['created_at'] as String?) ?? _nowIso(),
    );
  }

  // ── DailyCounter <-> daily_counters ────────────────────────────────────────

  static Map<String, dynamic> dailyCounterToRow(
    DailyCounter c, {
    required String tenantId,
    required String branchId,
  }) {
    return {
      'tenant_id': tenantId,
      'branch_id': branchId,
      'service_date': c.serviceDate,
      'last_token_number': c.lastTokenNumber,
    };
  }

  static DailyCounter dailyCounterFromRow(Map<String, dynamic> r) {
    return DailyCounter(
      businessId: (r['branch_id'] as String?) ?? '',
      serviceDate: r['service_date'] as String,
      lastTokenNumber: (r['last_token_number'] as num?)?.toInt() ?? 0,
    );
  }

  // ── QueueCustomer <-> queue_customers ──────────────────────────────────────

  static Map<String, dynamic> queueCustomerToRow(
    QueueCustomer c, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    final selections = c.effectiveServiceSelections;
    return {
      'id': c.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'service_date': c.serviceDate,
      'token_number': c.tokenNumber,
      'token_code': c.tokenCode,
      'name': c.name,
      'photo_base64': c.photoBase64,
      'service_node_id': selections.first.serviceNodeId,
      'preferred_staff_id': selections.first.preferredStaffId,
      'assigned_staff_id': c.assignedStaffId,
      'service_selections': selections.map((s) => s.toJson()).toList(),
      'status': c.status.dbValue,
      'payment_status': c.paymentStatus.dbValue,
      'subtotal_amount': c.subtotalAmount,
      'discount_type': c.discountType.dbValue,
      'discount_value': c.discountValue,
      'discount_amount': c.discountAmount,
      'final_amount': c.finalAmount,
      'payment_method': c.paymentMethod?.dbValue,
      'payment_note': c.paymentNote,
      'paid_at': c.paidAt,
      'registered_at': c.registeredAt,
      'started_at': c.startedAt,
      'completed_at': c.completedAt,
      'left_at': c.leftAt,
      'action_logs': c.actionLogs,
      'last_modified_by_device': deviceId,
      'updated_at': c.updatedAt,
    };
  }

  static QueueCustomer queueCustomerFromRow(Map<String, dynamic> r) {
    final legacyStatus = QueueStatusCodec.fromDb(r['status'] as String?);
    final selectionFallbackStatus =
        legacyStatus == QueueStatus.left ? QueueStatus.waiting : legacyStatus;
    final legacyStartedAt = r['started_at'] as String?;
    final legacyCompletedAt = r['completed_at'] as String?;

    final rawSelections = _mapList(r['service_selections']);
    final selections = rawSelections.isNotEmpty
        ? rawSelections
            .map(
              (m) => QueueServiceSelection.fromJson(
                m,
                fallbackStatus: selectionFallbackStatus,
                fallbackStartedAt: legacyStartedAt,
                fallbackCompletedAt: legacyCompletedAt,
              ),
            )
            .toList()
        : [
            QueueServiceSelection(
              serviceNodeId: r['service_node_id'] as String,
              preferredStaffId: r['preferred_staff_id'] as String?,
              assignedStaffId: r['assigned_staff_id'] as String?,
              status: selectionFallbackStatus,
              startedAt: legacyStartedAt,
              completedAt: legacyCompletedAt,
            ),
          ];

    final rawPayMethod = r['payment_method'] as String?;

    return QueueCustomer(
      id: r['id'] as String,
      businessId: (r['branch_id'] as String?) ?? '',
      serviceDate: r['service_date'] as String,
      tokenNumber: (r['token_number'] as num).toInt(),
      tokenCode: r['token_code'] as String,
      name: r['name'] as String,
      photoBase64: r['photo_base64'] as String?,
      serviceNodeId: r['service_node_id'] as String,
      preferredStaffId: r['preferred_staff_id'] as String?,
      assignedStaffId: r['assigned_staff_id'] as String?,
      serviceSelections: selections,
      status: legacyStatus,
      paymentStatus: PaymentStatusCodec.fromDb(
        r['payment_status'] as String?,
        customerStatus: legacyStatus,
      ),
      subtotalAmount: (r['subtotal_amount'] as num?)?.toInt(),
      discountType: DiscountTypeCodec.fromDb(r['discount_type'] as String?),
      discountValue: (r['discount_value'] as num?)?.toDouble() ?? 0,
      discountAmount: (r['discount_amount'] as num?)?.toInt(),
      finalAmount: (r['final_amount'] as num?)?.toInt(),
      paymentMethod: rawPayMethod == null
          ? null
          : PaymentMethodCodec.fromDb(rawPayMethod),
      paymentNote: r['payment_note'] as String?,
      paidAt: r['paid_at'] as String?,
      registeredAt: (r['registered_at'] as String?) ?? _nowIso(),
      startedAt: legacyStartedAt,
      completedAt: legacyCompletedAt,
      leftAt: r['left_at'] as String?,
      actionLogs: _stringList(r['action_logs']),
      updatedAt: (r['updated_at'] as String?) ?? _nowIso(),
    );
  }

  // ── AttendanceLog <-> attendance_logs ──────────────────────────────────────

  static Map<String, dynamic> attendanceLogToRow(
    AttendanceLog l, {
    required String tenantId,
    required String branchId,
    String? deviceId,
  }) {
    return {
      'id': l.id,
      'tenant_id': tenantId,
      'branch_id': branchId,
      'staff_id': l.staffId,
      'service_date': l.serviceDate,
      'status': l.status,
      'previous_status': l.previousStatus,
      'recorded_at': l.recordedAt,
      'source': l.source,
      'note': l.note,
      'last_modified_by_device': deviceId,
    };
  }

  static AttendanceLog attendanceLogFromRow(Map<String, dynamic> r) {
    return AttendanceLog(
      id: r['id'] as String,
      businessId: (r['branch_id'] as String?) ?? '',
      staffId: r['staff_id'] as String,
      serviceDate: r['service_date'] as String,
      status: (r['status'] as String?) ?? 'in',
      previousStatus: r['previous_status'] as String?,
      recordedAt: (r['recorded_at'] as String?) ?? _nowIso(),
      source: (r['source'] as String?) ?? 'staff',
      note: r['note'] as String?,
    );
  }
}
