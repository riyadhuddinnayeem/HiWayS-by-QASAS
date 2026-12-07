import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Biometric / device-credential unlock wrapper.
class BiometricGuard {
  BiometricGuard({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  Future<bool> isSupported() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Authenticate to unlock your HiWayS account',
  }) async {
    try {
      if (!await isSupported()) return true;
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
    } on PlatformException {
      return false;
    }
  }
}

/// Optional platform channel to toggle Android FLAG_SECURE on sensitive screens
/// (NID/Licence upload, Pickup PIN, Wallet). Safely no-ops if channel isn't bound.
class ScreenPrivacy {
  static const _channel = MethodChannel('com.qasas.hiways/privacy');

  static Future<void> setSecure(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setSecure', {'enabled': enabled});
    } on MissingPluginException {
      // Safe fallback in tests or platforms without custom channel
    } on PlatformException {
      // Ignore platform errors cleanly
    }
  }
}
