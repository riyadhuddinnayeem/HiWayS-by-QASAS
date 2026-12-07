import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';

class RiderRentalsScreen extends StatefulWidget {
  const RiderRentalsScreen({super.key, required this.api, required this.i18n});

  final HiwaysApiClient api;
  final HiwaysI18n i18n;

  @override
  State<RiderRentalsScreen> createState() => _RiderRentalsScreenState();
}

class _RiderRentalsScreenState extends State<RiderRentalsScreen> {
  String _category = 'sedan';
  BdPlace _pickup = kBdPopularPlaces[0];
  BdPlace _dest = kBdPopularPlaces[6];
  int _days = 1;
  final _notesCtrl = TextEditingController();
  List<Map<String, dynamic>> _rentals = [];
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.get('/api/rentals/mine');
      if (mounted) {
        setState(() {
          _rentals = (res is List ? res : []).whereType<Map<String, dynamic>>().toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _book() async {
    setState(() => _submitting = true);
    try {
      final start = DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String();
      await widget.api.post('/api/rentals', body: {
        'category': _category,
        'pickup_name': _pickup.name,
        'pickup_lat': _pickup.lat,
        'pickup_lng': _pickup.lng,
        'dest_name': _dest.name,
        'dest_lat': _dest.lat,
        'dest_lng': _dest.lng,
        'start_date': start,
        'days': _days,
        'notes': _notesCtrl.text.trim(),
      });
      _notesCtrl.clear();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rent-a-Car booking submitted!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Book Rent-a-Car (Fixed Quote)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text(
                    'Includes Body Rent + Driver (10h / 200 km per day). Extra km, overtime & multi-day night halt transparently listed on receipt.',
                    style: TextStyle(fontSize: 12, color: HiwaysColors.moss600),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Vehicle Class'),
                    items: const [
                      DropdownMenuItem(value: 'sedan', child: Text('Sedan')),
                      DropdownMenuItem(value: 'mpv', child: Text('Executive MPV')),
                      DropdownMenuItem(value: 'microbus', child: Text('Standard Microbus')),
                      DropdownMenuItem(value: 'grand_cabin', child: Text('Grand Cabin')),
                      DropdownMenuItem(value: 'suv', child: Text('Luxury SUV')),
                      DropdownMenuItem(value: 'coaster', child: Text('Tourist Minibus')),
                    ],
                    onChanged: (v) => setState(() => _category = v ?? 'sedan'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<BdPlace>(
                    initialValue: _pickup,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pickup Hub'),
                    items: kBdPopularPlaces.map((p) => DropdownMenuItem(value: p, child: Text(p.name))).toList(),
                    onChanged: (v) => setState(() => _pickup = v ?? _pickup),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<BdPlace>(
                    initialValue: _dest,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Destination'),
                    items: kBdPopularPlaces.map((p) => DropdownMenuItem(value: p, child: Text(p.name))).toList(),
                    onChanged: (v) => setState(() => _dest = v ?? _dest),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: _days,
                    decoration: const InputDecoration(labelText: 'Days'),
                    items: [1, 2, 3, 5, 7].map((d) => DropdownMenuItem(value: d, child: Text('$d day(s)'))).toList(),
                    onChanged: (v) => setState(() => _days = v ?? 1),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: _notesCtrl, decoration: const InputDecoration(labelText: 'Notes (optional)')),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _book,
                      child: Text(_submitting ? 'Booking...' : 'Confirm Rental Booking'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('My Rental Bookings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_rentals.isEmpty)
            const Text('No rental bookings yet.')
          else
            for (final r in _rentals)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    title: Text(
                      '${(r['pickup'] as Map?)?['name'] ?? 'Pickup'} → ${(r['dropoff'] as Map?)?['name'] ?? 'Destination'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('${r['category']} · ${r['days']} day(s) · ${r['status']}'),
                    trailing: Text(formatBdt(r['quoted_fare'] as num?), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
