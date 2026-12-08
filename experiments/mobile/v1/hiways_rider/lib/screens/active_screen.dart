import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

class RiderActiveScreen extends StatefulWidget {
  const RiderActiveScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.realtime,
    required this.i18n,
  });

  final AuthController auth;
  final HiwaysApiClient api;
  final RealtimeService realtime;
  final HiwaysI18n i18n;

  @override
  State<RiderActiveScreen> createState() => _RiderActiveScreenState();
}

class _RiderActiveScreenState extends State<RiderActiveScreen> {
  List<Map<String, dynamic>> _requests = [];
  Map<int, List<Map<String, dynamic>>> _bidsByReq = {};
  List<Map<String, dynamic>> _bookings = [];
  bool _loading = true;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    ScreenPrivacy.setSecure(true);
    _load();
    _sub = widget.realtime.events.listen((_) => _load(silent: true));
  }

  @override
  void dispose() {
    ScreenPrivacy.setSecure(false);
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final reqs = await widget.api.get('/api/requests/mine');
      final bks = await widget.api.get('/api/bookings/mine');
      final openReqs = (reqs is List ? reqs : [])
          .whereType<Map<String, dynamic>>()
          .where((r) => r['status'] == 'open')
          .toList();

      final bidsMap = <int, List<Map<String, dynamic>>>{};
      for (final r in openReqs) {
        final id = (r['id'] as num).toInt();
        try {
          final bs = await widget.api.get('/api/requests/$id/bids');
          bidsMap[id] = (bs is List ? bs : [])
              .whereType<Map<String, dynamic>>()
              .where((b) => b['status'] == 'pending')
              .toList();
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _requests = openReqs;
        _bidsByReq = bidsMap;
        _bookings = (bks is List ? bks : [])
            .whereType<Map<String, dynamic>>()
            .where((b) => const {'confirmed', 'onboard'}.contains(b['status']))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _bidAction(int bidId, String action) async {
    try {
      await widget.api.post('/api/bids/$bidId/$action');
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _cancelBooking(int bookingId) async {
    try {
      await widget.api.post('/api/bookings/$bookingId/cancel');
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.i18n.t;
    final myId = (widget.auth.user?['id'] as num?)?.toInt() ?? 0;

    if (_loading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_bookings.isEmpty && _requests.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No active rides or open requests. Use Book to request a trip.'),
              ),
            ),
          for (final b in _bookings) ...[
            _buildBookingCard(b, myId, t),
            const SizedBox(height: 12),
          ],
          for (final r in _requests) ...[
            _buildOpenRequestCard(r, t),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> b, int myId, String Function(String) t) {
    final bid = (b['id'] as num).toInt();
    final ride = b['ride'] as Map<String, dynamic>?;
    final rideId = (ride?['id'] as num?)?.toInt() ?? (b['ride_id'] as num?)?.toInt();
    final driver = b['driver'] as Map<String, dynamic>?;
    final pin = b['pickup_pin']?.toString();
    final shareToken = b['share_token']?.toString();
    final pickup = b['pickup'] as Map<String, dynamic>?;
    final dropoff = b['dropoff'] as Map<String, dynamic>?;
    final liveLoc = rideId != null ? widget.realtime.rideLocations[rideId] : null;

    final pins = <MapPin>[
      if (pickup != null)
        MapPin(
          point: LatLng((pickup['lat'] as num).toDouble(), (pickup['lng'] as num).toDouble()),
          kind: 'pickup',
          label: 'Pickup',
        ),
      if (dropoff != null)
        MapPin(
          point: LatLng((dropoff['lat'] as num).toDouble(), (dropoff['lng'] as num).toDouble()),
          kind: 'dropoff',
          label: 'Drop-off',
        ),
      if (liveLoc != null)
        MapPin(
          point: LatLng(liveLoc['lat']!, liveLoc['lng']!),
          kind: 'car',
          label: 'Driver',
        ),
    ];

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
                  '${driver?['first_name'] ?? 'Driver'} · ${b['status'].toString().toUpperCase()}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                Text(
                  formatBdt(b['agreed_fare'] as num?),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
              ],
            ),
            if (pin != null && b['status'] == 'confirmed') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: HiwaysColors.moss900,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(t('pickup_pin'), style: const TextStyle(color: Colors.white70)),
                    Text(
                      pin,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (pins.isNotEmpty) ...[
              const SizedBox(height: 10),
              HiwaysMap(
                pins: pins,
                polyline: (ride?['route_polyline'] is List)
                    ? (ride!['route_polyline'] as List)
                        .whereType<List>()
                        .where((p) => p.length >= 2 && p[0] is num && p[1] is num)
                        .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
                        .toList()
                    : const [],
                height: 190,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => BookingChatSheet(
                      bookingId: bid,
                      peerName: driver?['first_name']?.toString() ?? 'Driver',
                      currentUserId: myId,
                      api: widget.api,
                      realtime: widget.realtime,
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: Text(t('chat')),
                ),
                if (shareToken != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      final url = '${widget.api.baseUrl}/track/$shareToken';
                      Clipboard.setData(ClipboardData(text: url));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Live tracking link copied!')),
                      );
                    },
                    icon: const Icon(Icons.share_location, size: 16),
                    label: Text(t('share_trip')),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HiwaysColors.clay500,
                    side: const BorderSide(color: HiwaysColors.clay500),
                  ),
                  onPressed: () => showSosDialog(
                    context,
                    api: widget.api,
                    rideId: rideId,
                    bookingId: bid,
                  ),
                  icon: const Icon(Icons.emergency, size: 16),
                  label: Text(t('sos')),
                ),
                if (b['status'] == 'confirmed')
                  TextButton(
                    onPressed: () => _cancelBooking(bid),
                    child: const Text('Cancel', style: TextStyle(color: HiwaysColors.clay500)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenRequestCard(Map<String, dynamic> r, String Function(String) t) {
    final id = (r['id'] as num).toInt();
    final bids = _bidsByReq[id] ?? const [];
    final pName = (r['pickup'] as Map?)?['name'] ?? 'Pickup';
    final dName = (r['dropoff'] as Map?)?['name'] ?? 'Drop-off';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text('$pName → $dName', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                Text(formatBdt(r['offered_fare'] as num?), style: const TextStyle(fontWeight: FontWeight.w900)),
              ],
            ),
            Text(
              '${r['category']} · ${r['seats']} seat(s) · ${r['distance_km']} km',
              style: const TextStyle(fontSize: 12, color: HiwaysColors.moss600),
            ),
            const Divider(height: 18),
            if (bids.isEmpty)
              const Text('Waiting for verified drivers to bid...', style: TextStyle(fontSize: 13))
            else
              for (final b in bids)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${(b['driver'] as Map?)?['first_name'] ?? 'Driver'} · ${formatBdt(b['amount'] as num?)}'),
                  subtitle: Text((b['driver'] as Map?)?['verified'] == true ? 'Verified Driver' : 'Driver'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _bidAction((b['id'] as num).toInt(), 'reject'),
                        child: Text(t('reject')),
                      ),
                      ElevatedButton(
                        onPressed: () => _bidAction((b['id'] as num).toInt(), 'accept'),
                        child: Text(t('accept')),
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
