import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

class RiderBookScreen extends StatefulWidget {
  const RiderBookScreen({
    super.key,
    required this.api,
    required this.i18n,
    required this.onRequestCreated,
  });

  final HiwaysApiClient api;
  final HiwaysI18n i18n;
  final VoidCallback onRequestCreated;

  @override
  State<RiderBookScreen> createState() => _RiderBookScreenState();
}

class _RiderBookScreenState extends State<RiderBookScreen> {
  String _tripMode = 'shared';
  String _category = 'sedan';
  int _seats = 1;
  String _luggage = 'small';
  bool _acPreferred = true;
  String _poolPref = 'any';
  String _paymentMethod = 'cash';

  BdPlace _pickup = kBdPopularPlaces[0];
  BdPlace _dropoff = kBdPopularPlaces[13]; // Chattogram
  Map<String, dynamic>? _estimate;
  List<RouteOption> _routes = [];
  int _selectedRouteIndex = 0;
  final _offerCtrl = TextEditingController();
  bool _estimating = false;
  bool _submitting = false;
  String? _error;

  static const _categories = [
    ('sedan', 'Sedan (4 seats)'),
    ('mpv', 'Executive MPV (6–7)'),
    ('microbus', 'Microbus (8–11 · Quorum)'),
    ('grand_cabin', 'Grand Cabin (12–15 · Quorum)'),
    ('suv', 'Luxury SUV (7)'),
    ('coaster', 'Tourist Minibus (22–29 · Quorum)'),
  ];

  bool get _isQuorum =>
      _tripMode == 'shared' &&
      const {'microbus', 'grand_cabin', 'coaster'}.contains(_category);

  @override
  void initState() {
    super.initState();
    _fetchEstimate();
  }

