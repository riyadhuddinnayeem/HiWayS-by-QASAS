import 'package:flutter/foundation.dart';

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../network/realtime_service.dart';
import '../security/biometric_guard.dart';
import '../security/secure_token_store.dart';

enum AppRole { rider, driver }

/// Central authentication & session controller with strict Rider vs Driver
/// role isolation, hardware-backed Keychain/Keystore storage, and Biometric lock.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.requiredRole,
    required this.tokenStore,
    required this.api,
    required this.realtime,
    required this.i18n,
    BiometricGuard? biometricGuard,
  }) : _biometric = biometricGuard ?? BiometricGuard();

  final AppRole requiredRole;
  final TokenStore tokenStore;
  final HiwaysApiClient api;
  final RealtimeService realtime;
  final HiwaysI18n i18n;
  final BiometricGuard _biometric;

  Map<String, dynamic>? _user;
  bool _loading = true;
  bool _biometricEnabled = false;
  bool _biometricLocked = false;
  String? _error;

  Map<String, dynamic>? get user => _user;
  bool get isAuthenticated => _user != null && !_biometricLocked;
  bool get loading => _loading;
  bool get biometricEnabled => _biometricEnabled;
  bool get biometricLocked => _biometricLocked;
  String? get error => _error;

  Future<void> bootstrap() async {
    _loading = true;
    notifyListeners();
    try {
      final savedLang = await tokenStore.readLanguage();
      if (savedLang != null) i18n.setLang(savedLang);
      _biometricEnabled = await tokenStore.isBiometricEnabled();

      final token = await tokenStore.readAccessToken();
      if (token != null && token.isNotEmpty) {
        final me = await api.get('/api/auth/me');
        if (me is Map<String, dynamic> && _matchesRole(me)) {
          _user = me;
          if (_biometricEnabled) {
            _biometricLocked = true;
          } else {
            realtime.start();
          }
        } else {
          await tokenStore.clearTokens();
        }
      }
    } catch (_) {
      await tokenStore.clearTokens();
      _user = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  bool _matchesRole(Map<String, dynamic> u) {
    if (requiredRole == AppRole.rider) return u['is_rider'] == true;
    return u['is_driver'] == true;
  }

  String _wrongRoleMessage() {
    if (requiredRole == AppRole.rider) {
      return 'This account is not enabled as a Rider. Please use the HiWayS Driver app or enable the Rider role.';
    }
    return 'This account is not enabled as a Driver. Please use the HiWayS Rider app or enable the Driver role.';
  }

  Future<bool> unlockWithBiometrics() async {
    final ok = await _biometric.authenticate();
    if (ok) {
      _biometricLocked = false;
      realtime.start();
      notifyListeners();
    }
    return ok;
  }

  Future<void> setBiometricEnabled(bool value) async {
    if (value) {
      final ok = await _biometric.authenticate(
        reason: 'Confirm biometrics to enable HiWayS App Lock',
      );
      if (!ok) return;
    }
    _biometricEnabled = value;
    await tokenStore.setBiometricEnabled(value);
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    i18n.setLang(code);
    await tokenStore.setLanguage(code);
    if (_user != null) {
      try {
        await api.patch('/api/auth/me', body: {'preferred_lang': code});
      } catch (_) {}
    }
  }

  Future<void> loginWithPassword(String identifier, String password) async {
    _error = null;
    final res = await api.post(
      '/api/auth/login',
      auth: false,
      body: {'identifier': identifier.trim(), 'password': password},
    );
    await _finishAuth(res);
  }

  Future<Map<String, dynamic>> sendOtp(String phone, {String purpose = 'login'}) async {
    final res = await api.post(
      '/api/auth/otp/send',
      auth: false,
      body: {'phone': phone.trim(), 'purpose': purpose},
    );
    return res is Map<String, dynamic> ? res : {};
  }

  Future<void> verifyOtpLogin(String phone, String code) async {
    _error = null;
    final res = await api.post(
      '/api/auth/otp/verify',
      auth: false,
      body: {'phone': phone.trim(), 'code': code.trim(), 'purpose': 'login'},
    );
    await _finishAuth(res);
  }

  Future<void> signup({
    required String fullName,
    required String username,
    required String email,
    required String phone,
    required String password,
    String? gender,
  }) async {
    _error = null;
    final res = await api.post(
      '/api/auth/signup',
      auth: false,
      body: {
        'full_name': fullName.trim(),
        'username': username.trim().toLowerCase(),
        'email': email.trim().toLowerCase(),
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'is_rider': requiredRole == AppRole.rider,
        'is_driver': requiredRole == AppRole.driver,
        'gender': ?gender,
      },
    );
    await _finishAuth(res);
  }

  Future<void> refreshProfile() async {
    final me = await api.get('/api/auth/me');
    if (me is Map<String, dynamic>) {
      _user = me;
      notifyListeners();
    }
  }

  Future<void> _finishAuth(dynamic res) async {
    if (res is! Map<String, dynamic> || res['access_token'] is! String) {
      throw ApiException(500, 'Unexpected authentication response.');
    }
    final userObj = res['user'] as Map<String, dynamic>?;
    if (userObj == null || !_matchesRole(userObj)) {
      throw ApiException(403, _wrongRoleMessage());
    }
    await tokenStore.saveTokens(
      accessToken: res['access_token'] as String,
      refreshToken: res['refresh_token'] as String?,
    );
    _user = userObj;
    _biometricLocked = false;
    realtime.start();
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      final refresh = await tokenStore.readRefreshToken();
      if (refresh != null && refresh.isNotEmpty) {
        await api.post('/api/auth/logout', body: {'refresh_token': refresh});
      }
    } catch (_) {}
    realtime.stop();
    await tokenStore.clearTokens();
    _user = null;
    _biometricLocked = false;
    notifyListeners();
  }
}
