import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// Represents a row change pushed by Supabase Realtime (`postgres_changes`).
class RealtimeChangeEvent {
  const RealtimeChangeEvent({
    required this.table,
    required this.eventType,
    this.record,
    this.oldRecord,
  });

  final String table;
  /// `INSERT`, `UPDATE`, or `DELETE`.
  final String eventType;
  final Map<String, dynamic>? record;
  final Map<String, dynamic>? oldRecord;
}

typedef RealtimeChannelFactory = WebSocketChannel Function(Uri uri);

/// Lightweight Supabase Realtime Phoenix v1.0.0 WebSocket listener for
/// multi-device Kiosk / Owner / Staff live updates scoped to a single branch.
class SupabaseRealtimeListener {
  SupabaseRealtimeListener({
    required this.supabaseUrl,
    required this.anonKey,
    required this.branchId,
    this.accessToken,
    this.tables = defaultTables,
    required this.onChange,
    this.onConnectionChanged,
    RealtimeChannelFactory? channelFactory,
    this.heartbeatInterval = const Duration(seconds: 25),
    this.reconnectDelay = const Duration(seconds: 5),
  }) : _channelFactory = channelFactory ?? WebSocketChannel.connect;

  static const List<String> defaultTables = [
    'branches',
    'owners',
    'staff',
    'service_nodes',
    'service_node_images',
    'staff_service_permissions',
    'daily_counters',
    'queue_customers',
    'attendance_logs',
  ];

  final String supabaseUrl;
  final String anonKey;
  final String branchId;
  final String? accessToken;
  final List<String> tables;
  final void Function(RealtimeChangeEvent event) onChange;
  final void Function(bool connected)? onConnectionChanged;
  final RealtimeChannelFactory _channelFactory;
  final Duration heartbeatInterval;
  final Duration reconnectDelay;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  int _ref = 1;
  bool _disposed = false;
  bool _connected = false;

  bool get isConnected => _connected;

  String get _topic => 'realtime:public:kiosk_$branchId';

  Uri buildWebSocketUri() {
    final trimmed = supabaseUrl.trim();
    final httpUri = Uri.parse(trimmed);
    final scheme = httpUri.scheme == 'http' ? 'ws' : 'wss';
    return Uri(
      scheme: scheme,
      host: httpUri.host,
      port: httpUri.hasPort ? httpUri.port : null,
      path: '/realtime/v1/websocket',
      queryParameters: {
        'apikey': anonKey.trim(),
        'vsn': '1.0.0',
      },
    );
  }

  /// Starts the WebSocket connection and joins the branch `postgres_changes` topic.
  Future<void> start() async {
    if (_disposed) return;
    _cancelReconnect();
    await _closeSocket();

    try {
      final channel = _channelFactory(buildWebSocketUri());
      _channel = channel;

      // Guard async handshake failures (e.g. offline, bad key, or test env)
      // so WebSocketChannel.ready never surfaces as an unhandled error.
      unawaited(
        channel.ready.catchError((_) {
          _handleDisconnect();
        }),
      );

      _subscription = channel.stream.listen(
        _handleMessage,
        onError: (_) => _handleDisconnect(),
        onDone: _handleDisconnect,
        cancelOnError: false,
      );

      final joinPayload = <String, dynamic>{
        'config': {
          'broadcast': {'ack': false, 'self': false},
          'presence': {'key': ''},
          'postgres_changes': [
            for (final table in tables)
              {
                'event': '*',
                'schema': 'public',
                'table': table,
                'filter': table == 'branches'
                    ? 'id=eq.$branchId'
                    : 'branch_id=eq.$branchId',
              },
          ],
        },
        if (accessToken != null && accessToken!.trim().isNotEmpty)
          'access_token': accessToken!.trim(),
      };

      _sendJson({
        'topic': _topic,
        'event': 'phx_join',
        'payload': joinPayload,
        'ref': '${_ref++}',
      });

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) {
        _sendJson({
          'topic': 'phoenix',
          'event': 'heartbeat',
          'payload': <String, dynamic>{},
          'ref': '${_ref++}',
        });
      });
    } catch (_) {
      _handleDisconnect();
    }
  }

  void _handleMessage(dynamic raw) {
    if (_disposed || raw is! String) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      msg = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }

    final event = msg['event'] as String?;
    final topic = msg['topic'] as String?;
    final payload = msg['payload'] is Map
        ? Map<String, dynamic>.from(msg['payload'] as Map)
        : const <String, dynamic>{};

    if (event == 'phx_reply' && topic == _topic) {
      final status = payload['status'] as String?;
      _setConnected(status == 'ok');
      return;
    }

    if (event == 'postgres_changes') {
      final data = payload['data'] is Map
          ? Map<String, dynamic>.from(payload['data'] as Map)
          : payload;
      final table = data['table'] as String?;
      final eventType = (data['type'] ?? data['eventType'] ?? '').toString();
      if (table == null || table.isEmpty) return;
      onChange(
        RealtimeChangeEvent(
          table: table,
          eventType: eventType.toUpperCase(),
          record: data['record'] is Map
              ? Map<String, dynamic>.from(data['record'] as Map)
              : null,
          oldRecord: data['old_record'] is Map
              ? Map<String, dynamic>.from(data['old_record'] as Map)
              : null,
        ),
      );
    }
  }

  void _sendJson(Map<String, dynamic> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } catch (_) {
      _handleDisconnect();
    }
  }

  void _setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    onConnectionChanged?.call(value);
  }

  void _handleDisconnect() {
    _setConnected(false);
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    if (_disposed) return;
    if (_reconnectTimer?.isActive ?? false) return;
    _reconnectTimer = Timer(reconnectDelay, () {
      if (!_disposed) {
        unawaited(start());
      }
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  Future<void> _closeSocket() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _setConnected(false);
  }

  Future<void> stop() async {
    _cancelReconnect();
    await _closeSocket();
  }

  Future<void> dispose() async {
    _disposed = true;
    await stop();
  }
}
