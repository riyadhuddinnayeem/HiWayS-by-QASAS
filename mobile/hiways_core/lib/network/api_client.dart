import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:http/http.dart' as http;

import '../security/secure_token_store.dart';

/// Typed REST API error surfacing FastAPI `detail` messages and HTTP status codes.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.code,
    this.rawBody,
  });

  final int statusCode;
  final String message;
  final String? code;
  final Object? rawBody;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isVerificationRequired =>
      statusCode == 403 &&
      (code == 'VERIFICATION_REQUIRED' ||
          message.toLowerCase().contains('verif'));
  bool get isOffline => statusCode == 0;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Resolves the HiWayS FastAPI backend URL with strict release HTTPS enforcement.
/// Defaults to the live VPS endpoint (`https://hiways.qasas.cloud`) so direct
/// Xcode / Android Studio runs on personal devices work without extra flags.
String resolveDefaultApiBaseUrl({String? overrideUrl, bool? releaseMode}) {
  const defined = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://hiways.qasas.cloud',
  );
  final isRelease = releaseMode ?? kReleaseMode;
  final candidate = (overrideUrl != null && overrideUrl.trim().isNotEmpty)
      ? overrideUrl.trim()
      : (defined.isNotEmpty
          ? defined.trim()
          : _platformLocalBaseUrl());

  final normalized = candidate.endsWith('/')
      ? candidate.substring(0, candidate.length - 1)
      : candidate;

  if (isRelease && !normalized.startsWith('https://')) {
    throw StateError(
      'Release builds require an HTTPS API_BASE_URL (got: $normalized).',
    );
  }
  return normalized;
}

String _platformLocalBaseUrl() {
  if (kIsWeb) return 'http://127.0.0.1:8001';
  try {
    if (Platform.isAndroid) return 'http://10.0.2.2:8001';
  } catch (_) {}
  return 'http://127.0.0.1:8001';
}

/// Core REST client synced 100% with HiWayS FastAPI v1 backend.
///
/// Features:
/// - Single-flight silent JWT refresh-token rotation on `401`
/// - Isolate JSON decoding for payloads > 8 KB (protects 120 Hz UI thread)
/// - Idempotency key generation for payments and wallet mutations
/// - Strict release HTTPS guard
class ApiClient {
  ApiClient({
    required this.tokenStore,
    String? baseUrl,
    http.Client? httpClient,
    this.onSessionExpired,
    bool? releaseMode,
  })  : baseUrl = resolveDefaultApiBaseUrl(
          overrideUrl: baseUrl,
          releaseMode: releaseMode,
        ),
        _http = httpClient ?? http.Client();

  final String baseUrl;
  final TokenStorage tokenStore;
  final http.Client _http;
  final Future<void> Function()? onSessionExpired;

  Future<bool>? _refreshInFlight;
  static final math.Random _rng = math.Random.secure();

