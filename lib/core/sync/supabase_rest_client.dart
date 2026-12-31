import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Error raised by Supabase REST / Auth calls during sync or Cloud-Only mode.
class SyncException implements Exception {
  SyncException(
    this.message, {
    this.statusCode,
    this.isOffline = false,
  });

  final String message;
  final int? statusCode;
  final bool isOffline;

  @override
  String toString() => message;
}

/// Lightweight, cross-platform Supabase Auth + PostgREST client built strictly
/// on `package:http` (works on Android, Web, and VM unit tests with zero native
/// plugin overhead).
class SupabaseRestClient {
  SupabaseRestClient({
    required this.supabaseUrl,
    required this.anonKey,
    this.accessToken,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
  }) : _http = httpClient ?? http.Client();

  final String supabaseUrl;
  final String anonKey;
  final String? accessToken;
  final http.Client _http;
  final Duration timeout;

  String get _baseUrl {
    final trimmed = supabaseUrl.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Map<String, String> _headers({String? prefer}) {
    final bearer = (accessToken != null && accessToken!.trim().isNotEmpty)
        ? accessToken!.trim()
        : anonKey.trim();
    return {
      'apikey': anonKey.trim(),
      'Authorization': 'Bearer $bearer',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (prefer != null) 'Prefer': prefer,
    };
  }

  /// Signs in an existing Supabase Auth user and returns both access token
  /// and Auth user ID.
  Future<({String accessToken, String userId})> signInWithPasswordSession({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('$_baseUrl/auth/v1/token?grant_type=password');
    final response = await _send(() => _http.post(
          uri,
          headers: {
            'apikey': anonKey.trim(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
          }),
        ));
    final body = _decodeJsonMap(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        (body['error_description'] ?? body['msg'] ?? 'Sign-in failed.')
            .toString(),
        statusCode: response.statusCode,
      );
    }
    final token = body['access_token'] as String?;
    final userMap = body['user'];
    final userId = userMap is Map ? userMap['id']?.toString() : null;
    if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
      throw SyncException('Sign-in response was incomplete.');
    }
    return (accessToken: token, userId: userId);
  }