  @override
  void dispose() {
    _offerCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchEstimate() async {
    setState(() {
      _estimating = true;
      _error = null;
    });
    try {
      final routeFuture = widget.api.post(
        '/api/routes/preview',
        body: {
          'pickup': {'lat': _pickup.lat, 'lng': _pickup.lng},
          'dropoff': {'lat': _dropoff.lat, 'lng': _dropoff.lng},
          'alternatives': 3,
        },
      );
      final fareFuture = widget.api.post(
        '/api/fare/dynamic-estimate',
        body: {
          'category': _category,
          'pickup': {'name': _pickup.name, 'lat': _pickup.lat, 'lng': _pickup.lng},
          'dropoff': {'name': _dropoff.name, 'lat': _dropoff.lat, 'lng': _dropoff.lng},
          'trip_mode': _tripMode,
        },
      );

      try {
        final rRes = await routeFuture;
        if (mounted && rRes is Map<String, dynamic> && rRes['routes'] is List) {
          final parsed = (rRes['routes'] as List)
              .whereType<Map<String, dynamic>>()
              .map(RouteOption.fromJson)
              .toList();
          setState(() {
            _routes = parsed;
            _selectedRouteIndex = 0;
          });
        }
      } catch (_) {}

      final res = await fareFuture;
      if (mounted && res is Map<String, dynamic>) {
        setState(() {
          _estimate = res;
          final suggested = res['suggested_fare'] ?? res['total'];
          if (suggested != null) _offerCtrl.text = suggested.toString();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Future<void> _submit() async {
    final offer = int.tryParse(_offerCtrl.text.trim());
    if (offer == null || offer <= 0) {
      setState(() => _error = 'Enter a valid fare offer in BDT.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.api.post('/api/requests', body: {
        'category': _category,
        'seats': _seats,
        'trip_mode': _tripMode,
        'luggage': _luggage,
        'ac_preferred': _acPreferred,
        'pool_preference': _poolPref,
        'payment_method': _paymentMethod,
        'pickup_name': _pickup.name,
        'pickup_lat': _pickup.lat,
        'pickup_lng': _pickup.lng,
        'drop_name': _dropoff.name,
        'drop_lat': _dropoff.lat,
        'drop_lng': _dropoff.lng,
        'offered_fare': offer,
        if (_isQuorum) 'seat_bid_amount': (offer / _seats).round(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ride request posted to Passenger Pool!')),
        );
        widget.onRequestCreated();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final pins = [
      MapPin(point: LatLng(_pickup.lat, _pickup.lng), kind: 'pickup', label: _pickup.name),
      MapPin(point: LatLng(_dropoff.lat, _dropoff.lng), kind: 'dropoff', label: _dropoff.name),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HiwaysMap(
            pins: pins,
            polyline: _routes.isEmpty ? pins.map((p) => p.point).toList() : const [],
            routes: _routes,
            selectedRouteIndex: _selectedRouteIndex,
            onSelectRoute: (idx) => setState(() => _selectedRouteIndex = idx),
            height: 240,
          ),
          if (_routes.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in _routes) ...[
                    ChoiceChip(
                      selected: r.index == _selectedRouteIndex,
                      onSelected: (_) => setState(() => _selectedRouteIndex = r.index),
                      label: Text(
                        '${formatRouteDuration(r.durationMin)} · ${r.distanceKm.round()} km${r.isFastest ? ' ★' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'shared', label: Text(t('shared_pool'))),
              ButtonSegment(value: 'private_full', label: Text(t('private_full'))),
            ],
            selected: {_tripMode},
            onSelectionChanged: (s) {
              setState(() => _tripMode = s.first);
              _fetchEstimate();
            },
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<BdPlace>(
                    initialValue: _pickup,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: t('pickup')),
                    items: kBdPopularPlaces
                        .map((p) => DropdownMenuItem(value: p, child: Text('${p.name} (${p.division})')))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _pickup = v);
                      _fetchEstimate();
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<BdPlace>(
                    initialValue: _dropoff,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: t('dropoff')),
                    items: kBdPopularPlaces
                        .map((p) => DropdownMenuItem(value: p, child: Text('${p.name} (${p.division})')))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _dropoff = v);
                      _fetchEstimate();
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          initialValue: _category,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Vehicle'),
                          items: _categories
                              .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2)))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() => _category = v);
                            _fetchEstimate();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _seats,
                          decoration: const InputDecoration(labelText: 'Seats'),
                          items: [1, 2, 3, 4]
                              .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                              .toList(),
                          onChanged: (v) => setState(() => _seats = v ?? 1),
                        ),
                      ),
                    ],
                  ),
                  if (_isQuorum) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: HiwaysColors.sand100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Per-Seat Quorum Pool: confirms automatically once >= 60% of seats are booked.',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  if (_tripMode == 'shared') ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _poolPref,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Co-Rider Preference'),
                      items: [
                        DropdownMenuItem(value: 'any', child: Text(t('any_pool'))),
                        DropdownMenuItem(value: 'women_only', child: Text(t('women_only'))),
                        DropdownMenuItem(value: 'family_only', child: Text(t('family_only'))),
                      ],
                      onChanged: (v) => setState(() => _poolPref = v ?? 'any'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _luggage,
                          decoration: const InputDecoration(labelText: 'Luggage'),
                          items: const [
                            DropdownMenuItem(value: 'none', child: Text('None')),
                            DropdownMenuItem(value: 'small', child: Text('Small')),
                            DropdownMenuItem(value: 'medium', child: Text('Medium')),
                            DropdownMenuItem(value: 'large', child: Text('Large')),
                          ],
                          onChanged: (v) => setState(() => _luggage = v ?? 'small'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _paymentMethod,
                          decoration: const InputDecoration(labelText: 'Payment'),
                          items: const [
                            DropdownMenuItem(value: 'cash', child: Text('Cash')),
                            DropdownMenuItem(value: 'online', child: Text('Online (Wallet Savings)')),
                          ],
                          onChanged: (v) => setState(() => _paymentMethod = v ?? 'cash'),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('AC Preferred', style: TextStyle(fontSize: 14)),
                    value: _acPreferred,
                    onChanged: (v) => setState(() => _acPreferred = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_estimate != null)
            Card(
              color: HiwaysColors.moss100,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(t('fair_fare'), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          formatBdt(_estimate!['suggested_fare'] as num?),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    Text(
                      'Range: ${formatBdt(_estimate!['bid_min'] as num?)} – ${formatBdt(_estimate!['bid_max'] as num?)} · ${_estimate!['distance_km']} km · Multiplier ${_estimate!['multiplier'] ?? 1.0}x',
                      style: const TextStyle(fontSize: 12, color: HiwaysColors.moss700),
                    ),
                    if (_estimate!['toll_advisory'] != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Toll Advisory: ${_estimate!['toll_advisory']}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_estimating) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          TextField(
            controller: _offerCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('your_offer')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: HiwaysColors.clay500, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Posting...' : t('post_request')),
            ),
          ),
        ],
      ),
    );
  }
}
