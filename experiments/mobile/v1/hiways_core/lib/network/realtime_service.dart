import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_client.dart';

enum RealtimeStatus { offline, connecting, online }

/// Real-time WebSocket service using ONLY single-use opaque tickets from
/// `POST /api/ws/ticket` so bearer JWTs NEVER appear in WebSocket URLs or logs.
class RealtimeService extends ChangeNotifier {
  RealtimeService({required this.api});

  final HiwaysApiClient api;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;

  bool _disposed = false;
  bool _shouldRun = false;
  int _attempt = 0;

  RealtimeStatus _status = RealtimeStatus.offline;
  int _tick = 0;
  final Map<int, Map<String, double>> _rideLocations = {};
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();

  RealtimeStatus get status => _status;
  int get tick => _tick;
  Map<int, Map<String, double>> get rideLocations => Map.unmodifiable(_rideLocations);
  Stream<Map<String, dynamic>> get events => _events.stream;

  void start() {
    _shouldRun = true;
    _connect();
  }

  void stop() {
    _shouldRun = false;
    _teardown();
    _setStatus(RealtimeStatus.offline);
  }

  void manualRefresh() {
    _tick++;
    notifyListeners();
  }

  Future<void> _connect() async {
    if (!_shouldRun || _disposed) return;
    _teardown();
    _setStatus(RealtimeStatus.connecting);

    try {
      // Security: request a 30-second single-use opaque ticket instead of placing JWT in URL.
      final res = await api.post('/api/ws/ticket');
      final ticket = (res is Map<String, dynamic>) ? res['ticket'] as String? : null;
      if (ticket == null || ticket.isEmpty) {
        _scheduleReconnect();
        return;
      }

      final wsBase = api.baseUrl.startsWith('https://')
          ? api.baseUrl.replaceFirst('https://', 'wss://')
          : api.baseUrl.replaceFirst('http://', 'ws://');
      final uri = Uri.parse('$wsBase/ws?ticket=${Uri.encodeQueryComponent(ticket)}');

      _channel = WebSocketChannel.connect(uri);
      await _channel!.ready;
      if (!_shouldRun || _disposed) {
        _teardown();
        return;
      }

      _attempt = 0;
      _setStatus(RealtimeStatus.online);

      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _channel?.sink.add('ping');
        } catch (_) {}
      });

      _sub = _channel!.stream.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String || raw == 'pong') return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type'] as String? ?? '';
      final data = decoded['data'];

      if (type == 'ride.location' && data is Map<String, dynamic>) {
        final rideId = (data['ride_id'] as num?)?.toInt();
        final lat = (data['lat'] as num?)?.toDouble();
        final lng = (data['lng'] as num?)?.toDouble();
        if (rideId != null && lat != null && lng != null) {
          _rideLocations[rideId] = {'lat': lat, 'lng': lng};
        }
      }

      _tick++;
      _events.add(decoded);
      notifyListeners();
    } catch (_) {
      // Ignore malformed payloads safely
    }
  }

  void _scheduleReconnect() {
    _teardown();
    if (!_shouldRun || _disposed) return;
    _setStatus(RealtimeStatus.offline);
    _attempt = (_attempt + 1).clamp(1, 6);
    final delaySec = (1 << _attempt).clamp(2, 30);
    _reconnectTimer = Timer(Duration(seconds: delaySec), _connect);
  }

  void _teardown() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void _setStatus(RealtimeStatus next) {
    if (_status == next) return;
    _status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _events.close();
    super.dispose();
  }
}
