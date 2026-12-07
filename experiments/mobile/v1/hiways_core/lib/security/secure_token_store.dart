import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Hardware-backed secure storage (Android Keystore + iOS Keychain).
/// Never stores tokens or secrets in plaintext SharedPreferences.
abstract class TokenStore {
  Future<void> saveTokens({required String accessToken, String? refreshToken});
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> clearTokens();
  Future<void> setBiometricEnabled(bool enabled);
  Future<bool> isBiometricEnabled();
  Future<void> setLanguage(String lang);
  Future<String?> readLanguage();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  static const _kAccess = 'hiways_access_token_v2';
  static const _kRefresh = 'hiways_refresh_token_v2';
  static const _kBiometric = 'hiways_biometric_lock';
  static const _kLang = 'hiways_lang';

  final FlutterSecureStorage _storage;

  @override
  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _storage.write(key: _kAccess, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _kRefresh, value: refreshToken);
    }
  }

  @override
  Future<String?> readAccessToken() => _storage.read(key: _kAccess);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _kRefresh);

  @override
  Future<void> clearTokens() async {
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }

  @override
  Future<void> setBiometricEnabled(bool enabled) =>
      _storage.write(key: _kBiometric, value: enabled ? '1' : '0');

  @override
  Future<bool> isBiometricEnabled() async =>
      (await _storage.read(key: _kBiometric)) == '1';

  @override
  Future<void> setLanguage(String lang) =>
      _storage.write(key: _kLang, value: lang);

  @override
  Future<String?> readLanguage() => _storage.read(key: _kLang);
}

/// In-memory TokenStore for unit and widget tests.
class MemoryTokenStore implements TokenStore {
  final Map<String, String> _map = {};

  @override
  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    _map['access'] = accessToken;
    if (refreshToken != null) _map['refresh'] = refreshToken;
  }

  @override
  Future<String?> readAccessToken() async => _map['access'];

  @override
  Future<String?> readRefreshToken() async => _map['refresh'];

  @override
  Future<void> clearTokens() async {
    _map.remove('access');
    _map.remove('refresh');
  }

  @override
  Future<void> setBiometricEnabled(bool enabled) async =>
      _map['bio'] = enabled ? '1' : '0';

  @override
  Future<bool> isBiometricEnabled() async => _map['bio'] == '1';

  @override
  Future<void> setLanguage(String lang) async => _map['lang'] = lang;

  @override
  Future<String?> readLanguage() async => _map['lang'];
}
