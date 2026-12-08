import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

class DriverActiveRideScreen extends StatefulWidget {
  const DriverActiveRideScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.realtime,
    required this.gpsQueue,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final RealtimeService realtime;
  final OfflineGpsQueue gpsQueue;
  final HiwaysI18n i18n;

  @override
  State<DriverActiveRideScreen> createState() => _DriverActiveRideScreenState();
}

class _DriverActiveRideScreenState extends State<DriverActiveRideScreen> {
  List<Map<String, dynamic>> _rides = [];
  final Map<int, List<RouteOption>> _routesByRide = {};
  final Map<int, int> _selectedRouteByRide = {};
  bool _switchingRoute = false;
  bool _loading = true;
  bool _gpsOn = false;
  StreamSubscription<Position>? _gpsSub;
  StreamSubscription? _wsSub;

  @override
  void initState() {
    super.initState();
    _load();
    _wsSub = widget.realtime.events.listen((_) => _load(silent: true));
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await widget.api.get('/api/rides');
      if (mounted) {
        final list = (res is List ? res : []).whereType<Map<String, dynamic>>().toList();
        setState(() {
          _rides = list;
          _loading = false;
        });
        for (final ride in list) {
          final rid = (ride['id'] as num).toInt();
          if (_routesByRide.containsKey(rid)) continue;
          final bookings = (ride['bookings'] is List ? ride['bookings'] as List : [])
              .whereType<Map<String, dynamic>>()
              .toList();
          if (bookings.isEmpty) continue;
          final first = bookings.first;
          final p = first['pickup'] as Map<String, dynamic>?;
          final d = first['dropoff'] as Map<String, dynamic>?;
          if (p == null || d == null) continue;
          try {
            final preview = await widget.api.post(
              '/api/routes/preview',
              body: {
                'pickup': {'lat': p['lat'], 'lng': p['lng']},
                'dropoff': {'lat': d['lat'], 'lng': d['lng']},
                'alternatives': 3,
              },
            );
            if (mounted && preview is Map<String, dynamic> && preview['routes'] is List) {
              setState(() {
                _routesByRide[rid] = (preview['routes'] as List)
                    .whereType<Map<String, dynamic>>()
                    .map(RouteOption.fromJson)
                    .toList();
                _selectedRouteByRide[rid] ??= 0;
              });
            }
          } catch (_) {}
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _switchRoute(int rideId, int routeIdx) async {
    final alts = _routesByRide[rideId] ?? const [];
    final chosen = alts.where((r) => r.index == routeIdx).firstOrNull;
    if (chosen == null || chosen.points.length < 2) return;
    setState(() {
      _selectedRouteByRide[rideId] = routeIdx;
      _switchingRoute = true;
    });
    try {
      await widget.api.put(
        '/api/rides/$rideId/route',
        body: {
          'polyline': chosen.points.map((pt) => [pt.latitude, pt.longitude]).toList(),
          'distance_km': chosen.distanceKm,
          'duration_min': chosen.durationMin,
          'summary': chosen.summary,
          'route_index': chosen.index,
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Route updated: ${chosen.summary} (${formatRouteDuration(chosen.durationMin)})')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _switchingRoute = false);
    }
  }

  Future<void> _toggleGps(int rideId) async {
    if (_gpsOn) {
      await _gpsSub?.cancel();
      setState(() => _gpsOn = false);
      return;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permission required to share live GPS.')),
        );
      }
      return;
    }
    setState(() => _gpsOn = true);
    _gpsSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
      ),
    ).listen((pos) {
      widget.gpsQueue.sendOrQueue(
        widget.api,
        rideId: rideId,
        lat: pos.latitude,
        lng: pos.longitude,
      );
    });
  }

  Future<void> _pickupWithPin(int rideId, int bookingId) async {
    final pinCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify 4-Digit Pickup PIN'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(hintText: 'Ask passenger for 4-digit PIN'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await widget.api.post(
                  '/api/rides/$rideId/bookings/$bookingId/pickup',
                  body: {'pin': pinCtrl.text.trim()},
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _load();
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: const Text('Confirm Pickup'),
          ),
        ],
      ),
    );
    pinCtrl.dispose();
  }

  Future<void> _dropoff(int rideId, int bookingId) async {
    try {
      final res = await widget.api.post('/api/rides/$rideId/bookings/$bookingId/dropoff', body: {});
      if (mounted && res is Map<String, dynamic>) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dropped off! Final Win-Win fare: ${formatBdt(res['final_fare'] as num?)}')),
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
    final myId = (widget.auth.user?['id'] as num?)?.toInt() ?? 0;
    if (_loading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: _rides.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: const [Text('No active or upcoming rides. Accept a request from Pool.')],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _rides.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final ride = _rides[i];
                final rideId = (ride['id'] as num).toInt();
                final bookings = (ride['bookings'] is List ? ride['bookings'] as List : [])
                    .whereType<Map<String, dynamic>>()
                    .toList();
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Ride #$rideId · ${ride['status'].toString().toUpperCase()}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                            Text('${ride['seats_taken']}/${ride['seats_capacity']} seats'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if ((_routesByRide[rideId] ?? const []).isNotEmpty) ...[
                          HiwaysMap(
                            pins: [
                              for (final b in bookings) ...[
                                if (b['pickup'] is Map)
                                  MapPin(
                                    point: LatLng(
                                      ((b['pickup'] as Map)['lat'] as num).toDouble(),
                                      ((b['pickup'] as Map)['lng'] as num).toDouble(),
                                    ),
                                    kind: 'pickup',
                                    label: 'Pickup',
                                  ),
                                if (b['dropoff'] is Map)
                                  MapPin(
                                    point: LatLng(
                                      ((b['dropoff'] as Map)['lat'] as num).toDouble(),
                                      ((b['dropoff'] as Map)['lng'] as num).toDouble(),
                                    ),
                                    kind: 'dropoff',
                                    label: 'Drop-off',
                                  ),
                              ],
                            ],
                            routes: _routesByRide[rideId] ?? const [],
                            selectedRouteIndex: _selectedRouteByRide[rideId] ?? 0,
                            onSelectRoute: _switchingRoute ? null : (idx) => _switchRoute(rideId, idx),
                            height: 220,
                          ),
                          if ((_routesByRide[rideId]?.length ?? 0) > 1) ...[
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final r in _routesByRide[rideId]!) ...[
                                    ChoiceChip(
                                      selected: r.index == (_selectedRouteByRide[rideId] ?? 0),
                                      onSelected: _switchingRoute ? null : (_) => _switchRoute(rideId, r.index),
                                      label: Text(
                                        '${formatRouteDuration(r.durationMin)} · ${r.distanceKm.round()} km',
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
                          const SizedBox(height: 10),
                        ],
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (ride['status'] == 'open')
                              ElevatedButton(
                                onPressed: () async {
                                  await widget.api.post('/api/rides/$rideId/start');
                                  await _load();
                                },
                                child: const Text('Start Ride'),
                              ),
                            OutlinedButton.icon(
                              onPressed: () => _toggleGps(rideId),
                              icon: Icon(_gpsOn ? Icons.gps_fixed : Icons.gps_not_fixed, size: 16),
                              label: Text(_gpsOn ? 'GPS Sharing ON' : 'Share GPS'),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                try {
                                  await widget.api.post('/api/rides/$rideId/complete');
                                  await _load();
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                                  }
                                }
                              },
                              child: const Text('Finish Ride'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: HiwaysColors.clay500,
                                side: const BorderSide(color: HiwaysColors.clay500),
                              ),
                              onPressed: () => showSosDialog(context, api: widget.api, rideId: rideId),
                              icon: const Icon(Icons.emergency, size: 16),
                              label: const Text('SOS'),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        for (final b in bookings) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${(b['passenger'] as Map?)?['first_name'] ?? 'Passenger'} · ${b['seats']} seat(s)',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text('${b['status']} · Agreed ${formatBdt(b['agreed_fare'] as num?)}'),
                            trailing: Wrap(
                              spacing: 6,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.chat_bubble_outline),
                                  onPressed: () => showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => BookingChatSheet(
                                      bookingId: (b['id'] as num).toInt(),
                                      peerName: (b['passenger'] as Map?)?['first_name']?.toString() ?? 'Passenger',
                                      currentUserId: myId,
                                      api: widget.api,
                                      realtime: widget.realtime,
                                    ),
                                  ),
                                ),
                                if (b['status'] == 'confirmed')
                                  ElevatedButton(
                                    onPressed: () => _pickupWithPin(rideId, (b['id'] as num).toInt()),
                                    child: const Text('PIN Pickup'),
                                  ),
                                if (b['status'] == 'onboard')
                                  ElevatedButton(
                                    onPressed: () => _dropoff(rideId, (b['id'] as num).toInt()),
                                    child: const Text('Drop Off'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
