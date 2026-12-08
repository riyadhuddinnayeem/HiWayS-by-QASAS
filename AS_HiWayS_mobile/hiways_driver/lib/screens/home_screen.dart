import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

import 'corridors_screen.dart';
import 'rentals_screen.dart';
import 'vehicle_kyc_screen.dart';

/// Driver Home Dashboard: KYC Verification Gate banner, `-৳1,500` Credit Limit banner,
/// live highway KPIs, and quick access to Vehicle, Corridors, and Rent-a-Car Claims.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.i18n,
    required this.onGoPool,
    required this.onGoActiveRide,
    required this.onGoEarnings,
  });

  final ApiClient api;
  final AuthController auth;
  final AppI18n i18n;
  final VoidCallback onGoPool;
  final VoidCallback onGoActiveRide;
  final VoidCallback onGoEarnings;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  Map<String, dynamic>? _vehicle;
  Map<String, dynamic>? _verification;
  Map<String, dynamic>? _wallet;
  Map<String, dynamic>? _activeRide;
  int _openRentalCount = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getMyVehicle(),
        widget.api.getMyVerification(),
        widget.api.getDriverWallet(),
        widget.api.getActiveRide(),
        widget.api.openRentals().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicle = results[0] as Map<String, dynamic>?;
        _verification = results[1] as Map<String, dynamic>?;
        _wallet = results[2] as Map<String, dynamic>?;
        _activeRide = results[3] as Map<String, dynamic>?;
        _openRentalCount = (results[4] as List).length;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final user = widget.auth.user;
    final kycStatus = (_verification?['status'] ?? 'unsubmitted').toString();
    final isVerified = kycStatus == 'approved';
    final balance = (_wallet?['balance'] as num?)?.toInt() ?? 0;
    final creditLimit = (_wallet?['credit_limit'] as num?)?.toInt() ?? -1500;
    final belowLimit = balance < creditLimit;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const HiwaysLogoMark(size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'HiWayS Driver',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NotificationsScreen(
                  api: widget.api,
                  i18n: i18n,
                ),
              ),
            ),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 4)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'Welcome, ${user?.fullName.split(' ').first ?? 'Driver'}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _vehicle != null
                            ? '${i18n.vehicleLabel((_vehicle!['category'] ?? 'sedan').toString())} · ${_vehicle!['plate'] ?? ''} · ${_vehicle!['seats'] ?? 4} seats'
                            : 'Register your vehicle to unlock the Passenger Pool.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),

                      // Mandatory KYC Verification Gate Banner
                      if (!isVerified) ...[
                        HiwaysCard(
                          color: HiwaysColors.clay100,
                          borderColor: const Color(0xFFF1C9BF),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => DriverVehicleKycScreen(
                                  api: widget.api,
                                  i18n: i18n,
                                ),
                              ),
                            );
                            _load();
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.verified_user_outlined,
                                      color: HiwaysColors.clay500),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      i18n.t('driver.verifyRequired'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: HiwaysColors.clay500,
                                      ),
                                    ),
                                  ),
                                  HiwaysBadge(
                                    label: kycStatus.toUpperCase(),
                                    tone: HiwaysBadgeTone.clay,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(i18n.t('driver.verifyBanner')),
                              const SizedBox(height: 10),
                              HiwaysPrimaryButton(
                                label: i18n.t('driver.verifyCta'),
                                backgroundColor: HiwaysColors.clay500,
                                onPressed: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => DriverVehicleKycScreen(
                                        api: widget.api,
                                        i18n: i18n,
                                      ),
                                    ),
                                  );
                                  _load();
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Commission Credit Limit Settlement Alert
                      if (belowLimit) ...[
                        HiwaysCard(
                          color: HiwaysColors.sand100,
                          borderColor: const Color(0xFFE6D9AE),
                          onTap: widget.onGoEarnings,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i18n.t('driver.creditLimitTitle'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B5B23),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(i18n.t('driver.creditLimitBody')),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // KPI Grid
                      Row(
                        children: [
                          Expanded(
                            child: HiwaysCard(
                              onTap: widget.onGoEarnings,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Wallet Balance',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: HiwaysColors.moss700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    HiwaysFormat.bdt(balance),
                                    style: HiwaysFormat.tabularStyle(
                                      Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            color: belowLimit
                                                ? HiwaysColors.clay500
                                                : HiwaysColors.moss950,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: HiwaysCard(
                              onTap: widget.onGoActiveRide,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Active Ride',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: HiwaysColors.moss700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _activeRide != null
                                        ? '#${_activeRide!['id']} · ${i18n.statusLabel((_activeRide!['status'] ?? 'waiting').toString())}'
                                        : 'Idle',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      HiwaysPrimaryButton(
                        label: 'Open Passenger Pool',
                        icon: Icons.radar_rounded,
                        onPressed: widget.onGoPool,
                      ),
                      const SizedBox(height: 14),

                      // Quick Management Cards
                      HiwaysCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.car_rental_rounded,
                                  color: HiwaysColors.moss900),
                              title: const Text('Rent-a-Car Claims'),
                              subtitle: Text(
                                '$_openRentalCount open fixed-quote request(s) for your vehicle class',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DriverRentalsScreen(
                                      api: widget.api,
                                      i18n: i18n,
                                    ),
                                  ),
                                );
                                _load();
                              },
                            ),
                            const Divider(),
                            ListTile(
                              leading: const Icon(Icons.alt_route_rounded,
                                  color: HiwaysColors.moss900),
                              title: Text(i18n.t('driver.corridors')),
                              subtitle: const Text(
                                'Set highway routes & width km to filter matching riders',
                              ),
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
                            const Divider(),
                            ListTile(
                              leading: const Icon(Icons.directions_car_outlined,
                                  color: HiwaysColors.moss900),
                              title: const Text('Vehicle & KYC Verification'),
                              subtitle: Text('Status: ${kycStatus.toUpperCase()}'),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DriverVehicleKycScreen(
                                      api: widget.api,
                                      i18n: i18n,
                                    ),
                                  ),
                                );
                                _load();
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
