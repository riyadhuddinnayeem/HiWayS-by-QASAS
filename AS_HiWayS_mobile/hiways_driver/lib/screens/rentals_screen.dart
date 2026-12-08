import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

/// Driver Rent-a-Car Claims screen:
/// Atomically claim open fixed-quote rentals (`POST /api/rentals/{id}/claim`)
/// and manage lifecycle (`assigned -> active -> completed`).
class DriverRentalsScreen extends StatefulWidget {
  const DriverRentalsScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<DriverRentalsScreen> createState() => _DriverRentalsScreenState();
}

class _DriverRentalsScreenState extends State<DriverRentalsScreen> {
  List<Map<String, dynamic>> _open = const [];
  List<Map<String, dynamic>> _mine = const [];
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
        widget.api.openRentals(),
        widget.api.myRentals(),
      ]);
      if (!mounted) return;
      setState(() {
        _open = results[0];
        _mine = results[1];
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _claim(int rentalId) async {
    try {
      await widget.api.claimRental(rentalId);
      HiwaysMotion.confirmImpact();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rent-a-Car claimed successfully!')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _updateStatus(int rentalId, String status) async {
    try {
      await widget.api.updateRentalStatus(rentalId, status);
      HiwaysMotion.confirmImpact();
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rent-a-Car Claims'),
        actions: [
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
                        'Available to Claim (${_open.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (_open.isEmpty)
                        const HiwaysEmptyState(
                          icon: Icons.car_rental_outlined,
                          title: 'No open Rent-a-Car bookings',
                          subtitle:
                              'Fixed-quote rentals matching your vehicle class appear here.',
                        )
                      else
                        for (final r in _open) ...[
                          HiwaysCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    HiwaysBadge(
                                      label: '${r['days'] ?? 1} day(s)',
                                    ),
                                    const SizedBox(width: 6),
                                    HiwaysBadge(
                                      label: r['fuel_included'] == true
                                          ? 'Fuel Included'
                                          : 'Body + Driver',
                                      tone: HiwaysBadgeTone.sand,
                                    ),
                                    const Spacer(),
                                    Text(
                                      HiwaysFormat.bdt(
                                        (r['quoted_fare'] as num?) ?? 0,
                                      ),
                                      style: HiwaysFormat.tabularStyle(
                                        Theme.of(context).textTheme.titleMedium,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${r['pickup']?['name'] ?? 'Pickup'} · Start ${HiwaysFormat.bstDate(r['start_date']?.toString())}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 12),
                                HiwaysPrimaryButton(
                                  label: i18n.t('driver.claimRental'),
                                  onPressed: () =>
                                      _claim((r['id'] as num).toInt()),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      const SizedBox(height: 16),
                      Text(
                        'My Claimed Rentals (${_mine.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      for (final r in _mine) ...[
                        HiwaysCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  HiwaysBadge(
                                    label: i18n.statusLabel(
                                      (r['status'] ?? 'assigned').toString(),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    HiwaysFormat.bdt(
                                      (r['quoted_fare'] as num?) ?? 0,
                                    ),
                                    style: HiwaysFormat.tabularStyle(
                                      Theme.of(context).textTheme.titleMedium,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${r['pickup']?['name'] ?? 'Pickup'} · ${r['days'] ?? 1} day(s)',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 10),
                              if (r['status'] == 'assigned')
                                HiwaysPrimaryButton(
                                  label: 'Start Rental Trip',
                                  onPressed: () => _updateStatus(
                                    (r['id'] as num).toInt(),
                                    'active',
                                  ),
                                )
                              else if (r['status'] == 'active')
                                HiwaysPrimaryButton(
                                  label: 'Complete Rental',
                                  onPressed: () => _updateStatus(
                                    (r['id'] as num).toInt(),
                                    'completed',
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
    );
  }
}
