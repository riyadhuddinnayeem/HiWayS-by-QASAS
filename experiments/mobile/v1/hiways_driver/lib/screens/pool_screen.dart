import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

class DriverPoolScreen extends StatefulWidget {
  const DriverPoolScreen({
    super.key,
    required this.api,
    required this.realtime,
    required this.i18n,
  });

  final HiwaysApiClient api;
  final RealtimeService realtime;
  final HiwaysI18n i18n;

  @override
  State<DriverPoolScreen> createState() => _DriverPoolScreenState();
}

class _DriverPoolScreenState extends State<DriverPoolScreen> {
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  String? _error;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.realtime.events.listen((ev) {
      if (ev['type'] == 'request.new' || ev['type'] == 'booking.confirmed') {
        _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await widget.api.get('/api/pool');
      if (mounted) {
        setState(() {
          _requests = (res is List ? res : []).whereType<Map<String, dynamic>>().toList();
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _accept(int reqId) async {
    try {
      await widget.api.post('/api/requests/$reqId/accept');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Booking confirmed! Open Ride tab.')),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _counter(Map<String, dynamic> r) async {
    final ctrl = TextEditingController(text: (r['suggested_fare'] ?? r['offered_fare']).toString());
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Counter-Bid'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Counter Amount (BDT)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final amt = int.tryParse(ctrl.text.trim());
              if (amt == null) return;
              try {
                await widget.api.post('/api/requests/${r['id']}/bids', body: {'amount': amt});
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Counter-bid sent to passenger.')),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: const Text('Send Bid'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final pins = _requests
        .where((r) => r['pickup'] is Map)
        .map((r) {
          final p = r['pickup'] as Map;
          return MapPin(
            point: LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()),
            kind: 'pickup',
            label: '${p['name'] ?? 'Pickup'}: ${formatBdt(r['offered_fare'] as num?)}',
          );
        })
        .toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HiwaysMap(pins: pins, height: 200),
          const SizedBox(height: 12),
          if (_error != null)
            Card(
              color: HiwaysColors.clay100,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, style: const TextStyle(color: HiwaysColors.clay500)),
              ),
            ),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_requests.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No open requests for your vehicle class right now. New requests appear live.'),
              ),
            )
          else
            for (final r in _requests)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${(r['pickup'] as Map?)?['name'] ?? 'Pickup'} → ${(r['dropoff'] as Map?)?['name'] ?? 'Drop-off'}',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              formatBdt(r['offered_fare'] as num?),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${r['distance_km']} km · ${r['seats']} seat(s) · ${r['trip_mode'] ?? 'shared'} · fair ${formatBdt(r['suggested_fare'] as num?)}',
                          style: const TextStyle(fontSize: 12, color: HiwaysColors.moss600),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => _accept((r['id'] as num).toInt()),
                                child: Text(t('accept')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _counter(r),
                                child: Text(t('counter')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
