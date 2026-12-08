import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:url_launcher/url_launcher.dart';

/// Rider Rent-a-Car screen: Fixed upfront quote (no bidding), 10h / 200 km terms,
/// fuel toggle, and lifecycle tracker (`pending -> assigned -> active -> completed`).
class RiderRentalsScreen extends StatefulWidget {
  const RiderRentalsScreen({
    super.key,
    required this.api,
    required this.i18n,
  });

  final ApiClient api;
  final AppI18n i18n;

  @override
  State<RiderRentalsScreen> createState() => _RiderRentalsScreenState();
}

class _RiderRentalsScreenState extends State<RiderRentalsScreen> {
  String _category = 'sedan';
  int _days = 1;
  bool _fuelIncluded = false;
  String _paymentMethod = 'online';
  BdPlace _pickup = BdGeo.majorHubs[0];
  BdPlace? _dropoff;
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  final _notesCtrl = TextEditingController();

  Map<String, dynamic>? _quote;
  List<Map<String, dynamic>> _rentals = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.rentalQuote(
          category: _category,
          days: _days,
          includeFuel: _fuelIncluded,
        ),
        widget.api.myRentals(),
      ]);
      if (!mounted) return;
      setState(() {
        _quote = results[0] as Map<String, dynamic>;
        _rentals = results[1] as List<Map<String, dynamic>>;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshQuote() async {
    try {
      final q = await widget.api.rentalQuote(
        category: _category,
        days: _days,
        includeFuel: _fuelIncluded,
      );
      if (mounted) setState(() => _quote = q);
    } catch (_) {}
  }

  Future<void> _bookRental() async {
    setState(() => _submitting = true);
    try {
      final created = await widget.api.createRental({
        'category': _category,
        'pickup_name': _pickup.name,
        'pickup_lat': _pickup.lat,
        'pickup_lng': _pickup.lng,
        if (_dropoff != null) 'dest_name': _dropoff!.name,
        if (_dropoff != null) 'dest_lat': _dropoff!.lat,
        if (_dropoff != null) 'dest_lng': _dropoff!.lng,
        'start_date': _startDate.toUtc().toIso8601String(),
        'days': _days,
        'fuel_included': _fuelIncluded,
        'payment_method': _paymentMethod,
        if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      });
      HiwaysMotion.confirmImpact();
      if (_paymentMethod == 'online') {
        final quoted = (created['quoted_fare'] as num?)?.toInt() ?? 0;
        if (quoted > 0) {
          try {
            final pay = await widget.api.initiatePayment(
              gateway: 'bkash',
              amount: quoted,
              rentalId: (created['id'] as num).toInt(),
              purpose: 'rental_payment',
            );
            final checkout = pay['checkout_url']?.toString();
            if (checkout != null && checkout.isNotEmpty) {
              await launchUrl(
                Uri.parse(checkout),
                mode: LaunchMode.externalApplication,
              );
            }
          } catch (_) {}
        }
      }
      _notesCtrl.clear();
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Rent-a-Car confirmed! Verified drivers can claim immediately (Admin escalates after 2h).',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final quote = _quote;

    return Scaffold(
      appBar: AppBar(
        title: Text(i18n.t('mode.rental')),
        actions: [
          IconButton(onPressed: _loadAll, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const HiwaysListSkeleton(itemCount: 4)
          : _error != null
              ? HiwaysErrorState(message: _error!, onRetry: _loadAll)
              : RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      HiwaysCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    i18n.t('rental.quote'),
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                const HiwaysBadge(
                                  label: 'Fixed · No Bidding',
                                  tone: HiwaysBadgeTone.sand,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              i18n.t('rental.terms'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              initialValue: _category,
                              decoration: const InputDecoration(
                                labelText: 'Vehicle Class',
                              ),
                              items: [
                                for (final c in BdGeo.vehicleClasses)
                                  DropdownMenuItem(
                                    value: c.key,
                                    child: Text(
                                      '${c.label} (${c.examples}) · ৳${c.rentMin}–${c.rentMax}/day',
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _category = v);
                                _refreshQuote();
                              },
                            ),
                            const SizedBox(height: 12),
                            ListTile(
                              tileColor: HiwaysColors.moss50,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              leading: const Icon(Icons.trip_origin_rounded,
                                  color: HiwaysColors.moss900),
                              title: Text(_pickup.name),
                              subtitle: const Text('Pickup location'),
                              onTap: () async {
                                final p = await showBdLocationPicker(
                                  context: context,
                                  api: widget.api,
                                  i18n: i18n,
                                );
                                if (p != null) setState(() => _pickup = p);
                              },
                            ),
                            const SizedBox(height: 8),
                            ListTile(
                              tileColor: HiwaysColors.moss50,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              leading: const Icon(Icons.flag_outlined,
                                  color: HiwaysColors.moss700),
                              title: Text(
                                _dropoff?.name ?? 'Optional destination',
                              ),
                              subtitle: const Text('Tap to choose destination'),
                              onTap: () async {
                                final p = await showBdLocationPicker(
                                  context: context,
                                  api: widget.api,
                                  i18n: i18n,
                                );
                                if (p != null) setState(() => _dropoff = p);
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${i18n.t('rental.days')}: $_days',
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                IconButton.outlined(
                                  onPressed: _days > 1
                                      ? () {
                                          setState(() => _days--);
                                          _refreshQuote();
                                        }
                                      : null,
                                  icon: const Icon(Icons.remove_rounded),
                                ),
                                const SizedBox(width: 8),
                                IconButton.outlined(
                                  onPressed: _days < 30
                                      ? () {
                                          setState(() => _days++);
                                          _refreshQuote();
                                        }
                                      : null,
                                  icon: const Icon(Icons.add_rounded),
                                ),
                              ],
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(i18n.t('rental.fuelIncluded')),
                              value: _fuelIncluded,
                              onChanged: (v) {
                                setState(() => _fuelIncluded = v);
                                _refreshQuote();
                              },
                            ),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.calendar_today_outlined),
                              title: Text(
                                'Start: ${HiwaysFormat.bstDate(_startDate.toUtc().toIso8601String())}',
                              ),
                              trailing: const Text('Change'),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _startDate,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 90)),
                                );
                                if (picked != null) {
                                  setState(() => _startDate = picked);
                                }
                              },
                            ),
                            Row(
                              children: [
                                ChoiceChip(
                                  label: Text(i18n.t('comfort.online')),
                                  selected: _paymentMethod == 'online',
                                  onSelected: (_) =>
                                      setState(() => _paymentMethod = 'online'),
                                ),
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  label: Text(i18n.t('comfort.cash')),
                                  selected: _paymentMethod == 'cash',
                                  onSelected: (_) =>
                                      setState(() => _paymentMethod = 'cash'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Trip notes (optional)',
                              ),
                            ),
                            if (quote != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: HiwaysColors.moss100,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Upfront Quote',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          HiwaysFormat.bdt(
                                            (quote['quoted_fare'] as num?) ?? 0,
                                          ),
                                          style: HiwaysFormat.tabularStyle(
                                            Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (quote['terms_summary'] ??
                                              i18n.t('rental.terms'))
                                          .toString(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: HiwaysColors.moss700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            HiwaysPrimaryButton(
                              label: i18n.t('rental.book'),
                              loading: _submitting,
                              onPressed: _bookRental,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'My Rent-a-Car Bookings (${_rentals.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (_rentals.isEmpty)
                        const HiwaysEmptyState(
                          icon: Icons.car_rental_outlined,
                          title: 'No Rent-a-Car bookings yet',
                          subtitle:
                              'Book fixed-rate daily cars with verified drivers included.',
                        )
                      else
                        for (final r in _rentals) ...[
                          HiwaysCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    HiwaysBadge(
                                      label: i18n.vehicleLabel(
                                        (r['category'] ?? 'sedan').toString(),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    HiwaysBadge(
                                      label: i18n.statusLabel(
                                        (r['status'] ?? 'pending').toString(),
                                      ),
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
                                  '${r['pickup']?['name'] ?? 'Pickup'} · ${r['days'] ?? 1} day(s) · ${HiwaysFormat.bstDate(r['start_date']?.toString())}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                if (r['status'] == 'pending') ...[
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: HiwaysColors.clay500,
                                      ),
                                      onPressed: () async {
                                        await widget.api.updateRentalStatus(
                                          (r['id'] as num).toInt(),
                                          'cancelled',
                                        );
                                        await _loadAll();
                                      },
                                      child: const Text('Cancel Rental'),
                                    ),
                                  ),
                                ],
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
