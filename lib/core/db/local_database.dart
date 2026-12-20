import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/models.dart';
import 'app_database.dart';

/// Offline cross-platform persistence adapter backed by SharedPreferences
/// (Android SharedPreferences / Web localStorage), structured as schema v1.0
/// JSON tables. Zero WASM/FFI setup needed in Phase 1.
class LocalDatabase implements AppDatabase {
  LocalDatabase._(this._prefs);

  final SharedPreferences _prefs;

  static const _kSchemaVersion = 'kk_schema_version';
  static const _kBusiness = 'kk_businesses';
  static const _kOwners = 'kk_owners';
  static const _kStaff = 'kk_staff';
  static const _kServiceNodes = 'kk_service_nodes';
  static const _kServiceNodeImages = 'kk_service_node_images';
  static const _kPermissions = 'kk_staff_service_permissions';

  static Future<LocalDatabase> open() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSchemaVersion, '1.1.0');
    return LocalDatabase._(prefs);
  }

  List<Map<String, dynamic>> _readList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> rows) async {
    await _prefs.setString(key, jsonEncode(rows));
  }

  @override
  Future<Business?> getBusiness() async {
    final raw = _prefs.getString(_kBusiness);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    return Business.fromJson(Map<String, dynamic>.from(decoded));
  }

  @override
  Future<void> saveBusiness(Business business) async {
    await _prefs.setString(_kBusiness, jsonEncode(business.toJson()));
  }

  @override
  Future<List<Owner>> getOwners() async {
    final owners = _readList(_kOwners).map(Owner.fromJson).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return owners;
  }

  @override
  Future<void> saveOwner(Owner owner) async {
    final rows = _readList(_kOwners);
    final idx = rows.indexWhere((r) => r['id'] == owner.id);
    if (idx >= 0) {
      rows[idx] = owner.toJson();
    } else {
      rows.add(owner.toJson());
    }
    await _writeList(_kOwners, rows);
  }

  @override
  Future<List<Staff>> getStaff({bool includeInactive = false}) async {
    final list = _readList(_kStaff)
        .map(Staff.fromJson)
        .where((s) => includeInactive || s.isActive)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<void> saveStaff(Staff staff) async {
    final rows = _readList(_kStaff);
    final idx = rows.indexWhere((r) => r['id'] == staff.id);
    if (idx >= 0) {
      rows[idx] = staff.toJson();
    } else {
      rows.add(staff.toJson());
    }
    await _writeList(_kStaff, rows);
  }

  @override
  Future<List<ServiceNode>> getServiceNodes({
    bool includeInactive = false,
  }) async {
    final list = _readList(_kServiceNodes)
        .map(ServiceNode.fromJson)
        .where((n) => includeInactive || n.isActive)
        .toList()
      ..sort((a, b) {
        final order = a.sortOrder.compareTo(b.sortOrder);
        return order != 0
            ? order
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return list;
  }

  @override
  Future<void> saveServiceNode(ServiceNode node) async {
    await saveServiceNodes([node]);
  }

  @override
  Future<void> saveServiceNodes(List<ServiceNode> nodes) async {
    final rows = _readList(_kServiceNodes);
    for (final node in nodes) {
      final idx = rows.indexWhere((r) => r['id'] == node.id);
      if (idx >= 0) {
        rows[idx] = node.toJson();
      } else {
        rows.add(node.toJson());
      }
    }
    await _writeList(_kServiceNodes, rows);
  }

  @override
  Future<List<ServiceNodeImage>> getServiceNodeImages({
    String? serviceNodeId,
  }) async {
    final list = _readList(_kServiceNodeImages)
        .map(ServiceNodeImage.fromJson)
        .where((i) => serviceNodeId == null || i.serviceNodeId == serviceNodeId)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  @override
  Future<void> replaceServiceNodeImages(
    String serviceNodeId,
    List<ServiceNodeImage> images,
  ) async {
    final rows = _readList(_kServiceNodeImages)
      ..removeWhere((r) => r['service_node_id'] == serviceNodeId);
    for (final img in images) {
      rows.add(img.toJson());
    }
    await _writeList(_kServiceNodeImages, rows);
  }

  @override
  Future<void> removeImagesForNodes(Set<String> nodeIds) async {
    final rows = _readList(_kServiceNodeImages)
      ..removeWhere((r) => nodeIds.contains(r['service_node_id']));
    await _writeList(_kServiceNodeImages, rows);
  }

  @override
  Future<List<StaffServicePermission>> getPermissions({String? staffId}) async {
    final list = _readList(_kPermissions)
        .map(StaffServicePermission.fromJson)
        .where((p) => staffId == null || p.staffId == staffId)
        .toList();
    return list;
  }

  @override
  Future<void> replaceStaffPermissions(
    String staffId,
    List<StaffServicePermission> permissions,
  ) async {
    final rows = _readList(_kPermissions)
      ..removeWhere((r) => r['staff_id'] == staffId);
    for (final perm in permissions) {
      rows.add(perm.toJson());
    }
    await _writeList(_kPermissions, rows);
  }

  @override
  Future<void> removePermissionsForNodes(Set<String> nodeIds) async {
    final rows = _readList(_kPermissions)
      ..removeWhere((r) => nodeIds.contains(r['service_node_id']));
    await _writeList(_kPermissions, rows);
  }

  @override
  Future<void> clearAll() async {
    await _prefs.remove(_kBusiness);
    await _prefs.remove(_kOwners);
    await _prefs.remove(_kStaff);
    await _prefs.remove(_kServiceNodes);
    await _prefs.remove(_kServiceNodeImages);
    await _prefs.remove(_kPermissions);
  }
}
