import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

import 'corridors_screen.dart';
import 'rentals_screen.dart';
import 'vehicle_kyc_screen.dart';

/// Driver Account Hub: Vehicle & KYC, Corridors, Rent-a-Car Claims,
/// EN/বাংলা toggle, Biometric Lock, Notifications, Ratings, Disputes, Sign Out.
class DriverAccountScreen extends StatefulWidget {
  const DriverAccountScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.i18n,
  });

  final ApiClient api;
  final AuthController auth;
  final AppI18n i18n;

  @override
  State<DriverAccountScreen> createState() => _DriverAccountScreenState();
}

class _DriverAccountScreenState extends State<DriverAccountScreen> {
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadBio();
  }

  Future<void> _loadBio() async {
    final avail = await widget.auth.biometricGuard.isAvailable();
    final enabled = await widget.auth.biometricGuard.isEnabled();
    if (mounted) {
      setState(() {
        _biometricAvailable = avail;
        _biometricEnabled = enabled;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final user = widget.auth.user;

    return Scaffold(
      appBar: AppBar(title: Text(i18n.t('tab.account'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HiwaysCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: HiwaysColors.moss900,
                  child: Text(
                    (user?.fullName.isNotEmpty == true ? user!.fullName[0] : 'D')
                        .toUpperCase(),
                    style: const TextStyle(
                      color: HiwaysColors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? 'Driver',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '@${user?.username ?? ''} · ${user?.phone ?? user?.email ?? ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          HiwaysCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.translate_rounded),
                  title: Text(i18n.t('common.language')),
                  trailing: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('EN')),
                      ButtonSegment(value: 'bn', label: Text('বাংলা')),
                    ],
                    selected: {i18n.lang},
                    onSelectionChanged: (s) =>
                        widget.auth.switchLanguage(s.first),
                  ),
                ),
                if (_biometricAvailable)
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('Biometric App Lock'),
                    value: _biometricEnabled,
                    onChanged: (v) async {
                      await widget.auth.biometricGuard.setEnabled(v);
                      setState(() => _biometricEnabled = v);
                    },
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Vehicle & KYC Verification'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverVehicleKycScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.alt_route_rounded),
                  title: Text(i18n.t('driver.corridors')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverCorridorsScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.car_rental_outlined),
                  title: const Text('Rent-a-Car Claims'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverRentalsScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_none_rounded),
                  title: Text(i18n.t('common.notifications')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NotificationsScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.star_outline_rounded),
                  title: Text(i18n.t('common.ratings')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RatingsScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(i18n.t('common.disputes')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DisputesScreen(
                        api: widget.api,
                        i18n: i18n,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => widget.auth.signOut(),
            style: OutlinedButton.styleFrom(
              foregroundColor: HiwaysColors.clay500,
              side: const BorderSide(color: HiwaysColors.clay500),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: Text(i18n.t('auth.signOut')),
          ),
        ],
      ),
    );
  }
}
