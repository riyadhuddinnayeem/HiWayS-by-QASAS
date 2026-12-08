import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  _FakeWebSocketChannel(this._incoming, this._outgoing);

  final StreamController<dynamic> _incoming;
  final StreamController<dynamic> _outgoing;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _FakeWebSocketSink(_outgoing);

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => Future<void>.value();
}

class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this._controller);
  final StreamController<dynamic> _controller;

  @override
  void add(dynamic data) => _controller.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _controller.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) =>
      _controller.addStream(stream);

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) =>
      _controller.close();

  @override
  Future<dynamic> get done => _controller.done;
}

void main() {
  group('Formatting, Geo & i18n', () {
    test('HiwaysFormat formats BDT currency and rounds to 5 BDT steps', () {
      expect(HiwaysFormat.bdt(1450), '৳1,450');
      expect(HiwaysFormat.bdt(-1500), '-৳1,500');
      expect(HiwaysFormat.roundTo5(1452), 1450);
      expect(HiwaysFormat.roundTo5(1453), 1455);
      expect(HiwaysFormat.bdt(1453, round5: true), '৳1,455');
    });

    test('BdGeo validates Bangladesh bounds and detects toll crossings', () {
      expect(BdGeo.isInsideBangladesh(23.8103, 90.4125), isTrue);
      expect(BdGeo.isInsideBangladesh(51.5072, -0.1276), isFalse);

      const dhaka = LatLng(23.7104, 90.4342);
      const bhanga = LatLng(23.3854, 89.9852);
      final tolls = BdGeo.detectTollCrossings(dhaka, bhanga);
      expect(tolls, contains('Padma Bridge'));
      expect(BdGeo.vehicleClasses.length, 6);
    });

    test('AppI18n switches between English and Bangla instantly', () async {
      final i18n = AppI18n();
      expect(i18n.isBn, isFalse);
      expect(i18n.t('tab.book'), 'Book');

      await i18n.setLang('bn');
      expect(i18n.isBn, isTrue);
      expect(i18n.t('tab.book'), 'বুক');
    });
  });

  group('Security, Token Rotation & Release HTTPS Guard', () {
    test('resolveDefaultApiBaseUrl rejects cleartext HTTP in release mode', () {
      expect(
        () => resolveDefaultApiBaseUrl(
          overrideUrl: 'http://api.hiways.example.com',
          releaseMode: true,
        ),
        throwsStateError,
      );
      expect(
        resolveDefaultApiBaseUrl(
          overrideUrl: 'https://api.hiways.example.com/',
          releaseMode: true,
        ),
        'https://api.hiways.example.com',
      );
    });

    test('ApiClient performs single-flight JWT refresh rotation on concurrent 401s',
        () async {
      final store = InMemoryTokenStore();
      await store.write(
        const AuthTokens(accessToken: 'expired_jwt', refreshToken: 'rt_1'),
      );

      var refreshCalls = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return http.Response(
            jsonEncode({
              'access_token': 'fresh_jwt',
              'refresh_token': 'rt_2',
              'user': {
                'id': 1,
                'full_name': 'Nayeem',
                'username': 'nayeem',
                'is_rider': true,
                'is_driver': false,
                'is_admin': false,
                'permissions': <String>[],
                'is_active': true,
                'created_at': '2026-01-01T00:00:00Z',
              },
            }),
            200,
          );
        }
        if (req.headers['Authorization'] == 'Bearer fresh_jwt') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response(jsonEncode({'detail': 'Expired'}), 401);
      });

      final api = ApiClient(
        tokenStore: store,
        baseUrl: 'https://api.hiways.test',
        httpClient: client,
      );

      final results = await Future.wait([
        api.getMap('/api/wallet/rider'),
        api.getMap('/api/wallet/rider'),
      ]);

      expect(refreshCalls, 1);
      expect(results[0]['ok'], isTrue);
      expect(results[1]['ok'], isTrue);
      final saved = await store.read();
      expect(saved?.accessToken, 'fresh_jwt');
      expect(saved?.refreshToken, 'rt_2');
    });
  });

  group('WebSocket Ticket Invariant & Offline GPS Queue', () {
    test('RealtimeService authenticates via single-use /api/ws/ticket (never JWT)',
        () async {
      final store = InMemoryTokenStore();
      await store.write(const AuthTokens(accessToken: 'secret_jwt_value'));

      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/ws/ticket') {
          return http.Response(
            jsonEncode({'ticket': 'opaque_ticket_xyz', 'expires_in': 30}),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = ApiClient(
        tokenStore: store,
        baseUrl: 'https://api.hiways.test',
        httpClient: mockHttp,
      );

      Uri? connectedUri;
      final incoming = StreamController<dynamic>.broadcast();
      final outgoing = StreamController<dynamic>.broadcast();
      final ws = RealtimeService(
        api: api,
        channelFactory: (uri) {
          connectedUri = uri;
          return _FakeWebSocketChannel(incoming, outgoing);
        },
      );

      final eventFuture = ws.events.first;
      await ws.connect();

      expect(connectedUri?.scheme, 'wss');
      expect(connectedUri?.path, '/ws');
      expect(connectedUri?.queryParameters['ticket'], 'opaque_ticket_xyz');
      expect(connectedUri.toString(), isNot(contains('secret_jwt_value')));

      incoming.add(
        jsonEncode({
          'event': HiwaysWsEvent.rideLocation,
          'data': {'lat': 23.45, 'lng': 90.26},
        }),
      );
      final received = await eventFuture;
      expect(received.type, HiwaysWsEvent.rideLocation);
      expect(received.payload['lat'], 23.45);

      await ws.disconnect();
      await incoming.close();
      await outgoing.close();
    });

    test('GpsPingQueue buffers offline pings and flushes in exact FIFO order',
        () async {
      final queue = GpsPingQueue(store: MemoryOfflineQueueStore());
      await queue.enqueuePing(rideId: 7, lat: 23.70, lng: 90.40);
      await queue.enqueuePing(rideId: 7, lat: 23.60, lng: 90.35);
      await queue.enqueuePing(rideId: 7, lat: 23.50, lng: 90.30);
      expect(queue.pendingCount, 3);

      final delivered = <double>[];
      // Simulate flaky signal: 1st succeeds, 2nd fails -> 2 remain in order.
      final firstFlush = await queue.flushPings((rideId, lat, lng) async {
        if (delivered.length == 1) throw Exception('dead zone');
        delivered.add(lat);
      });
      expect(firstFlush, 1);
      expect(queue.pendingCount, 2);

      // Signal returns -> remaining 2 flush in chronological order.
      final secondFlush = await queue.flushPings((rideId, lat, lng) async {
        delivered.add(lat);
      });
      expect(secondFlush, 2);
      expect(queue.pendingCount, 0);
      expect(delivered, [23.70, 23.60, 23.50]);
    });
  });

  group('Role Isolation & Digital Receipt Rendering', () {
    test('AuthController enforces strict Rider vs Driver role isolation',
        () async {
      final store = InMemoryTokenStore();
      final i18n = AppI18n();
      final mockHttp = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'access_token': 'tok',
            'refresh_token': 'rt',
            'user': {
              'id': 9,
              'full_name': 'Karim Driver',
              'username': 'karim_drv',
              'is_rider': false,
              'is_driver': true,
              'is_admin': false,
              'permissions': <String>[],
              'is_active': true,
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
          200,
        );
      });

      final api = ApiClient(
        tokenStore: store,
        baseUrl: 'https://api.hiways.test',
        httpClient: mockHttp,
      );
      final ws = RealtimeService(api: api);
      final riderAuth = AuthController(
        requiredRole: AppRole.rider,
        api: api,
        tokenStore: store,
        realtime: ws,
        i18n: i18n,
      );

      await expectLater(
        () => riderAuth.login(identifier: 'karim_drv', password: 'secret'),
        throwsA(isA<ApiException>()),
      );
      expect(riderAuth.isAuthenticated, isFalse);
      expect(await store.read(), isNull);
    });

    testWidgets('DigitalReceiptContent renders HiWayS-WWS savings & guarantees',
        (tester) async {
      final i18n = AppI18n();
      await tester.pumpWidget(
        MaterialApp(
          theme: HiwaysTheme.light(),
          home: Scaffold(
            body: DigitalReceiptContent(
              i18n: i18n,
              driverView: true,
              receipt: const {
                'receipt_number': 'HWS-000042',
                'booking_id': 42,
                'status': 'completed',
                'category': 'sedan',
                'seats': 1,
                'contracted_km': 245.0,
                'agreed_fare': 4500,
                'final_fare': 2700,
                'rider_wallet_credit': 1800,
                'platform_commission': 270,
                'driver_net': 2430,
                'payment_method': 'online',
              },
            ),
          ),
        ),
      );

      expect(find.text('HWS-000042'), findsOneWidget);
      expect(find.text('৳2,700'), findsWidgets);
      expect(find.textContaining('Win-Win Shared Savings: ৳1,800'),
          findsOneWidget);
      expect(find.textContaining('Passenger Cap Guarantee'), findsOneWidget);
      expect(find.textContaining('Detour Immunity'), findsOneWidget);
      expect(find.text('৳2,430'), findsOneWidget);
    });
  });
}
