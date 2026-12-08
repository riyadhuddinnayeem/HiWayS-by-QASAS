import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

/// Map-first Driver Passenger Pool screen with Corridor / Radius / Mode / Co-rider filters,
/// Accept Offer, Counter-Bid (max 3 pending), and Mandatory Verification Gate handling.
class DriverPoolScreen extends StatefulWidget {
  const DriverPoolScreen({
    super.key,
    required this.api,
    required this.realtime,
    required this.i18n,
    required this.onOpenVerification,
    required this.onBookingConfirmed,
  });

  final ApiClient api;
  final RealtimeService realtime;
  final AppI18n i18n;
  final VoidCallback onOpenVerification;
  final VoidCallback onBookingConfirmed;

  @override
  State<DriverPoolScreen> createState() => _DriverPoolScreenState();
}

class _DriverPoolScreenState extends State<DriverPoolScreen> {
  StreamSubscription<RealtimeEvent>? _wsSub;

  List<Map<String, dynamic>> _requests = const [];
  List<Map<String, dynamic>> _myBids = const [];
  List<Map<String, dynamic>> _corridors = const [];
  Map<String, dynamic>? _verification;
  Map<String, dynamic>? _selected;

  int? _corridorId;
  String? _tripModeFilter;
  String? _poolPrefFilter;
  String _sort = 'newest';
  bool _nearMe = false;
  static const double _radiusKm = 40;
  LatLng? _myGps;

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _wsSub = widget.realtime.events.listen((ev) {
      if (ev.type == HiwaysWsEvent.requestNew ||
          ev.type == HiwaysWsEvent.requestCancelled ||
          ev.type == HiwaysWsEvent.bidRejected ||
          ev.type == HiwaysWsEvent.bookingConfirmed) {
        _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        widget.api.getPool(
          corridorId: _corridorId,
          nearLat: _nearMe ? _myGps?.latitude : null,
          nearLng: _nearMe ? _myGps?.longitude : null,
          radiusKm: _nearMe ? _radiusKm : null,
          sort: _sort,
          tripMode: _tripModeFilter,
          poolPreference: _poolPrefFilter,
        ),
        widget.api.myBids(),
        widget.api.listCorridors(),
        widget.api.getMyVerification(),
      ]);
      if (!mounted) return;
      final reqs = results[0] as List<Map<String, dynamic>>;
      setState(() {
        _requests = reqs;
        _myBids = results[1] as List<Map<String, dynamic>>;
        _corridors = results[2] as List<Map<String, dynamic>>;
        _verification = results[3] as Map<String, dynamic>?;
        _selected = reqs.isNotEmpty ? reqs.first : null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleNearMe() async {
    if (_nearMe) {
      setState(() => _nearMe = false);
      await _load();
      return;
    }
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      setState(() {
        _myGps = LatLng(pos.latitude, pos.longitude);
        _nearMe = true;
      });
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enable GPS to filter by radius.')),
        );
      }
    }
  }

