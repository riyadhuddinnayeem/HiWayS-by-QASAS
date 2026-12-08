import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_client.dart';

/// All 18 HiWayS server push WebSocket event names.
abstract final class HiwaysWsEvent {
  static const String requestNew = 'request.new';
  static const String bidCountered = 'bid.countered';
  static const String bidRejected = 'bid.rejected';
  static const String bidWithdrawn = 'bid.withdrawn';
  static const String requestCancelled = 'request.cancelled';
  static const String quorumReached = 'quorum.reached';
  static const String bookingConfirmed = 'booking.confirmed';
  static const String bookingPickedup = 'booking.pickedup';
  static const String rideStarted = 'ride.started';
  static const String rideLocation = 'ride.location';
  static const String rideRouteUpdated = 'ride.route_updated';
  static const String bookingReminder = 'booking.reminder';
  static const String bookingCompleted = 'booking.completed';
  static const String walletCredited = 'wallet.credited';
  static const String bookingCancelled = 'booking.cancelled';
  static const String chatMessage = 'chat.message';
  static const String rentalAssigned = 'rental.assigned';
  static const String sosAlert = 'sos.alert';
  static const String ratingReceived = 'rating.received';
}

class RealtimeEvent {
  const RealtimeEvent({
    required this.type,
    required this.payload,
    required this.receivedAt,
  });

  final String type;
  final Map<String, dynamic> payload;
  final DateTime receivedAt;
}

typedef WsChannelFactory = WebSocketChannel Function(Uri uri);

/// Builds the WebSocket URI using ONLY a single-use opaque ticket (never a JWT).
Uri buildTicketWebSocketUri(String apiBaseUrl, String ticket) {
  final httpUri = Uri.parse(apiBaseUrl);
  final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
  return Uri(
    scheme: wsScheme,
    host: httpUri.host,
    port: httpUri.hasPort ? httpUri.port : null,
    path: '/ws',
    queryParameters: <String, String>{'ticket': ticket},
  );
}

/// Manages single-use ticket WebSocket lifecycle, heartbeat, exponential backoff, and REST resync.
class RealtimeService extends ChangeNotifier {
  RealtimeService({
    required this.api,
    WsChannelFactory? channelFactory,
  }) : _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final ApiClient api;
  final WsChannelFactory _channelFactory;

  final StreamController<RealtimeEvent> _events =
      StreamController<RealtimeEvent>.broadcast();

  Stream<RealtimeEvent> get events => _events.stream;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;

  bool _connected = false;
  bool _shouldRun = false;
  bool _hasConnectedOnce = false;
  int _attempt = 0;

  bool get isConnected => _connected;

  /// Registered REST resync callbacks invoked automatically after reconnect.
  final Set<Future<void> Function()> _resyncListeners = {};

  void addResyncListener(Future<void> Function() listener) {
    _resyncListeners.add(listener);
  }

  void removeResyncListener(Future<void> Function() listener) {
    _resyncListeners.remove(listener);
  }

  Future<void> connect() async {
    _shouldRun = true;
    _reconnectTimer?.cancel();
    await _openSocket();
  }

  Future<void> disconnect() async {
    _shouldRun = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    if (_connected) {
      _connected = false;
      notifyListeners();
    }
  }

  Future<void> _openSocket() async {
    if (!_shouldRun) return;
    _heartbeatTimer?.cancel();
    await _sub?.cancel();
    try {
      await _channel?.sink.close();
    } catch (_) {}

    try {
      // SECURITY INVARIANT: Always mint a fresh 30s single-use opaque ticket.
      final ticket = await api.issueWsTicket();
      if (!_shouldRun) return;

      final uri = buildTicketWebSocketUri(api.baseUrl, ticket);
      final channel = _channelFactory(uri);
      _channel = channel;

      final wasReconnect = _hasConnectedOnce;
      _hasConnectedOnce = true;
      _attempt = 0;
      _connected = true;
      notifyListeners();

      _startHeartbeat();

      _sub = channel.stream.listen(
        _onRawMessage,
        onDone: _handleDrop,
        onError: (_) => _handleDrop(),
        cancelOnError: true,
      );

      if (wasReconnect) {
        for (final cb in List.of(_resyncListeners)) {
          unawaited(cb());
        }
      }
    } catch (_) {
      _handleDrop();
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      try {
        _channel?.sink.add(jsonEncode(const {'type': 'ping'}));
      } catch (_) {
        _handleDrop();
      }
    });
  }

  void _onRawMessage(dynamic raw) {
    if (raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final map = Map<String, dynamic>.from(decoded);
      final type = (map['event'] ?? map['type'] ?? '').toString();
      if (type.isEmpty || type == 'pong') return;
      if (type == 'ping') {
        _channel?.sink.add(jsonEncode(const {'type': 'pong'}));
        return;
      }
      final payload = map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : map;
      _events.add(
        RealtimeEvent(
          type: type,
          payload: payload,
          receivedAt: DateTime.now(),
        ),
      );
    } catch (_) {
      // Ignore malformed frames cleanly.
    }
  }

  void _handleDrop() {
    _heartbeatTimer?.cancel();
    if (_connected) {
      _connected = false;
      notifyListeners();
    }
    if (!_shouldRun) return;

    _reconnectTimer?.cancel();
    final delaySec = math.min(30, math.pow(2, _attempt).toInt());
    _attempt = math.min(_attempt + 1, 6);
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      unawaited(_openSocket());
    });
  }

  @override
  void dispose() {
    _shouldRun = false;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _events.close();
    super.dispose();
  }
}
