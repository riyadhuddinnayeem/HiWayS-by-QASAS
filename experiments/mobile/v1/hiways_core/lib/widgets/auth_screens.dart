import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../l10n/app_i18n.dart';
import '../theme/hiways_theme.dart';

/// Shared Hybrid Auth screen (Tabbed Email/Password + Phone OTP, Signup, Forgot Password)
/// with strict Rider vs Driver role isolation and Biometric App Lock gate.
class HiwaysAuthGate extends StatelessWidget {
  const HiwaysAuthGate({
    super.key,
    required this.auth,
    required this.i18n,
    required this.appTitle,
    required this.authenticatedBuilder,
  });

  final AuthController auth;
  final HiwaysI18n i18n;
  final String appTitle;
  final WidgetBuilder authenticatedBuilder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([auth, i18n]),
      builder: (context, _) {
        if (auth.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (auth.biometricLocked) {
          return _BiometricLockScreen(auth: auth, appTitle: appTitle);
        }
        if (!auth.isAuthenticated) {
          return _LoginSignupScreen(auth: auth, i18n: i18n, appTitle: appTitle);
        }
        return authenticatedBuilder(context);
      },
    );
  }
}

class _BiometricLockScreen extends StatelessWidget {
  const _BiometricLockScreen({required this.auth, required this.appTitle});

  final AuthController auth;
  final String appTitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: HiwaysColors.moss900,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(Icons.fingerprint, color: Colors.white, size: 44),
                ),
                const SizedBox(height: 18),
                Text(appTitle, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Text(
                  'Unlock with biometrics or device PIN to protect your account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HiwaysColors.moss700),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => auth.unlockWithBiometrics(),
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Unlock'),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => auth.logout(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginSignupScreen extends StatefulWidget {
  const _LoginSignupScreen({
    required this.auth,
    required this.i18n,
    required this.appTitle,
  });

  final AuthController auth;
  final HiwaysI18n i18n;
  final String appTitle;

  @override
  State<_LoginSignupScreen> createState() => _LoginSignupScreenState();
}

class _LoginSignupScreenState extends State<_LoginSignupScreen> {
  bool _isSignup = false;
  bool _otpTab = false;
  bool _otpSent = false;
  bool _busy = false;
  String? _error;
  String? _info;

  final _idCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  @override
  void dispose() {
    _idCtrl.dispose();
    _pwCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _nameCtrl.dispose();
    _userCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPasswordLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.loginWithPassword(_idCtrl.text, _pwCtrl.text);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendOtp() async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final res = await widget.auth.sendOtp(_phoneCtrl.text);
      if (mounted) {
        setState(() {
          _otpSent = true;
          final debugCode = res['debug_code'];
          _info = debugCode != null
              ? 'OTP sent (dev code: $debugCode)'
              : 'OTP sent to ${_phoneCtrl.text.trim()}';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.verifyOtpLogin(_phoneCtrl.text, _otpCtrl.text);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitSignup() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.signup(
        fullName: _nameCtrl.text,
        username: _userCtrl.text,
        email: _emailCtrl.text,
        phone: _phoneCtrl.text,
        password: _pwCtrl.text,
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final isDriver = widget.auth.requiredRole == AppRole.driver;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: HiwaysColors.moss900,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.appTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => widget.auth.setLanguage(widget.i18n.isBn ? 'en' : 'bn'),
                    child: Text(widget.i18n.isBn ? 'EN' : 'বাংলা'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                _isSignup ? t('signup') : t('login'),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                isDriver
                    ? 'Drive intercity routes, bid on passengers, and manage earnings.'
                    : 'Intercity shared carpooling, private hire, and Rent-a-Car.',
                style: const TextStyle(color: HiwaysColors.moss700),
              ),
              const SizedBox(height: 20),
              if (!_isSignup) ...[
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(t('email_tab'))),
                    ButtonSegment(value: true, label: Text(t('otp_tab'))),
                  ],
                  selected: {_otpTab},
                  onSelectionChanged: (s) => setState(() {
                    _otpTab = s.first;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 18),
              ],
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HiwaysColors.clay100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: HiwaysColors.clay500, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_info != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HiwaysColors.moss100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _info!,
                    style: const TextStyle(color: HiwaysColors.moss900, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_isSignup) ...[
                TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
                const SizedBox(height: 12),
                TextField(controller: _userCtrl, decoration: const InputDecoration(labelText: 'Username')),
                const SizedBox(height: 12),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (01XXXXXXXXX)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pwCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _submitSignup,
                    child: Text(_busy ? '...' : t('signup')),
                  ),
                ),
              ] else if (!_otpTab) ...[
                TextField(
                  controller: _idCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Email or Username',
                    hintText: isDriver ? 'driver@gmail.com' : 'passenger@gmail.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pwCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) => _submitPasswordLogin(),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : _submitPasswordLogin,
                    child: Text(_busy ? '...' : t('login')),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Bangladesh Mobile Number',
                    hintText: '017XXXXXXXX',
                  ),
                ),
                if (_otpSent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _otpCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '6-digit OTP Code'),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _busy ? null : (_otpSent ? _verifyOtp : _sendOtp),
                    child: Text(_busy ? '...' : (_otpSent ? t('verify_otp') : t('send_otp'))),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _isSignup = !_isSignup;
                    _error = null;
                  }),
                  child: Text(
                    _isSignup
                        ? 'Already have an account? Sign in'
                        : 'New to HiWayS? Create an account',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