  /// Generates a cryptographically strong idempotency key for mutations.
  String newIdempotencyKey([String prefix = 'hws']) {
    final bytes = List<int>.generate(12, (_) => _rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${prefix}_${DateTime.now().millisecondsSinceEpoch}_$hex';
  }

  /// Decodes JSON off the UI isolate when payload exceeds 8 KB.
  Future<dynamic> _decodeJson(String body) async {
    if (body.trim().isEmpty) return null;
    if (body.length > 8192) {
      return Isolate.run(() => jsonDecode(body));
    }
    return jsonDecode(body);
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final raw = Uri.parse('$baseUrl$cleanPath');
    if (query == null || query.isEmpty) return raw;
    final filtered = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.toString().isNotEmpty) {
        filtered[key] = value.toString();
      }
    });
    return raw.replace(queryParameters: filtered);
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    bool auth = true,
    String? idempotencyKey,
    bool retryOn401 = true,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (idempotencyKey != null) 'X-Idempotency-Key': idempotencyKey,
    };

    if (auth) {
      final tokens = await tokenStore.read();
      if (tokens != null && tokens.accessToken.isNotEmpty) {
        headers['Authorization'] = 'Bearer ${tokens.accessToken}';
      }
    }

    final uri = _uri(path, query);
    final encoded = body == null ? null : jsonEncode(body);

    http.Response response;
    try {
      response = await _sendRaw(method, uri, headers, encoded).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message: 'Connection timed out. Check your highway cellular signal.',
      );
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Network unavailable. Check your connection and retry.',
        rawBody: e.toString(),
      );
    }

    if (response.statusCode == 401 && auth && retryOn401) {
      final refreshed = await _refreshTokensSingleFlight();
      if (refreshed) {
        return request(
          method,
          path,
          query: query,
          body: body,
          auth: auth,
          idempotencyKey: idempotencyKey,
          retryOn401: false,
          timeout: timeout,
        );
      }
    }

    final decoded = await _tryDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    throw _parseError(response.statusCode, decoded, response.body);
  }

  Future<http.Response> _sendRaw(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? encoded,
  ) {
    switch (method.toUpperCase()) {
      case 'GET':
        return _http.get(uri, headers: headers);
      case 'POST':
        return _http.post(uri, headers: headers, body: encoded);
      case 'PUT':
        return _http.put(uri, headers: headers, body: encoded);
      case 'PATCH':
        return _http.patch(uri, headers: headers, body: encoded);
      case 'DELETE':
        return _http.delete(uri, headers: headers, body: encoded);
      default:
        throw UnsupportedError('HTTP method $method not supported');
    }
  }

  Future<dynamic> _tryDecode(String body) async {
    if (body.trim().isEmpty) return null;
    try {
      return await _decodeJson(body);
    } catch (_) {
      return body;
    }
  }

  ApiException _parseError(int statusCode, dynamic decoded, String raw) {
    String message = 'Request failed ($statusCode)';
    String? code;

    if (decoded is Map<String, dynamic>) {
      final detail = decoded['detail'];
      if (detail is String && detail.isNotEmpty) {
        message = detail;
      } else if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] != null) {
          message = first['msg'].toString();
        }
      } else if (detail is Map) {
        if (detail['message'] != null) message = detail['message'].toString();
        if (detail['code'] != null) code = detail['code'].toString();
      }
      if (decoded['code'] != null) {
        code = decoded['code'].toString();
      }
    } else if (decoded is String && decoded.trim().isNotEmpty) {
      message = decoded.trim();
    }

    return ApiException(
      statusCode: statusCode,
      message: message,
      code: code,
      rawBody: raw,
    );
  }

  /// Single-flight JWT refresh rotation so concurrent 401s share one refresh call.
  Future<bool> _refreshTokensSingleFlight() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final completer = Completer<bool>();
    _refreshInFlight = completer.future;

    () async {
      try {
        final current = await tokenStore.read();
        final refresh = current?.refreshToken;
        if (refresh == null || refresh.isEmpty) {
          await tokenStore.clear();
          await onSessionExpired?.call();
          completer.complete(false);
          return;
        }

        final uri = _uri('/api/auth/refresh');
        final res = await _http
            .post(
              uri,
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
              body: jsonEncode(<String, dynamic>{'refresh_token': refresh}),
            )
            .timeout(const Duration(seconds: 15));

        if (res.statusCode >= 200 && res.statusCode < 300) {
          final map = jsonDecode(res.body) as Map<String, dynamic>;
          final newAccess = map['access_token']?.toString();
          final newRefresh = map['refresh_token']?.toString() ?? refresh;
          if (newAccess != null && newAccess.isNotEmpty) {
            await tokenStore.write(
              AuthTokens(accessToken: newAccess, refreshToken: newRefresh),
            );
            completer.complete(true);
            return;
          }
        }

        await tokenStore.clear();
        await onSessionExpired?.call();
        completer.complete(false);
      } catch (_) {
        completer.complete(false);
      } finally {
        _refreshInFlight = null;
      }
    }();

    return completer.future;
  }

  Future<Map<String, dynamic>> getMap(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) async {
    final data = await request('GET', path, query: query, auth: auth);
    if (data is Map<String, dynamic>) return data;
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getList(
    String path, {
    Map<String, dynamic>? query,
    bool auth = true,
  }) async {
    final data = await request('GET', path, query: query, auth: auth);
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const <Map<String, dynamic>>[];
  }

  // -------------------------------------------------------------------------
  // Auth & Profile
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>> sendOtp({
    required String phone,
    String purpose = 'login',
  }) async {
    final data = await request(
      'POST',
      '/api/auth/otp/send',
      auth: false,
      body: {'phone': phone, 'purpose': purpose},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String code,
    String purpose = 'login',
    String? fullName,
    List<String>? roles,
  }) async {
    final data = await request(
      'POST',
      '/api/auth/otp/verify',
      auth: false,
      body: {
        'phone': phone,
        'code': code,
        'purpose': purpose,
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
        if (roles != null) 'roles': roles,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final data = await request(
      'POST',
      '/api/auth/login',
      auth: false,
      body: {'identifier': identifier.trim(), 'password': password},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String username,
    required String email,
    String? phone,
    required String password,
    required List<String> roles,
  }) async {
    final data = await request(
      'POST',
      '/api/auth/register',
      auth: false,
      body: {
        'full_name': fullName.trim(),
        'username': username.trim().toLowerCase(),
        'email': email.trim().toLowerCase(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'roles': roles,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> forgotPassword(String phone) async {
    final data = await request(
      'POST',
      '/api/auth/forgot-password',
      auth: false,
      body: {'phone': phone.trim()},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> resetPassword({
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    await request(
      'POST',
      '/api/auth/reset-password',
      auth: false,
      body: {
        'phone': phone.trim(),
        'code': code.trim(),
        'new_password': newPassword,
      },
    );
  }

  Future<void> logout(String? refreshToken) async {
    if (refreshToken == null || refreshToken.isEmpty) return;
    try {
      await request(
        'POST',
        '/api/auth/logout',
        auth: false,
        body: {'refresh_token': refreshToken},
      );
    } catch (_) {
      // Best-effort revocation; local tokens are always cleared.
    }
  }

  Future<Map<String, dynamic>> getMe() => getMap('/api/auth/me');

  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> patch) async {
    final data = await request('PATCH', '/api/auth/me', body: patch);
    return Map<String, dynamic>.from(data as Map);
  }

  // -------------------------------------------------------------------------
  // WebSocket Ticket (Single-Use Opaque Ticket)
  // -------------------------------------------------------------------------
  Future<String> issueWsTicket() async {
    final data = await request('POST', '/api/ws/ticket');
    final ticket = (data as Map)['ticket']?.toString();
    if (ticket == null || ticket.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        message: 'Failed to mint WebSocket ticket',
      );
    }
    return ticket;
  }

  // -------------------------------------------------------------------------
  // Places, Routing & Dynamic Pricing
  // -------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> searchPlaces(String query) =>
      getList('/api/places/search', query: {'q': query});

  Future<Map<String, dynamic>?> reversePlace(double lat, double lng) async {
    final data = await request(
      'GET',
      '/api/places/reverse',
      query: {'lat': lat, 'lng': lng},
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<List<Map<String, dynamic>>> listSavedPlaces() =>
      getList('/api/places/saved');

  Future<Map<String, dynamic>> createSavedPlace({
    required String label,
    required String name,
    required double lat,
    required double lng,
  }) async {
    final data = await request(
      'POST',
      '/api/places/saved',
      body: {'label': label, 'name': name, 'lat': lat, 'lng': lng},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> deleteSavedPlace(int id) async {
    await request('DELETE', '/api/places/saved/$id');
  }

  Future<Map<String, dynamic>> dynamicFareEstimate({
    required String category,
    required Map<String, dynamic> pickup,
    required Map<String, dynamic> dropoff,
    String tripMode = 'shared',
    String? pickupTimeIso,
  }) async {
    final data = await request(
      'POST',
      '/api/fare/dynamic-estimate',
      auth: false,
      body: {
        'category': category,
        'pickup': pickup,
        'dropoff': dropoff,
        'trip_mode': tripMode,
        if (pickupTimeIso != null) 'pickup_time': pickupTimeIso,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> previewRoutes({
    required Map<String, dynamic> pickup,
    required Map<String, dynamic> dropoff,
    int alternatives = 3,
  }) async {
    final data = await request(
      'POST',
      '/api/routes/preview',
      auth: false,
      body: {
        'pickup': {'lat': pickup['lat'], 'lng': pickup['lng']},
        'dropoff': {'lat': dropoff['lat'], 'lng': dropoff['lng']},
        'alternatives': alternatives,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> switchRideRoute(
    int rideId, {
    required List<List<double>> polyline,
    required double distanceKm,
    required double durationMin,
    required String summary,
    required int routeIndex,
  }) async {
    final data = await request(
      'PUT',
      '/api/rides/$rideId/route',
      body: {
        'polyline': polyline,
        'distance_km': distanceKm,
        'duration_min': durationMin,
        'summary': summary,
        'route_index': routeIndex,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> rentalQuote({
    required String category,
    required int days,
    double estimatedDistanceKm = 0,
    bool includeFuel = false,
  }) async {
    final data = await request(
      'POST',
      '/api/fare/rental-quote',
      auth: false,
      body: {
        'category': category,
        'days': days,
        'estimated_distance_km': estimatedDistanceKm,
        'include_fuel': includeFuel,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  // -------------------------------------------------------------------------
  // Rider Requests, Bids & Bookings
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>> createRideRequest(
    Map<String, dynamic> payload,
  ) async {
    final data = await request('POST', '/api/requests', body: payload);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> myRequests({String? status}) =>
      getList('/api/requests/mine', query: {'status': status});

  Future<List<Map<String, dynamic>>> requestBids(int requestId) =>
      getList('/api/requests/$requestId/bids');

  Future<void> cancelRequest(int requestId) async {
    await request('POST', '/api/requests/$requestId/cancel');
  }

  Future<Map<String, dynamic>> acceptCounterBid(int bidId) async {
    final data = await request('POST', '/api/bids/$bidId/accept');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> rejectCounterBid(int bidId) async {
    await request('POST', '/api/bids/$bidId/reject');
  }

  Future<List<Map<String, dynamic>>> myBookings() =>
      getList('/api/bookings/mine');

  Future<Map<String, dynamic>> getBooking(int bookingId) =>
      getMap('/api/bookings/$bookingId');

  Future<void> cancelBooking(int bookingId) async {
    await request('POST', '/api/bookings/$bookingId/cancel');
  }

  Future<Map<String, dynamic>> getBookingReceipt(int bookingId) =>
      getMap('/api/bookings/$bookingId/receipt');

  Future<Map<String, dynamic>> getBookingContact(int bookingId) =>
      getMap('/api/bookings/$bookingId/contact');

  Future<List<Map<String, dynamic>>> listChat(int bookingId) =>
      getList('/api/bookings/$bookingId/chat');

  Future<Map<String, dynamic>> sendChat(
    int bookingId, {
    required String body,
    bool isQuickReply = false,
  }) async {
    final data = await request(
      'POST',
      '/api/bookings/$bookingId/chat',
      body: {'body': body, 'is_quick_reply': isQuickReply},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  // -------------------------------------------------------------------------
  // Driver Vehicle, Verification, Corridors, Pool & Active Ride
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>?> getMyVehicle() async {
    final data = await request('GET', '/api/drivers/me/vehicle');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>> saveMyVehicle({
    required String category,
    required String plate,
    String? model,
    int? seats,
  }) async {
    final data = await request(
      'PUT',
      '/api/drivers/me/vehicle',
      body: {
        'category': category,
        'plate': plate,
        if (model != null && model.trim().isNotEmpty) 'model': model.trim(),
        if (seats != null) 'seats': seats,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>?> getMyVerification() async {
    final data = await request('GET', '/api/drivers/me/verification');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>> submitVerification(
    Map<String, dynamic> payload,
  ) async {
    final data = await request(
      'PUT',
      '/api/drivers/me/verification',
      body: payload,
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> listCorridors() =>
      getList('/api/drivers/me/corridors');

  Future<Map<String, dynamic>> addCorridor(Map<String, dynamic> payload) async {
    final data = await request(
      'POST',
      '/api/drivers/me/corridors',
      body: payload,
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> deleteCorridor(int id) async {
    await request('DELETE', '/api/drivers/me/corridors/$id');
  }

  Future<List<Map<String, dynamic>>> getPool({
    int? corridorId,
    double? nearLat,
    double? nearLng,
    double? radiusKm,
    String? sort,
    int? leavingWithinHours,
    String? tripMode,
    String? poolPreference,
  }) =>
      getList(
        '/api/pool',
        query: {
          'corridor_id': corridorId,
          'near_lat': nearLat,
          'near_lng': nearLng,
          'radius_km': radiusKm,
          'sort': sort,
          'leaving_within_hours': leavingWithinHours,
          'trip_mode': tripMode,
          'pool_preference': poolPreference,
        },
      );

  Future<Map<String, dynamic>> acceptRequestOffer(int requestId) async {
    final data = await request('POST', '/api/requests/$requestId/accept');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> sendCounterBid(int requestId, int amount) async {
    final data = await request(
      'POST',
      '/api/requests/$requestId/bids',
      body: {'amount': amount},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> myBids() => getList('/api/bids/mine');

  Future<void> withdrawBid(int bidId) async {
    await request('POST', '/api/bids/$bidId/withdraw');
  }

  Future<List<Map<String, dynamic>>> myRides() => getList('/api/rides');

  Future<Map<String, dynamic>?> getActiveRide() async {
    final data = await request('GET', '/api/rides/active');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>> startRide(int rideId) async {
    final data = await request('POST', '/api/rides/$rideId/start');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> sendRideLocation(int rideId, double lat, double lng) async {
    await request(
      'POST',
      '/api/rides/$rideId/location',
      body: {'lat': lat, 'lng': lng},
    );
  }

  Future<Map<String, dynamic>> pickupBooking(
    int rideId,
    int bookingId,
    String pin,
  ) async {
    final data = await request(
      'POST',
      '/api/rides/$rideId/bookings/$bookingId/pickup',
      body: {'pin': pin},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> dropoffBooking(
    int rideId,
    int bookingId, {
    double? lat,
    double? lng,
  }) async {
    final data = await request(
      'POST',
      '/api/rides/$rideId/bookings/$bookingId/dropoff',
      body: (lat != null && lng != null) ? {'lat': lat, 'lng': lng} : null,
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> driverCancelBooking(int rideId, int bookingId) async {
    await request('POST', '/api/rides/$rideId/bookings/$bookingId/cancel');
  }

  Future<Map<String, dynamic>> completeRide(int rideId) async {
    final data = await request('POST', '/api/rides/$rideId/complete');
    return Map<String, dynamic>.from(data as Map);
  }

  // -------------------------------------------------------------------------
  // Rent-a-Car
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>> createRental(
    Map<String, dynamic> payload,
  ) async {
    final data = await request('POST', '/api/rentals', body: payload);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> myRentals() =>
      getList('/api/rentals/mine');

  Future<List<Map<String, dynamic>>> openRentals() =>
      getList('/api/rentals/open');

  Future<Map<String, dynamic>> claimRental(int rentalId) async {
    final data = await request('POST', '/api/rentals/$rentalId/claim');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> updateRentalStatus(
    int rentalId,
    String status,
  ) async {
    final data = await request(
      'POST',
      '/api/rentals/$rentalId/status',
      body: {'status': status},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  // -------------------------------------------------------------------------
  // Safety, Payments, Wallets, Notifications, Ratings & Disputes
  // -------------------------------------------------------------------------
  Future<Map<String, dynamic>> triggerSos({
    int? bookingId,
    int? rideId,
    double? lat,
    double? lng,
    String? note,
  }) async {
    final data = await request(
      'POST',
      '/api/safety/sos',
      body: {
        if (bookingId != null) 'booking_id': bookingId,
        if (rideId != null) 'ride_id': rideId,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> initiatePayment({
    required String gateway,
    required int amount,
    int? bookingId,
    int? rentalId,
    String purpose = 'booking_payment',
  }) async {
    final idem = newIdempotencyKey('pay');
    final data = await request(
      'POST',
      '/api/payments/initiate',
      idempotencyKey: idem,
      body: {
        'gateway': gateway,
        'amount': amount,
        if (bookingId != null) 'booking_id': bookingId,
        if (rentalId != null) 'rental_id': rentalId,
        'purpose': purpose,
        'idempotency_key': idem,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> getRiderWallet() => getMap('/api/wallet/rider');

  Future<Map<String, dynamic>> requestRiderWithdraw({
    required int amount,
    required String gateway,
    required String accountNumber,
  }) async {
    final idem = newIdempotencyKey('rwd');
    final data = await request(
      'POST',
      '/api/wallet/rider/withdraw',
      idempotencyKey: idem,
      body: {
        'amount': amount,
        'gateway': gateway,
        'account_number': accountNumber,
        'idempotency_key': idem,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> getDriverWallet() =>
      getMap('/api/wallet/driver');

  Future<Map<String, dynamic>> driverTopup({
    required int amount,
    required String gateway,
    bool autoConfirmSandbox = false,
  }) async {
    final idem = newIdempotencyKey('topup');
    final data = await request(
      'POST',
      '/api/wallet/driver/topup',
      idempotencyKey: idem,
      body: {
        'amount': amount,
        'gateway': gateway,
        'idempotency_key': idem,
        'auto_confirm_sandbox': autoConfirmSandbox,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> requestDriverPayout({
    required int amount,
    required String gateway,
    required String accountNumber,
  }) async {
    final idem = newIdempotencyKey('payout');
    final data = await request(
      'POST',
      '/api/wallet/driver/payout',
      idempotencyKey: idem,
      body: {
        'amount': amount,
        'gateway': gateway,
        'account_number': accountNumber,
        'idempotency_key': idem,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> listTransactions({String? walletType}) =>
      getList(
        '/api/payments/transactions',
        query: {'wallet_type': walletType},
      );

  Future<List<Map<String, dynamic>>> listNotifications({
    bool unreadOnly = false,
  }) =>
      getList(
        '/api/notifications',
        query: unreadOnly ? {'unread_only': 'true'} : null,
      );

  Future<void> markNotificationRead(int id) async {
    await request('POST', '/api/notifications/$id/read');
  }

  Future<void> markAllNotificationsRead() async {
    await request('POST', '/api/notifications/read-all');
  }

  Future<Map<String, dynamic>> rateBooking(
    int bookingId, {
    required int stars,
    String? comment,
  }) async {
    final data = await request(
      'POST',
      '/api/bookings/$bookingId/rating',
      body: {
        'stars': stars,
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> pendingRatings() =>
      getList('/api/ratings/pending');

  Future<Map<String, dynamic>> myRatings() => getMap('/api/ratings/me');

  Future<List<Map<String, dynamic>>> myDisputes() =>
      getList('/api/disputes/mine');

  Future<Map<String, dynamic>> createDispute({
    int? bookingId,
    int? rentalId,
    required String category,
    required String description,
  }) async {
    final data = await request(
      'POST',
      '/api/disputes',
      body: {
        if (bookingId != null) 'booking_id': bookingId,
        if (rentalId != null) 'rental_id': rentalId,
        'category': category,
        'description': description,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  void dispose() {
    _http.close();
  }
}
