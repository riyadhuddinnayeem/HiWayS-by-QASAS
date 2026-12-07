import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../security/secure_token_store.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message, {this.code});

  final int statusCode;
  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Resolves the backend base URL cleanly:
/// - Production / Release: MUST be passed via `--dart-define=API_BASE_URL=https://...`
///   and strictly enforces HTTPS (cleartext HTTP is rejected in release mode).
/// - Debug: Defaults to Android emulator `http://10.0.2.2:8001` or `http://127.0.0.1:8001`.
String resolveDefaultApiBaseUrl() {
  const envUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');
  if (envUrl.isNotEmpty) {
    final cleaned = envUrl.endsWith('/') ? envUrl.substring(0, envUrl.length - 1) : envUrl;
    if (kReleaseMode && !cleaned.startsWith('https://')) {
      throw StateError('Security violation: API_BASE_URL must use https:// in release builds.');
    }
    return cleaned;
  }
  if (!kIsWeb && Platform.isAndroid) {
    return 'http://10.0.2.2:8001';
  }
  return 'http://127.0.0.1:8001';
}

/// Centralized REST API client with hardware-backed token storage,
/// single-flight refresh token rotation, and zero PII/secret logging.
class HiwaysApiClient {
  HiwaysApiClient({
    required this.tokenStore,
    String? baseUrl,
    http.Client? httpClient,
    this.onSessionExpired,
  })  : baseUrl = baseUrl ?? resolveDefaultApiBaseUrl(),
        _http = httpClient ?? http.Client();

  final TokenStore tokenStore;
  final String baseUrl;
  final http.Client _http;
  final VoidCallback? onSessionExpired;

  Future<bool>? _refreshInFlight;

  Future<dynamic> get(String path, {bool auth = true}) =>
      request('GET', path, auth: auth);

  Future<dynamic> post(String path, {Object? body, bool auth = true}) =>
      request('POST', path, body: body, auth: auth);

  Future<dynamic> put(String path, {Object? body, bool auth = true}) =>
      request('PUT', path, body: body, auth: auth);

  Future<dynamic> patch(String path, {Object? body, bool auth = true}) =>
      request('PATCH', path, body: body, auth: auth);

  Future<dynamic> delete(String path, {bool auth = true}) =>
      request('DELETE', path, auth: auth);

  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    bool allowRefresh = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };

    if (auth) {
      final token = await tokenStore.readAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    final encoded = body == null ? null : jsonEncode(body);
    http.Response res;
    try {
      res = await _send(method, uri, headers, encoded).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw ApiException(408, 'Request timed out. Check your internet connection.');
    } catch (_) {
      throw ApiException(0, 'Network unreachable. Please check your connection.');
    }

    // Automatic single-flight refresh token rotation on 401
    if (res.statusCode == 401 && auth && allowRefresh && !path.startsWith('/api/auth/')) {
      final refreshed = await _refreshSession();
      if (refreshed) {
        return request(method, path, body: body, auth: true, allowRefresh: false);
      }
      await tokenStore.clearTokens();
      onSessionExpired?.call();
    }

    final decoded = _tryDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }

    String msg = 'Request failed (${res.statusCode})';
    String? code;
    if (decoded is Map<String, dynamic>) {
      final detail = decoded['detail'];
      if (detail is String && detail.isNotEmpty) {
        msg = detail;
      } else if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] is String) {
          msg = first['msg'] as String;
        }
      }
      if (decoded['code'] is String) code = decoded['code'] as String;
    }
    throw ApiException(res.statusCode, msg, code: code);
  }

  Future<http.Response> _send(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) {
    switch (method.toUpperCase()) {
      case 'GET':
        return _http.get(uri, headers: headers);
      case 'POST':
        return _http.post(uri, headers: headers, body: body);
      case 'PUT':
        return _http.put(uri, headers: headers, body: body);
      case 'PATCH':
        return _http.patch(uri, headers: headers, body: body);
      case 'DELETE':
        return _http.delete(uri, headers: headers);
      default:
        throw UnsupportedError('Unsupported HTTP method: $method');
    }
  }

  Future<bool> _refreshSession() async {
    if (_refreshInFlight != null) return _refreshInFlight!;
    final completer = Completer<bool>();
    _refreshInFlight = completer.future;
    try {
      final refresh = await tokenStore.readRefreshToken();
      if (refresh == null || refresh.isEmpty) {
        completer.complete(false);
        return false;
      }
      final uri = Uri.parse('$baseUrl/api/auth/refresh');
      final res = await _http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = _tryDecode(res.body);
        if (data is Map<String, dynamic> && data['access_token'] is String) {
          await tokenStore.saveTokens(
            accessToken: data['access_token'] as String,
            refreshToken: data['refresh_token'] as String?,
          );
          completer.complete(true);
          return true;
        }
      }
      completer.complete(false);
      return false;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      _refreshInFlight = null;
    }
  }

  dynamic _tryDecode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return raw;
    }
  }

  void dispose() => _http.close();
}
