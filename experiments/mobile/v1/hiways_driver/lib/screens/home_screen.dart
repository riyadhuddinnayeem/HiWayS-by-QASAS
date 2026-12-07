import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.i18n,
    required this.onNavigate,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final HiwaysI18n i18n;
  final ValueChanged<int> onNavigate;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  Map<String, dynamic>? _wallet;
  Map<String, dynamic>? _verif;
  int _activeRides = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final w = await widget.api.get('/api/wallet/driver');
      final r = await widget.api.get('/api/rides');
      Map<String, dynamic>? v;
      try {
        final vr = await widget.api.get('/api/drivers/me/verification');
        if (vr is Map<String, dynamic>) v = vr;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _wallet = w is Map<String, dynamic> ? w : null;
          _verif = v;
          _activeRides = r is List ? r.length : 0;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final verified = _verif?['status'] == 'approved';
    final balance = (_wallet?['balance'] as num?)?.toDouble() ?? 0.0;
    final totalEarned = (_wallet?['total_earned'] as num?)?.toDouble() ?? 0.0;
    final paused = _wallet?['bidding_paused'] == true;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_loading && !verified)
            Card(
              color: HiwaysColors.sand100,
              child: ListTile(
                leading: const Icon(Icons.verified_user_outlined, color: HiwaysColors.moss900),
                title: Text(t('verification_required'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('Status: ${_verif?['status'] ?? 'not submitted'}. Upload NID & Driving Licence in Account.'),
                trailing: TextButton(
                  onPressed: () => widget.onNavigate(4),
                  child: const Text('Verify'),
                ),
              ),
            ),
          if (paused) ...[
            const SizedBox(height: 10),
            Card(
              color: HiwaysColors.clay100,
              child: ListTile(
                leading: const Icon(Icons.warning_amber, color: HiwaysColors.clay500),
                title: const Text('Bidding Paused (Credit Limit Reached)', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Settle unpaid cash commission in Earnings to resume bidding.'),
                trailing: TextButton(
                  onPressed: () => widget.onNavigate(3),
                  child: const Text('Top Up'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            color: HiwaysColors.moss900,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total Gross Earnings', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 4),
                  Text(
                    _loading ? '...' : formatBdt(totalEarned),
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Wallet Balance: ${formatBdt(balance)} · Active/Upcoming Rides: $_activeRides',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => widget.onNavigate(1),
                  icon: const Icon(Icons.explore),
                  label: const Text('Open Pool'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => widget.onNavigate(2),
                  icon: const Icon(Icons.navigation),
                  label: const Text('Active Ride'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
