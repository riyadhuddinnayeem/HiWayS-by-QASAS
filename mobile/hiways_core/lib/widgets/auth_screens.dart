import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../l10n/app_i18n.dart';
import '../network/api_client.dart';
import '../theme/hiways_theme.dart';
import 'hiways_primitives.dart';

enum _AuthMethod { otp, password }

enum _AuthView { signIn, signUp, forgotPassword }

/// Shared Hybrid Auth screen (Phone OTP `01XXXXXXXXX`, Email/Password, Sign-Up, Forgot Password)
/// enforcing strict Rider vs Driver role isolation.
class HiwaysAuthScreen extends StatefulWidget {
  const HiwaysAuthScreen({
    super.key,
    required this.auth,
    required this.i18n,
  });

  final AuthController auth;
  final AppI18n i18n;

  @override
  State<HiwaysAuthScreen> createState() => _HiwaysAuthScreenState();
}

class _HiwaysAuthScreenState extends State<HiwaysAuthScreen> {
  _AuthMethod _method = _AuthMethod.otp;
  _AuthView _view = _AuthView.signIn;

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();

  bool _otpSent = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  String? _infoBanner;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    _fullNameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 10) {
      setState(() => _error = 'Enter a valid Bangladesh phone number (01XXXXXXXXX).');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _infoBanner = null;
    });
    try {
      final purpose = switch (_view) {
        _AuthView.forgotPassword => 'reset_password',
        _AuthView.signUp => 'register',
        _AuthView.signIn => 'login',
      };
      final res = _view == _AuthView.forgotPassword
          ? await widget.auth.api.forgotPassword(phone)
          : await widget.auth.sendOtp(phone: phone, purpose: purpose);
      final devCode = res['dev_code'] ?? res['code'];
      setState(() {
        _otpSent = true;
        _infoBanner = devCode != null
            ? 'OTP sent to $phone (Dev code: $devCode)'
            : 'OTP sent to $phone. Check your SMS.';
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleVerifyOtp() async {
    final phone = _phoneCtrl.text.trim();
    final code = _otpCtrl.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Enter the OTP code sent to your phone.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_view == _AuthView.forgotPassword) {
        if (_newPasswordCtrl.text.length < 6) {
          setState(() => _error = 'New password must be at least 6 characters.');
          return;
        }
        await widget.auth.api.resetPassword(
          phone: phone,
          code: code,
          newPassword: _newPasswordCtrl.text,
        );
        setState(() {
          _view = _AuthView.signIn;
          _method = _AuthMethod.password;
          _otpSent = false;
          _infoBanner = 'Password reset complete. Sign in with your new password.';
        });
      } else {
        await widget.auth.verifyOtp(
          phone: phone,
          code: code,
          purpose: _view == _AuthView.signUp ? 'register' : 'login',
          fullName: _view == _AuthView.signUp ? _fullNameCtrl.text.trim() : null,
        );
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handlePasswordAuth() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_view == _AuthView.signUp) {
        await widget.auth.register(
          fullName: _fullNameCtrl.text.trim(),
          username: _usernameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
      } else {
        await widget.auth.login(
          identifier: _identifierCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final isDriver = widget.auth.requiredRole == AppRole.driver;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: HiwaysColors.moss50,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const HiwaysLogoMark(size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isDriver ? 'HiWayS Driver' : 'HiWayS Rider',
                                style: theme.textTheme.titleLarge,
                              ),
                              Text(
                                i18n.t('brand.name'),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => i18n.toggle(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(64, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: Text(i18n.isBn ? 'EN' : 'বাংলা'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      isDriver
                          ? i18n.t('brand.driverTagline')
                          : i18n.t('brand.riderTagline'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: HiwaysColors.moss700,
                      ),
                    ),
                    const SizedBox(height: 22),

                    HiwaysCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_view != _AuthView.forgotPassword) ...[
                            SegmentedButton<_AuthMethod>(
                              segments: [
                                ButtonSegment(
                                  value: _AuthMethod.otp,
                                  icon: const Icon(Icons.sms_outlined, size: 17),
                                  label: Text(i18n.t('auth.phoneOtp')),
                                ),
                                ButtonSegment(
                                  value: _AuthMethod.password,
                                  icon: const Icon(Icons.lock_outline, size: 17),
                                  label: Text(i18n.t('auth.emailPass')),
                                ),
                              ],
                              selected: {_method},
                              onSelectionChanged: (set) {
                                HiwaysMotion.tapSelection();
                                setState(() {
                                  _method = set.first;
                                  _error = null;
                                });
                              },
                            ),
                            const SizedBox(height: 18),
                          ] else ...[
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () => setState(() {
                                    _view = _AuthView.signIn;
                                    _otpSent = false;
                                    _error = null;
                                  }),
                                  icon: const Icon(Icons.arrow_back_rounded),
                                ),
                                Text(
                                  i18n.t('auth.resetPassword'),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],

                          if (_error != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: HiwaysColors.clay100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFF1C9BF),
                                ),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: HiwaysColors.clay500,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],

                          if (_infoBanner != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: HiwaysColors.moss100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _infoBanner!,
                                style: const TextStyle(
                                  color: HiwaysColors.moss900,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],

                          if (_view == _AuthView.forgotPassword ||
                              _method == _AuthMethod.otp)
                            ..._buildOtpFields(i18n)
                          else
                            ..._buildPasswordFields(i18n),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                    if (_view != _AuthView.forgotPassword)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _view = _view == _AuthView.signIn
                                    ? _AuthView.signUp
                                    : _AuthView.signIn;
                                _otpSent = false;
                                _error = null;
                              });
                            },
                            child: Text(
                              _view == _AuthView.signIn
                                  ? i18n.t('auth.signUp')
                                  : i18n.t('auth.signIn'),
                            ),
                          ),
                          const Text('·'),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _view = _AuthView.forgotPassword;
                                _otpSent = false;
                                _error = null;
                              });
                            },
                            child: Text(i18n.t('auth.forgotPassword')),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildOtpFields(AppI18n i18n) {
    return [
      if (_view == _AuthView.signUp) ...[
        TextField(
          controller: _fullNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: i18n.t('auth.fullName'),
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _phoneCtrl,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(
          labelText: 'Phone',
          hintText: i18n.t('auth.phoneHint'),
          prefixIcon: const Icon(Icons.phone_outlined),
        ),
      ),
      if (_otpSent) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _otpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 8,
          decoration: InputDecoration(
            labelText: i18n.t('auth.otpHint'),
            prefixIcon: const Icon(Icons.pin_outlined),
            counterText: '',
          ),
        ),
        if (_view == _AuthView.forgotPassword) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _newPasswordCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: i18n.t('auth.newPassword'),
              prefixIcon: const Icon(Icons.lock_reset_rounded),
            ),
          ),
        ],
      ],
      const SizedBox(height: 18),
      HiwaysPrimaryButton(
        label: _otpSent ? i18n.t('auth.verifyOtp') : i18n.t('auth.sendOtp'),
        loading: _loading,
        onPressed: _otpSent ? _handleVerifyOtp : _handleSendOtp,
      ),
      if (_otpSent) ...[
        const SizedBox(height: 8),
        TextButton(
          onPressed: _loading ? null : _handleSendOtp,
          child: Text(i18n.t('auth.sendOtp')),
        ),
      ],
    ];
  }

  List<Widget> _buildPasswordFields(AppI18n i18n) {
    return [
      if (_view == _AuthView.signUp) ...[
        TextField(
          controller: _fullNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: i18n.t('auth.fullName'),
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _usernameCtrl,
          decoration: InputDecoration(
            labelText: i18n.t('auth.username'),
            prefixIcon: const Icon(Icons.alternate_email_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: i18n.t('auth.email'),
            prefixIcon: const Icon(Icons.mail_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Phone (optional)',
            hintText: i18n.t('auth.phoneHint'),
            prefixIcon: const Icon(Icons.phone_outlined),
          ),
        ),
      ] else
        TextField(
          controller: _identifierCtrl,
          decoration: InputDecoration(
            labelText: i18n.t('auth.identifier'),
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        controller: _passwordCtrl,
        obscureText: _obscurePassword,
        decoration: InputDecoration(
          labelText: i18n.t('auth.password'),
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
      HiwaysPrimaryButton(
        label: _view == _AuthView.signUp
            ? i18n.t('auth.signUp')
            : i18n.t('auth.signIn'),
        loading: _loading,
        onPressed: _handlePasswordAuth,
      ),
    ];
  }
}

/// Biometric app-lock overlay shown on boot when user enabled Face ID / Touch ID / BiometricPrompt.
class BiometricLockScreen extends StatefulWidget {
  const BiometricLockScreen({
    super.key,
    required this.auth,
    required this.i18n,
  });

  final AuthController auth;
  final AppI18n i18n;

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attempt());
  }

  Future<void> _attempt() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      await widget.auth.unlockBiometric();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HiwaysColors.moss50,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const HiwaysLogoMark(size: 64),
              const SizedBox(height: 20),
              Text(
                widget.i18n.t('auth.biometricUnlock'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                widget.i18n.t('auth.biometricPrompt'),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              HiwaysPrimaryButton(
                label: widget.i18n.t('auth.biometricUnlock'),
                icon: Icons.fingerprint_rounded,
                loading: _checking,
                onPressed: _attempt,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => widget.auth.signOut(),
                child: Text(widget.i18n.t('auth.signOut')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
