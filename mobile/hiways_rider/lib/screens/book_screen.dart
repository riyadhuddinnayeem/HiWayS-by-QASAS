import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';

/// Map-first Rider Booking screen supporting Intercity Shared Pool, Quorum Pool,
/// and Full-Car Private hire with live 7-Factor BD-DPM dynamic pricing.
class RiderBookScreen extends StatefulWidget {
  const RiderBookScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.i18n,
    required this.onRequestPosted,
  });

  final ApiClient api;
  final AuthController auth;
  final AppI18n i18n;
  final VoidCallback onRequestPosted;

  @override
  State<RiderBookScreen> createState() => _RiderBookScreenState();
}

class _RiderBookScreenState extends State<RiderBookScreen> {
  BdPlace _pickup = BdGeo.majorHubs[0]; // Dhaka — Uttara / Abdullahpur
  BdPlace _dropoff = BdGeo.majorHubs[22]; // Chattogram — GEC Circle

  String _tripMode = 'shared'; // shared | private_full
  String _category = 'sedan';
  int _seats = 1;
  String _luggage = 'small';
  bool _acPreferred = true;
  String _poolPref = 'any';
  String _paymentMethod = 'cash';
  bool _isQuorumPool = false;
  DateTime? _scheduledBst;

  Map<String, dynamic>? _estimate;
  List<LatLng> _routePoints = const [];
  List<RouteOption> _routes = const [];
  int _selectedRouteIndex = 0;
  String? _tollAdvisory;
  int _offeredFare = 2500;
  bool _estimating = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchEstimate();
  }

  Future<void> _fetchEstimate() async {
    setState(() {
      _estimating = true;
      _error = null;
    });
    try {
      final routeFuture = widget.api
          .previewRoutes(
            pickup: _pickup.toApiJson(),
            dropoff: _dropoff.toApiJson(),
          )
          .catchError((_) => <String, dynamic>{});
      final res = await widget.api.dynamicFareEstimate(
        category: _category,
        pickup: _pickup.toApiJson(),
        dropoff: _dropoff.toApiJson(),
        tripMode: _tripMode,
        pickupTimeIso: _scheduledBst?.toUtc().toIso8601String(),
      );
      final routeRes = await routeFuture;
      if (!mounted) return;
      final parsedRoutes = (routeRes['routes'] is List)
          ? (routeRes['routes'] as List)
              .whereType<Map>()
              .map((e) => RouteOption.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <RouteOption>[];
      final suggested = (res['suggested_fare'] as num?)?.toInt() ?? 1500;
      final poly = parseRoutePolyline(res['route_polyline']);
      final tolls = BdGeo.detectTollCrossings(_pickup.latLng, _dropoff.latLng);
      setState(() {
        _estimate = res;
        _routes = parsedRoutes;
        _selectedRouteIndex = 0;
        _routePoints =
            parsedRoutes.isNotEmpty ? parsedRoutes.first.points : poly;
        _offeredFare = HiwaysFormat.roundTo5(suggested);
        _tollAdvisory = res['toll_advisory']?.toString() ??
            (parsedRoutes.isNotEmpty ? parsedRoutes.first.tollAdvisory : null) ??
            (tolls.isNotEmpty
                ? 'Route crosses ${tolls.join(', ')} — bid is all-inclusive'
                : null);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      // Offline / fallback estimate so UI remains responsive on highway dead zones.
      final distKm = BdGeo.estimatedRoadKm(_pickup.latLng, _dropoff.latLng);
      final spec = BdGeo.vehicleByKey(_category);
      final suggested = HiwaysFormat.roundTo5(distKm * spec.fareMid);
      final tolls = BdGeo.detectTollCrossings(_pickup.latLng, _dropoff.latLng);
      setState(() {
        _estimate = {
          'distance_km': double.parse(distKm.toStringAsFixed(1)),
          'duration_min': (distKm / 55.0 * 60.0).round(),
          'base_fare': suggested,
          'multiplier': 1.0,
          'surge_cap': 1.75,
          'surge_cap_applied': false,
          'factors': const [],
          'suggested_fare': suggested,
          'driver_floor': HiwaysFormat.roundTo5(suggested * 0.85),
          'bid_min': HiwaysFormat.roundTo5(suggested * 0.85),
          'bid_max': HiwaysFormat.roundTo5(suggested * 2.0),
          'estimated_shared_fare_low': HiwaysFormat.roundTo5(suggested * 0.55),
          'estimated_shared_fare_high': HiwaysFormat.roundTo5(suggested * 0.60),
        };
        _routePoints = [_pickup.latLng, _dropoff.latLng];
        _offeredFare = suggested;
        _tollAdvisory = tolls.isNotEmpty
            ? 'Route crosses ${tolls.join(', ')} — bid is all-inclusive'
            : null;
        _error = e.isOffline ? widget.i18n.t('common.offline') : e.message;
      });
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Future<void> _pickPlace(bool isPickup) async {
    final chosen = await showBdLocationPicker(
      context: context,
      api: widget.api,
      i18n: widget.i18n,
      title: isPickup
          ? widget.i18n.t('book.pickup')
          : widget.i18n.t('book.dropoff'),
      initial: isPickup ? _pickup : _dropoff,
    );
    if (chosen == null) return;
    setState(() {
      if (isPickup) {
        _pickup = chosen;
      } else {
        _dropoff = chosen;
      }
    });
    await _fetchEstimate();
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledBst ?? now.add(const Duration(hours: 3)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _scheduledBst ?? now.add(const Duration(hours: 3)),
      ),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledBst = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
    await _fetchEstimate();
  }

  void _showFactorBreakdown() {
    final est = _estimate;
    if (est == null) return;
    final factors = (est['factors'] as List?) ?? const [];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.i18n.t('book.factorBreakdown'),
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                  ),
                  HiwaysBadge(
                    label: '${est['multiplier'] ?? 1.0}x',
                    tone: est['surge_cap_applied'] == true
                        ? HiwaysBadgeTone.sand
                        : HiwaysBadgeTone.moss,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _kv(
                'Base Distance Fare',
                HiwaysFormat.bdt((est['base_fare'] as num?) ?? 0),
              ),
              _kv(
                'Driver Floor / Min Bid',
                HiwaysFormat.bdt((est['bid_min'] as num?) ?? 0),
              ),
              _kv(
                'Hard Surge Cap',
                '${est['surge_cap'] ?? 1.75}x${est['is_eid_peak'] == true ? ' (Eid Peak)' : ''}',
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(),
              ),
              if (factors.isEmpty)
                const Text(
                  'Normal highway conditions — 1.00x base rate active across all 7 BD-DPM signals.',
                  style: TextStyle(color: HiwaysColors.moss700),
                )
              else
                for (final f in factors.whereType<Map>())
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            (f['label'] ?? f['factor'] ?? 'Signal').toString(),
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        Text(
                          '${((f['delta'] as num?) ?? 0) >= 0 ? '+' : ''}${(((f['delta'] as num?) ?? 0) * 100).round()}%',
                          style: HiwaysFormat.tabularStyle(
                            const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: HiwaysColors.moss900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(k)),
          Text(
            v,
            style: HiwaysFormat.tabularStyle(
              const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitRequest() async {
    final est = _estimate;
    final bidMin = (est?['bid_min'] as num?)?.toInt() ?? 100;
    final bidMax = (est?['bid_max'] as num?)?.toInt() ?? 500000;
    if (_offeredFare < bidMin || _offeredFare > bidMax) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.t('book.bidGuardrail', {
              'min': HiwaysFormat.bdt(bidMin),
              'max': HiwaysFormat.bdt(bidMax),
            }),
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final spec = BdGeo.vehicleByKey(_category);
      final useQuorum =
          _tripMode == 'shared' && spec.supportsQuorumPool && _isQuorumPool;
      final seatBid = useQuorum
          ? HiwaysFormat.roundTo5(_offeredFare / _seats.clamp(1, spec.seatsMax))
          : null;

      await widget.api.createRideRequest({
        'category': _category,
        'seats': _tripMode == 'private_full' ? spec.seatsMax : _seats,
        'pickup': _pickup.toApiJson(),
        'dropoff': _dropoff.toApiJson(),
        'offered_fare': HiwaysFormat.roundTo5(_offeredFare),
        if (est?['distance_km'] != null) 'distance_km': est!['distance_km'],
        if (_scheduledBst != null)
          'pickup_time': _scheduledBst!.toUtc().toIso8601String(),
        'trip_mode': _tripMode,
        'luggage': _luggage,
        'ac_preferred': _acPreferred,
        'pool_preference': _tripMode == 'shared' ? _poolPref : 'any',
        'payment_method': _paymentMethod,
        'is_quorum_pool': useQuorum,
        if (seatBid != null) 'seat_bid_amount': seatBid,
      });

      HiwaysMotion.confirmImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ride request live in Passenger Pool!'),
        ),
      );
      widget.onRequestPosted();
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
    final user = widget.auth.user;
    final spec = BdGeo.vehicleByKey(_category);
    final est = _estimate;
    final bidMin = (est?['bid_min'] as num?)?.toInt() ?? 100;
    final bidMax = (est?['bid_max'] as num?)?.toInt() ?? 100000;
    final distKm = (est?['distance_km'] as num?)?.toDouble();
    final durMin = (est?['duration_min'] as num?)?.toDouble();
    final sharedLow = (est?['estimated_shared_fare_low'] as num?)?.toInt();
    final sharedHigh = (est?['estimated_shared_fare_high'] as num?)?.toInt();

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: HiwaysMap(
              pickup: _pickup.latLng,
              dropoff: _dropoff.latLng,
              routePoints: _routes.isEmpty ? _routePoints : const [],
              routes: _routes,
              selectedRouteIndex: _selectedRouteIndex,
              onSelectRoute: (idx) {
                HiwaysMotion.tapSelection();
                setState(() => _selectedRouteIndex = idx);
              },
              tollAdvisory: _tollAdvisory,
              bottomOverlayPadding: 280,
            ),
          ),
          if (_error != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: HiwaysOfflineBanner(message: _error!),
              ),
            ),
          DraggableScrollableSheet(
            initialChildSize: 0.56,
            minChildSize: 0.24,
            maxChildSize: 0.90,
            snap: true,
            snapSizes: const [0.24, 0.56, 0.90],
            builder: (ctx, scrollCtrl) {
              return Container(
                decoration: const BoxDecoration(
                  color: HiwaysColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x22141D16),
                      blurRadius: 20,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: HiwaysColors.moss200,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    if (user != null && user.hasCooldown) ...[
                      HiwaysCard(
                        color: HiwaysColors.clay100,
                        borderColor: const Color(0xFFF1C9BF),
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          i18n.t('active.cooldownBanner', {
                            'until': HiwaysFormat.bstDateTime(
                              user.cooldownUntil?.toIso8601String(),
                            ),
                          }),
                          style: const TextStyle(
                            color: HiwaysColors.clay500,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Trip Mode Toggle (Shared Pool vs Full-Car Private)
                    if (_routes.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final r in _routes) ...[
                              ChoiceChip(
                                selected: r.index == _selectedRouteIndex,
                                onSelected: (_) {
                                  HiwaysMotion.tapSelection();
                                  setState(() => _selectedRouteIndex = r.index);
                                },
                                label: Text(
                                  '${formatRouteDuration(r.durationMin)} · ${r.distanceKm.round()} km${r.isFastest ? ' ★' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'shared',
                          icon: const Icon(Icons.groups_outlined, size: 18),
                          label: Text(i18n.t('mode.shared')),
                        ),
                        ButtonSegment(
                          value: 'private_full',
                          icon: const Icon(Icons.directions_car_outlined,
                              size: 18),
                          label: Text(i18n.t('mode.private_full')),
                        ),
                      ],
                      selected: {_tripMode},
                      onSelectionChanged: (s) {
                        HiwaysMotion.tapSelection();
                        setState(() => _tripMode = s.first);
                        _fetchEstimate();
                      },
                    ),
                    const SizedBox(height: 14),

                    // Pickup & Dropoff Pickers
                    HiwaysCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      color: HiwaysColors.moss50,
                      child: Column(
                        children: [
                          _routeRow(
                            icon: Icons.trip_origin_rounded,
                            iconColor: HiwaysColors.moss900,
                            label: i18n.t('book.pickup'),
                            value: _pickup.name,
                            onTap: () => _pickPlace(true),
                          ),
                          const Divider(),
                          _routeRow(
                            icon: Icons.flag_rounded,
                            iconColor: HiwaysColors.clay500,
                            label: i18n.t('book.dropoff'),
                            value: _dropoff.name,
                            onTap: () => _pickPlace(false),
                            trailing: IconButton(
                              tooltip: 'Swap',
                              onPressed: () {
                                HiwaysMotion.tapSelection();
                                setState(() {
                                  final tmp = _pickup;
                                  _pickup = _dropoff;
                                  _dropoff = tmp;
                                });
                                _fetchEstimate();
                              },
                              icon: const Icon(Icons.swap_vert_rounded),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 6 Bangladesh Vehicle Classes
                    SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: BdGeo.vehicleClasses.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final v = BdGeo.vehicleClasses[idx];
                          final selected = v.key == _category;
                          return Hero(
                            tag: 'vehicle_${v.key}',
                            child: Material(
                              color: selected
                                  ? HiwaysColors.moss900
                                  : HiwaysColors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: selected
                                      ? HiwaysColors.moss900
                                      : HiwaysColors.moss200,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  HiwaysMotion.tapSelection();
                                  setState(() {
                                    _category = v.key;
                                    if (_seats > v.seatsMax) _seats = v.seatsMax;
                                    _isQuorumPool = v.supportsQuorumPool;
                                  });
                                  _fetchEstimate();
                                },
                                child: SizedBox(
                                  width: 142,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                i18n.vehicleLabel(v.key),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                  color: selected
                                                      ? HiwaysColors.white
                                                      : HiwaysColors.moss950,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '${v.seatsMax}p',
                                              style: HiwaysFormat.tabularStyle(
                                                TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: selected
                                                      ? HiwaysColors.moss200
                                                      : HiwaysColors.moss600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          v.examples,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: selected
                                                ? HiwaysColors.moss200
                                                : HiwaysColors.moss600,
                                          ),
                                        ),
                                        Text(
                                          '৳${v.fareMin}–${v.fareMax}/km',
                                          style: HiwaysFormat.tabularStyle(
                                            TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: selected
                                                  ? HiwaysColors.sand100
                                                  : HiwaysColors.moss700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Dynamic 7-Factor Estimate Summary + Dual Shared Estimate
                    if (_estimating)
                      const HiwaysShimmerBox(height: 92)
                    else if (est != null)
                      HiwaysCard(
                        color: HiwaysColors.moss50,
                        onTap: _showFactorBreakdown,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (distKm != null)
                                  HiwaysBadge(
                                    label:
                                        '${HiwaysFormat.km(distKm)} · ${HiwaysFormat.minutes(durMin ?? 0)}',
                                  ),
                                const SizedBox(width: 8),
                                HiwaysBadge(
                                  label: '${est['multiplier'] ?? 1.0}x BD-DPM',
                                  tone: est['surge_cap_applied'] == true
                                      ? HiwaysBadgeTone.sand
                                      : HiwaysBadgeTone.neutral,
                                ),
                                const Spacer(),
                                const Icon(Icons.info_outline_rounded,
                                    size: 18, color: HiwaysColors.moss700),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        i18n.t('book.maxSoloBid'),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: HiwaysColors.moss700,
                                        ),
                                      ),
                                      Text(
                                        HiwaysFormat.bdt(_offeredFare),
                                        style: HiwaysFormat.tabularStyle(
                                          Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_tripMode == 'shared' &&
                                    sharedLow != null &&
                                    sharedHigh != null)
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          i18n.t('book.estShared'),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: HiwaysColors.moss700,
                                          ),
                                        ),
                                        Text(
                                          '${HiwaysFormat.bdt(sharedLow)}–${HiwaysFormat.bdt(sharedHigh)}',
                                          style: HiwaysFormat.tabularStyle(
                                            const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                              color: HiwaysColors.moss700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),

                    // Bid Stepper (৳5 step guardrails)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i18n.t('book.yourOffer'),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                'Floor ${HiwaysFormat.bdt(bidMin)} · Max ${HiwaysFormat.bdt(bidMax)}',
                                style: HiwaysFormat.tabularStyle(
                                  Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton.outlined(
                          onPressed: _offeredFare - 50 >= bidMin
                              ? () => setState(() => _offeredFare -= 50)
                              : null,
                          icon: const Icon(Icons.remove_rounded),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            HiwaysFormat.bdt(_offeredFare),
                            style: HiwaysFormat.tabularStyle(
                              Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                        IconButton.outlined(
                          onPressed: _offeredFare + 50 <= bidMax
                              ? () => setState(() => _offeredFare += 50)
                              : null,
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Comfort & Trust Options
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_tripMode == 'shared')
                          ActionChip(
                            avatar: const Icon(Icons.event_seat_outlined,
                                size: 17),
                            label: Text('${i18n.t('comfort.seats')}: $_seats'),
                            onPressed: () {
                              setState(() {
                                _seats = _seats >= spec.seatsMax ? 1 : _seats + 1;
                              });
                            },
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.luggage_outlined, size: 17),
                          label: Text(
                            '${i18n.t('comfort.luggage')}: ${_luggage.toUpperCase()}',
                          ),
                          onPressed: () {
                            const order = ['none', 'small', 'medium', 'large'];
                            final next =
                                order[(order.indexOf(_luggage) + 1) % order.length];
                            setState(() => _luggage = next);
                          },
                        ),
                        FilterChip(
                          label: Text(i18n.t('comfort.ac')),
                          selected: _acPreferred,
                          onSelected: (v) => setState(() => _acPreferred = v),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.schedule_rounded, size: 17),
                          label: Text(
                            _scheduledBst == null
                                ? i18n.t('comfort.asap')
                                : HiwaysFormat.bstDateTime(
                                    _scheduledBst!.toUtc().toIso8601String(),
                                  ),
                          ),
                          onPressed: _pickSchedule,
                        ),
                        if (_scheduledBst != null)
                          ActionChip(
                            label: const Text('Clear time'),
                            onPressed: () {
                              setState(() => _scheduledBst = null);
                              _fetchEstimate();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (_tripMode == 'shared') ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final p in ['any', 'women_only', 'family_only'])
                            ChoiceChip(
                              label: Text(i18n.t('comfort.$p')),
                              selected: _poolPref == p,
                              onSelected: (_) => setState(() => _poolPref = p),
                            ),
                        ],
                      ),
                      if (spec.supportsQuorumPool)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(i18n.t('book.quorumPool')),
                          value: _isQuorumPool,
                          onChanged: (v) => setState(() => _isQuorumPool = v),
                        ),
                      const SizedBox(height: 6),
                    ],

                    Row(
                      children: [
                        ChoiceChip(
                          label: Text(i18n.t('comfort.cash')),
                          selected: _paymentMethod == 'cash',
                          onSelected: (_) =>
                              setState(() => _paymentMethod = 'cash'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(i18n.t('comfort.online')),
                          selected: _paymentMethod == 'online',
                          onSelected: (_) =>
                              setState(() => _paymentMethod = 'online'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    HiwaysPrimaryButton(
                      label: i18n.t('book.postRequest'),
                      icon: Icons.send_rounded,
                      loading: _submitting,
                      onPressed: (user?.hasCooldown ?? false)
                          ? null
                          : _submitRequest,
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

  Widget _routeRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      color: HiwaysColors.moss600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }
}