  Future<void> _acceptOffer(Map<String, dynamic> req) async {
    try {
      await widget.api.acceptRequestOffer((req['id'] as num).toInt());
      HiwaysMotion.confirmImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking confirmed! Opening Active Ride.')),
      );
      widget.onBookingConfirmed();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isVerificationRequired) {
        widget.onOpenVerification();
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _sendCounterBid(Map<String, dynamic> req) async {
    final offered = (req['offered_fare'] as num?)?.toInt() ?? 1000;
    final ctrl = TextEditingController(
      text: '${HiwaysFormat.roundTo5(offered + 100)}',
    );
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.i18n.t('driver.counterBid')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Passenger offered ${HiwaysFormat.bdt(offered)}. Propose 1 counter-bid (৳5 step):',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Counter amount (BDT)',
                prefixText: '৳ ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final raw = int.tryParse(ctrl.text.trim());
              if (raw != null && raw > 0) {
                Navigator.of(ctx).pop(HiwaysFormat.roundTo5(raw));
              }
            },
            child: const Text('Send Bid'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null) return;

    try {
      await widget.api.sendCounterBid((req['id'] as num).toInt(), amount);
      HiwaysMotion.confirmImpact();
      await _load(silent: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isVerificationRequired) widget.onOpenVerification();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  LatLng? _pointOf(Map<String, dynamic>? m) {
    if (m == null || m['lat'] == null || m['lng'] == null) return null;
    return LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final verified = _verification?['status'] == 'approved';
    final pendingBids =
        _myBids.where((b) => b['status'] == 'pending').toList();

    final selPickup = _pointOf(_selected?['pickup'] as Map<String, dynamic>?);
    final selDrop = _pointOf(_selected?['dropoff'] as Map<String, dynamic>?);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: HiwaysMap(
              pickup: selPickup,
              dropoff: selDrop,
              bottomOverlayPadding: 310,
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.62,
            minChildSize: 0.25,
            maxChildSize: 0.92,
            snap: true,
            snapSizes: const [0.25, 0.62, 0.92],
            builder: (ctx, scrollCtrl) {
              return Container(
                decoration: const BoxDecoration(
                  color: HiwaysColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x22141D16),
                      blurRadius: 18,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: CustomScrollView(
                  controller: scrollCtrl,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 40,
                                height: 4,
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: HiwaysColors.moss200,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Passenger Pool (${_requests.length})',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                HiwaysBadge(
                                  label: 'Bids: ${pendingBids.length}/3',
                                  tone: pendingBids.length >= 3
                                      ? HiwaysBadgeTone.sand
                                      : HiwaysBadgeTone.moss,
                                ),
                                IconButton(
                                  onPressed: _load,
                                  icon: const Icon(Icons.refresh_rounded),
                                ),
                              ],
                            ),
                            if (!verified) ...[
                              const SizedBox(height: 8),
                              HiwaysCard(
                                color: HiwaysColors.clay100,
                                borderColor: const Color(0xFFF1C9BF),
                                padding: const EdgeInsets.all(12),
                                onTap: widget.onOpenVerification,
                                child: Row(
                                  children: [
                                    const Icon(Icons.verified_user_outlined,
                                        color: HiwaysColors.clay500),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        i18n.t('driver.verifyBanner'),
                                        style: const TextStyle(
                                          color: HiwaysColors.clay500,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded,
                                        color: HiwaysColors.clay500),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 40,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  FilterChip(
                                    label: Text(_nearMe
                                        ? 'Near Me (${_radiusKm.round()}km)'
                                        : 'Near Me'),
                                    selected: _nearMe,
                                    onSelected: (_) => _toggleNearMe(),
                                  ),
                                  const SizedBox(width: 8),
                                  for (final c in _corridors) ...[
                                    ChoiceChip(
                                      label: Text((c['name'] ?? 'Corridor')
                                          .toString()),
                                      selected: _corridorId == c['id'],
                                      onSelected: (v) {
                                        setState(() => _corridorId =
                                            v ? (c['id'] as num).toInt() : null);
                                        _load();
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  ChoiceChip(
                                    label: Text(i18n.t('mode.shared')),
                                    selected: _tripModeFilter == 'shared',
                                    onSelected: (v) {
                                      setState(() => _tripModeFilter =
                                          v ? 'shared' : null);
                                      _load();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  ChoiceChip(
                                    label: Text(i18n.t('mode.private_full')),
                                    selected: _tripModeFilter == 'private_full',
                                    onSelected: (v) {
                                      setState(() => _tripModeFilter =
                                          v ? 'private_full' : null);
                                      _load();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  ChoiceChip(
                                    label: Text(i18n.t('comfort.women_only')),
                                    selected: _poolPrefFilter == 'women_only',
                                    onSelected: (v) {
                                      setState(() => _poolPrefFilter =
                                          v ? 'women_only' : null);
                                      _load();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  ActionChip(
                                    label: Text(
                                      _sort == 'newest'
                                          ? 'Sort: Newest'
                                          : 'Sort: Soonest',
                                    ),
                                    onPressed: () {
                                      setState(() => _sort =
                                          _sort == 'newest'
                                              ? 'pickup'
                                              : 'newest');
                                      _load();
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (pendingBids.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 42,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: pendingBids.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, idx) {
                                    final b = pendingBids[idx];
                                    return InputChip(
                                      label: Text(
                                        'Req #${b['request_id']}: ${HiwaysFormat.bdt((b['amount'] as num?) ?? 0)}',
                                        style: HiwaysFormat.tabularStyle(null),
                                      ),
                                      onDeleted: () async {
                                        await widget.api.withdrawBid(
                                          (b['id'] as num).toInt(),
                                        );
                                        await _load(silent: true);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_loading)
                      const SliverToBoxAdapter(
                        child: HiwaysListSkeleton(itemCount: 3),
                      )
                    else if (_error != null)
                      SliverToBoxAdapter(
                        child: HiwaysErrorState(
                          message: _error!,
                          onRetry: _load,
                        ),
                      )
                    else if (_requests.isEmpty)
                      const SliverToBoxAdapter(
                        child: HiwaysEmptyState(
                          icon: Icons.radar_rounded,
                          title: 'No matching pool requests',
                          subtitle:
                              'Widen your corridor filter or wait for live highway requests.',
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        sliver: SliverList.separated(
                          itemCount: _requests.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, idx) {
                            final r = _requests[idx];
                            final pickup = r['pickup'] as Map? ?? const {};
                            final drop = r['dropoff'] as Map? ?? const {};
                            final offered =
                                (r['offered_fare'] as num?)?.toInt() ?? 0;
                            final dist = (r['distance_km'] as num?) ?? 0;
                            final isSelected = _selected?['id'] == r['id'];

                            return HiwaysCard(
                              borderColor: isSelected
                                  ? HiwaysColors.moss700
                                  : HiwaysColors.moss200,
                              onTap: () => setState(() => _selected = r),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      HiwaysBadge(
                                        label: i18n.t(
                                          'mode.${r['trip_mode'] ?? 'shared'}',
                                        ),
                                        tone: r['trip_mode'] == 'private_full'
                                            ? HiwaysBadgeTone.sand
                                            : HiwaysBadgeTone.moss,
                                      ),
                                      const SizedBox(width: 6),
                                      HiwaysBadge(
                                        label:
                                            '${r['seats'] ?? 1} seat · ${HiwaysFormat.km(dist)}',
                                        tone: HiwaysBadgeTone.neutral,
                                      ),
                                      const Spacer(),
                                      Text(
                                        HiwaysFormat.bdt(offered),
                                        style: HiwaysFormat.tabularStyle(
                                          Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '${pickup['name'] ?? 'Pickup'} → ${drop['name'] ?? 'Drop-off'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${r['passenger']?['first_name'] ?? 'Rider'} · Luggage: ${r['luggage'] ?? 'none'} · ${r['ac_preferred'] == true ? 'AC' : 'Non-AC'} · ${(r['payment_method'] ?? 'cash').toString().toUpperCase()}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: (!verified ||
                                                  pendingBids.length >= 3)
                                              ? null
                                              : () => _sendCounterBid(r),
                                          child: Text(
                                            i18n.t('driver.counterBid'),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: HiwaysPrimaryButton(
                                          label: i18n.t('driver.acceptOffer'),
                                          onPressed: !verified
                                              ? null
                                              : () => _acceptOffer(r),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
