import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../network/realtime_service.dart';
import '../security/biometric_guard.dart';
import '../security/secure_token_store.dart';

enum AppRole { rider, driver }

class HiwaysUser {
  const HiwaysUser({
    required this.id,
    required this.fullName,
    required this.username,
    required this.isRider,
    required this.isDriver,
    required this.isAdmin,
    this.email,
    this.phone,
    this.phoneVerified = false,
    this.drivingLicense,
    this.preferredLang = 'en',
    this.gender,
    this.genderVerified = false,
    this.completionRate = 1.0,
    this.consecutiveLateCancels = 0,
    this.cooldownUntil,
  });

  final int id;
  final String fullName;
  final String username;
  final String? email;
  final String? phone;
  final bool phoneVerified;
  final bool isRider;
  final bool isDriver;
  final bool isAdmin;
  final String? drivingLicense;
  final String preferredLang;
  final String? gender;
  final bool genderVerified;
  final double completionRate;
  final int consecutiveLateCancels;
  final DateTime? cooldownUntil;

  bool get hasCooldown =>
      cooldownUntil != null && cooldownUntil!.isAfter(DateTime.now().toUtc());

  bool matchesRole(AppRole role) {
    return switch (role) {
      AppRole.rider => isRider,
      AppRole.driver => isDriver,
    };
  }