  /// Signs in an existing Supabase Auth user and returns the access token.
  Future<String> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final session = await signInWithPasswordSession(
      email: email,
      password: password,
    );
    return session.accessToken;
  }

  /// Checks whether the Supabase project REST gateway is reachable.
  Future<bool> checkHealth() async {
    final uri = Uri.parse('$_baseUrl/rest/v1/');
    try {
      final response = await _http
          .get(uri, headers: _headers())
          .timeout(timeout);
      // PostgREST returns 200 (OpenAPI) or 401 if anon access to schema is restricted;
      // either proves the project endpoint is online and responding.
      return response.statusCode >= 200 && response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  /// Invokes a Supabase Edge Function (e.g. `provision-tenant`) using the
  /// current bearer token.
  Future<Map<String, dynamic>> invokeFunction(
    String functionName, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$_baseUrl/functions/v1/$functionName');
    final response = await _send(() => _http.post(
          uri,
          headers: _headers(),
          body: jsonEncode(body ?? const {}),
        ));
    final map = _decodeJsonMap(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        (map['error'] ??
                map['message'] ??
                'Function $functionName failed (${response.statusCode})')
            .toString(),
        statusCode: response.statusCode,
      );
    }
    return map;
  }

  /// Calls a PostgreSQL RPC function (e.g. `is_superadmin`).
  Future<dynamic> callRpc(
    String functionName, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$_baseUrl/rest/v1/rpc/$functionName');
    final response = await _send(() => _http.post(
          uri,
          headers: _headers(),
          body: jsonEncode(body ?? const {}),
        ));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'RPC $functionName failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
    if (response.body.trim().isEmpty) return null;
    return jsonDecode(response.body);
  }

  /// Fetches the public, read-only menu & aggregate queue summary for a shop's
  /// QR kiosk route (`/k/<PREFIX>`). Never returns other customers' data.
  Future<Map<String, dynamic>> getPublicKioskMenu(String prefix) async {
    final res = await callRpc(
      'get_public_kiosk_menu',
      body: {'p_prefix': prefix.trim().toUpperCase()},
    );
    if (res is Map) return Map<String, dynamic>.from(res);
    throw SyncException('Unexpected kiosk menu response.');
  }

  /// Creates a single customer ticket via the public QR kiosk RPC and returns
  /// only that customer's own token receipt.
  Future<Map<String, dynamic>> createPublicKioskTicket({
    required String prefix,
    required String customerName,
    required String serviceNodeId,
    String? preferredStaffId,
  }) async {
    final res = await callRpc(
      'create_public_kiosk_ticket',
      body: {
        'p_prefix': prefix.trim().toUpperCase(),
        'p_customer_name': customerName.trim(),
        'p_service_node_id': serviceNodeId.trim(),
        if (preferredStaffId != null && preferredStaffId.trim().isNotEmpty)
          'p_preferred_staff_id': preferredStaffId.trim(),
      },
    );
    if (res is Map) return Map<String, dynamic>.from(res);
    throw SyncException('Unexpected ticket response.');
  }

  /// Queries rows from a public table (used by Superadmin console).
  Future<List<Map<String, dynamic>>> selectRows(
    String table, {
    Map<String, String>? filters,
    String? orderBy,
  }) async {
    final params = <String, String>{
      'select': '*',
      if (filters != null) ...filters,
      if (orderBy != null && orderBy.trim().isNotEmpty) 'order': orderBy.trim(),
    };
    final uri = Uri.parse('$_baseUrl/rest/v1/$table')
        .replace(queryParameters: params);
    final response = await _send(() => _http.get(uri, headers: _headers()));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'Query on $table failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// Inserts a single row and returns the created representation.
  Future<Map<String, dynamic>> insertRow(
    String table,
    Map<String, dynamic> row,
  ) async {
    final uri = Uri.parse('$_baseUrl/rest/v1/$table');
    final response = await _send(() => _http.post(
          uri,
          headers: _headers(prefer: 'return=representation'),
          body: jsonEncode(row),
        ));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'Insert into $table failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      return Map<String, dynamic>.from(decoded.first as Map);
    }
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return row;
  }

  /// Updates rows matching [match] (e.g. `{'id': 'eq.abc'}`).
  Future<void> patchRows(
    String table, {
    required Map<String, String> match,
    required Map<String, dynamic> values,
  }) async {
    final uri = Uri.parse('$_baseUrl/rest/v1/$table')
        .replace(queryParameters: match);
    final response = await _send(() => _http.patch(
          uri,
          headers: _headers(prefer: 'return=minimal'),
          body: jsonEncode(values),
        ));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'Update on $table failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
  }

  /// Upserts a batch of rows into a public table using PostgREST merge-duplicates.
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String? onConflict,
  }) async {
    if (rows.isEmpty) return;
    final query = onConflict == null || onConflict.isEmpty
        ? null
        : {'on_conflict': onConflict};
    final uri = Uri.parse('$_baseUrl/rest/v1/$table')
        .replace(queryParameters: query);

    final response = await _send(() => _http.post(
          uri,
          headers: _headers(
            prefer: 'resolution=merge-duplicates,return=minimal',
          ),
          body: jsonEncode(rows),
        ));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'Push to $table failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
  }

  /// Fetches rows from a public table scoped to `tenantId` and `branchId`.
  Future<List<Map<String, dynamic>>> fetchRows(
    String table, {
    required String tenantId,
    required String branchId,
    String branchColumn = 'branch_id',
    String? updatedSinceIso,
    String timestampColumn = 'updated_at',
  }) async {
    final params = <String, String>{
      'select': '*',
      'tenant_id': 'eq.$tenantId',
      branchColumn: 'eq.$branchId',
    };
    if (updatedSinceIso != null && updatedSinceIso.trim().isNotEmpty) {
      params[timestampColumn] = 'gt.${updatedSinceIso.trim()}';
    }
    final uri = Uri.parse('$_baseUrl/rest/v1/$table')
        .replace(queryParameters: params);

    final response = await _send(() => _http.get(uri, headers: _headers()));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        'Pull from $table failed (${response.statusCode}): ${_extractError(response.body)}',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException {
      throw SyncException('Supabase request timed out.', isOffline: true);
    } on http.ClientException catch (e) {
      throw SyncException(
        'Network error talking to Supabase: ${e.message}',
        isOffline: true,
      );
    } catch (e) {
      if (e is SyncException) rethrow;
      throw SyncException('Unable to reach Supabase: $e', isOffline: true);
    }
  }

  Map<String, dynamic> _decodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  String _extractError(String body) {
    final map = _decodeJsonMap(body);
    final msg = map['message'] ?? map['error'] ?? map['hint'];
    if (msg != null && msg.toString().isNotEmpty) return msg.toString();
    return body.length > 180 ? '${body.substring(0, 180)}...' : body;
  }

  void dispose() {
    _http.close();
  }
}
