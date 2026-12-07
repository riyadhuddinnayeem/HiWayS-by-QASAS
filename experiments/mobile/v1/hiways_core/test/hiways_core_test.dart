import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('formatBdt formats positive, negative, and null values cleanly', () {
    expect(formatBdt(1500), '৳1,500');
    expect(formatBdt(-1500), '-৳1,500');
    expect(formatBdt(null), '৳0');
  });

  test('HiwaysI18n switches cleanly between English and Bangla', () {
    final i18n = HiwaysI18n();
    expect(i18n.t('book'), 'Book');
    i18n.toggle();
    expect(i18n.isBn, true);
    expect(i18n.t('book'), 'বুক করুন');
  });

  test('AuthController enforces strict Rider vs Driver role isolation', () async {
    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/auth/login') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-1',
            'refresh_token': 'ref-1',
            'user': {
              'id': 5,
              'full_name': 'Demo Driver',
              'is_rider': false,
              'is_driver': true,
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    final store = MemoryTokenStore();
    final api = HiwaysApiClient(
      tokenStore: store,
      baseUrl: 'http://127.0.0.1:8001',
      httpClient: mockClient,
    );
    final rt = RealtimeService(api: api);
    final i18n = HiwaysI18n();

    // Driver account trying to log into Rider app MUST be rejected with 403!
    final riderAuth = AuthController(
      requiredRole: AppRole.rider,
      tokenStore: store,
      api: api,
      realtime: rt,
      i18n: i18n,
    );
    await expectLater(
      () => riderAuth.loginWithPassword('driver@gmail.com', 'HiWayS'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
    );
    expect(await store.readAccessToken(), isNull);
    expect(riderAuth.isAuthenticated, false);

    rt.dispose();
    api.dispose();
  });

  test('OfflineGpsQueue persists pings when offline and flushes in order on reconnect', () async {
    final tmpDir = await Directory.systemTemp.createTemp('hiways_gps_test_');
    final file = File('${tmpDir.path}/q.json');
    bool online = false;
    final received = <Map<String, dynamic>>[];

    final mockClient = MockClient((req) async {
      if (!online) throw const SocketException('Offline');
      received.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response('{"ok": true}', 200);
    });

    final api = HiwaysApiClient(
      tokenStore: MemoryTokenStore(),
      baseUrl: 'http://127.0.0.1:8001',
      httpClient: mockClient,
    );
    final q = OfflineGpsQueue(storageFile: file);

    expect(await q.sendOrQueue(api, rideId: 1, lat: 23.7, lng: 90.4), false);
    expect(await q.sendOrQueue(api, rideId: 1, lat: 23.8, lng: 90.5), false);
    expect(q.pendingCount, 2);

    online = true;
    final flushed = await q.flush(api);
    expect(flushed, 2);
    expect(q.pendingCount, 0);
    expect(received.length, 2);
    expect(received.first['lat'], 23.7);
    expect(received.last['lat'], 23.8);

    api.dispose();
    await tmpDir.delete(recursive: true);
  });
}