  factory HiwaysUser.fromJson(Map<String, dynamic> json) {
    final cd = json['cooldown_until']?.toString();
    return HiwaysUser(
      id: (json['id'] as num).toInt(),
      fullName: (json['full_name'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      phoneVerified: json['phone_verified'] == true,
      isRider: json['is_rider'] == true,
      isDriver: json['is_driver'] == true,
      isAdmin: json['is_admin'] == true,
      drivingLicense: json['driving_license']?.toString(),
      preferredLang: (json['preferred_lang'] ?? 'en').toString(),
      gender: json['gender']?.toString(),
      genderVerified: json['gender_verified'] == true,
      completionRate: ((json['completion_rate'] as num?) ?? 1.0).toDouble(),
      consecutiveLateCancels:
          ((json['consecutive_late_cancels'] as num?) ?? 0).toInt(),
      cooldownUntil: cd != null ? DateTime.tryParse(cd)?.toUtc() : null,
    );
  }
}

/// Role-isolated authentication & session lifecycle controller.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.requiredRole,
    required this.api,
    required this.tokenStore,
    required this.realtime,
    required this.i18n,
    BiometricGuard? biometricGuard,
  }) : biometricGuard = biometricGuard ?? BiometricGuard();

  final AppRole requiredRole;
  final ApiClient api;
  final TokenStorage tokenStore;
  final RealtimeService realtime;
  final AppI18n i18n;
  final BiometricGuard biometricGuard;

  HiwaysUser? _user;
  bool _bootstrapping = true;
  bool _biometricLocked = false;
  String? _error;

  HiwaysUser? get user => _user;
  bool get isBootstrapping => _bootstrapping;
  bool get isAuthenticated => _user != null;
  bool get isBiometricLocked => _biometricLocked;
  String? get error => _error;

  Future<void> bootstrap() async {
    _bootstrapping = true;
    _error = null;
    notifyListeners();
    try {
      await i18n.loadSaved();
      final tokens = await tokenStore.read();
      if (tokens == null || tokens.accessToken.isEmpty) {
        _user = null;
        return;
      }

      final me = HiwaysUser.fromJson(await api.getMe());
      if (!me.matchesRole(requiredRole)) {
        await tokenStore.clear();
        _user = null;
        _error = _wrongRoleMessage();
        return;
      }

      _user = me;
      i18n.syncFromUser(me.preferredLang);

      if (await biometricGuard.isEnabled() &&
          await biometricGuard.isAvailable()) {
        _biometricLocked = true;
      } else {
        await realtime.connect();
      }
    } catch (_) {
      await tokenStore.clear();
      _user = null;
    } finally {
      _bootstrapping = false;
      notifyListeners();
    }
  }

  Future<bool> unlockBiometric() async {
    final ok = await biometricGuard.authenticate(
      reason: i18n.t('auth.biometricPrompt'),
    );
    if (ok) {
      _biometricLocked = false;
      notifyListeners();
      await realtime.connect();
    }
    return ok;
  }

  Future<void> _consumeTokenResponse(Map<String, dynamic> data) async {
    final access = data['access_token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString();
    final userJson = data['user'] as Map<String, dynamic>;
    final parsedUser = HiwaysUser.fromJson(userJson);

    // STRICT ROLE ISOLATION: reject accounts lacking the app's required role.
    if (!parsedUser.matchesRole(requiredRole)) {
      await tokenStore.clear();
      throw ApiException(statusCode: 403, message: _wrongRoleMessage());
    }

    await tokenStore.write(
      AuthTokens(accessToken: access, refreshToken: refresh),
    );
    _user = parsedUser;
    _biometricLocked = false;
    _error = null;
    i18n.syncFromUser(parsedUser.preferredLang);
    notifyListeners();
    await realtime.connect();
  }

  String _wrongRoleMessage() {
    return requiredRole == AppRole.rider
        ? i18n.t('auth.wrongRoleRider')
        : i18n.t('auth.wrongRoleDriver');
  }

  Future<Map<String, dynamic>> sendOtp({
    required String phone,
    String purpose = 'login',
  }) async {
    _error = null;
    return api.sendOtp(phone: phone, purpose: purpose);
  }

  Future<void> verifyOtp({
    required String phone,
    required String code,
    String purpose = 'login',
    String? fullName,
  }) async {
    _error = null;
    final data = await api.verifyOtp(
      phone: phone,
      code: code,
      purpose: purpose,
      fullName: fullName,
      roles: [requiredRole.name],
    );
    await _consumeTokenResponse(data);
  }

  Future<void> login({
    required String identifier,
    required String password,
  }) async {
    _error = null;
    final data = await api.login(identifier: identifier, password: password);
    await _consumeTokenResponse(data);
  }

  Future<void> register({
    required String fullName,
    required String username,
    required String email,
    String? phone,
    required String password,
  }) async {
    _error = null;
    final data = await api.register(
      fullName: fullName,
      username: username,
      email: email,
      phone: phone,
      password: password,
      roles: [requiredRole.name],
    );
    await _consumeTokenResponse(data);
  }

  Future<void> refreshUser() async {
    if (_user == null) return;
    try {
      final me = HiwaysUser.fromJson(await api.getMe());
      _user = me;
      i18n.syncFromUser(me.preferredLang);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> updateProfile({
    String? fullName,
    String? phone,
    String? gender,
    String? preferredLang,
  }) async {
    final patch = <String, dynamic>{
      if (fullName != null) 'full_name': fullName.trim(),
      if (phone != null) 'phone': phone.trim(),
      if (gender != null) 'gender': gender,
      if (preferredLang != null) 'preferred_lang': preferredLang,
    };
    final updated = HiwaysUser.fromJson(await api.updateMe(patch));
    _user = updated;
    if (preferredLang != null) {
      await i18n.setLang(preferredLang);
    }
    notifyListeners();
  }

  Future<void> switchLanguage(String nextLang) async {
    await i18n.setLang(nextLang);
    if (_user != null) {
      try {
        final updated = HiwaysUser.fromJson(
          await api.updateMe({'preferred_lang': nextLang}),
        );
        _user = updated;
        notifyListeners();
      } catch (_) {
        // Local language stays switched immediately even when offline.
      }
    }
  }

  Future<void> signOut() async {
    final current = await tokenStore.read();
    await realtime.disconnect();
    await api.logout(current?.refreshToken);
    await tokenStore.clear();
    _user = null;
    _biometricLocked = false;
    notifyListeners();
  }
}
