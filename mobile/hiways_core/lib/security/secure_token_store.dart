import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Immutable access + refresh token pair stored strictly in hardware-backed storage.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    this.refreshToken,
  });

  final String accessToken;
  final String? refreshToken;
}

/// Abstract token storage interface for hardware Keystore/Keychain or test doubles.
abstract class TokenStorage {
  Future<AuthTokens?> read();
  Future<void> write(AuthTokens tokens);
  Future<void> clear();
}

/// Hardware-backed token store (Android Keystore / iOS Keychain via `flutter_secure_storage`).
class SecureTokenStore implements TokenStorage {
  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  static const String _kAccess = 'hiways_access_token_v1';
  static const String _kRefresh = 'hiways_refresh_token_v1';

  final FlutterSecureStorage _storage;

  @override
  Future<AuthTokens?> read() async {
    final access = await _storage.read(key: _kAccess);
    if (access == null || access.isEmpty) return null;
    final refresh = await _storage.read(key: _kRefresh);
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    await _storage.write(key: _kAccess, value: tokens.accessToken);
    if (tokens.refreshToken != null && tokens.refreshToken!.isNotEmpty) {
      await _storage.write(key: _kRefresh, value: tokens.refreshToken);
    } else {
      await _storage.delete(key: _kRefresh);
    }
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }
}

/// In-memory token store for deterministic unit tests.
class InMemoryTokenStore implements TokenStorage {
  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens tokens) async {
    _tokens = tokens;
  }

  @override
  Future<void> clear() async {
    _tokens = null;
  }
}

/// Guards sensitive Android screens (Pickup PIN & Driver KYC) with `FLAG_SECURE`.
abstract final class ScreenSecurity {
  static const MethodChannel _channel = MethodChannel('com.qasas.hiways/security');

  static Future<void> setSecure(bool enabled) async {
    if (kIsWeb) return;
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod<bool>('setSecureFlag', <String, dynamic>{
          'enabled': enabled,
        });
      }
    } catch (_) {
      // Safe no-op on iOS, desktop, and widget tests.
    }
  }
}
