import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({super.key, required this.api, required this.i18n});

  final HiwaysApiClient api;
  final HiwaysI18n i18n;

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  Map<String, dynamic>? _wallet;
  List<Map<String, dynamic>> _openRentals = [];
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
      List<Map<String, dynamic>> rentals = [];
      try {
        final r = await widget.api.get('/api/rentals/open');
        if (r is List) rentals = r.whereType<Map<String, dynamic>>().toList();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _wallet = w is Map<String, dynamic> ? w : null;
          _openRentals = rentals;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _claimRental(int rentalId) async {
    try {
      await widget.api.post('/api/rentals/$rentalId/claim');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rent-a-Car booking claimed!')),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = (_wallet?['balance'] as num?)?.toDouble() ?? 0.0;
    final limit = (_wallet?['credit_limit'] as num?)?.toDouble() ?? -1500.0;
    final usedRatio = balance < 0 ? (balance / limit).clamp(0.0, 1.0) : 0.0;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Driver Wallet & Commission Ledger', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text(
                    _loading ? '...' : formatBdt(balance),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text('Cash Commission Credit Limit: ${formatBdt(limit)}', style: const TextStyle(fontSize: 12, color: HiwaysColors.moss600)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: usedRatio,
                    color: usedRatio > 0.8 ? HiwaysColors.clay500 : HiwaysColors.moss700,
                    backgroundColor: HiwaysColors.moss100,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Open Rent-a-Car Claims', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          if (_openRentals.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No open Rent-a-Car bookings for your vehicle class.'),
              ),
            )
          else
            for (final r in _openRentals)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    title: Text(
                      '${(r['pickup'] as Map?)?['name'] ?? 'Pickup'} → ${(r['dropoff'] as Map?)?['name'] ?? 'Destination'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('${r['days']} day(s) · ${formatBdt(r['quoted_fare'] as num?)}'),
                    trailing: ElevatedButton(
                      onPressed: () => _claimRental((r['id'] as num).toInt()),
                      child: const Text('Claim'),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
