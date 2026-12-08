import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Map-first Driver Active Ride Console:
/// - Background/foreground GPS tracking + SQLite `GpsPingQueue` offline dead-zone queue
/// - Start Ride, Verify 4-digit Pickup PIN modal, Complete Drop-off (HiWayS-WWS receipt),
///   No-Show cancel, Complete Ride, In-App Chat, Time-Boxed Call, and SOS Emergency button.
class DriverActiveRideScreen extends StatefulWidget {
  const DriverActiveRideScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.realtime,
    required this.i18n,
    required this.offlineQueue,
    required this.onGoPool,
  });

  final ApiClient api;
  final AuthController auth;
  final RealtimeService realtime;
  final AppI18n i18n;
  final GpsPingQueue offlineQueue;
  final VoidCallback onGoPool;

  @override
  State<DriverActiveRideScreen> createState() => _DriverActiveRideScreenState();
}

class _DriverActiveRideScreenState extends State<DriverActiveRideScreen> {
  final ValueNotifier<LatLng?> _myPos = ValueNotifier<LatLng?>(null);
  StreamSubscription<Position>? _gpsSub;
  StreamSubscription<RealtimeEvent>? _wsSub;
  DateTime _lastPingSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, dynamic>? _ride;
  List<RouteOption> _routes = const [];
  int _selectedRouteIndex = 0;
  int? _routesLoadedForRideId;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    widget.realtime.addResyncListener(_flushAndReload);
    _wsSub = widget.realtime.events.listen((ev) {
      if (ev.type == HiwaysWsEvent.bookingConfirmed ||
          ev.type == HiwaysWsEvent.bookingCancelled ||
          ev.type == HiwaysWsEvent.quorumReached ||
          ev.type == HiwaysWsEvent.bookingCompleted) {
        _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    widget.realtime.removeResyncListener(_flushAndReload);
    _wsSub?.cancel();
    _stopGpsStream();
    _myPos.dispose();
    super.dispose();
  }

  Future<void> _flushAndReload() async {
    await widget.offlineQueue.flushPings(widget.api.sendRideLocation);
    await _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final ride = await widget.api.getActiveRide();
      await widget.offlineQueue.refreshCount();
      if (!mounted) return;
      setState(() => _ride = ride);

      final loc = ride?['location'] as Map?;
      if (loc != null && loc['lat'] != null && loc['lng'] != null) {
        _myPos.value = LatLng(
          (loc['lat'] as num).toDouble(),
          (loc['lng'] as num).toDouble(),
        );
      }

      if (ride != null && ride['status'] == 'in_progress') {
        await _startGpsStream((ride['id'] as num).toInt());
      } else {
        await _stopGpsStream();
      }
      if (ride != null) {
        final rid = (ride['id'] as num).toInt();
        if (_routesLoadedForRideId != rid) {
          _loadRouteAlternatives(ride);
        }
      } else if (_routes.isNotEmpty) {
        setState(() {
          _routes = const [];
          _routesLoadedForRideId = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startGpsStream(int rideId) async {
    if (_gpsSub != null) return;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }

      final LocationSettings settings;
      if (!kIsWeb && Platform.isAndroid) {
        settings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
          intervalDuration: const Duration(seconds: 4),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'HiWayS Driver — Active Highway Trip',
            notificationText:
                'Sharing live highway location with onboard passengers.',
            enableWakeLock: true,
          ),
        );
      } else if (!kIsWeb && Platform.isIOS) {
        settings = AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
          activityType: ActivityType.automotiveNavigation,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
        );
      } else {
        settings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
        );
      }

      _gpsSub = Geolocator.getPositionStream(locationSettings: settings).listen(
        (pos) async {
          _myPos.value = LatLng(pos.latitude, pos.longitude);
          final now = DateTime.now();
          if (now.difference(_lastPingSentAt).inSeconds < 3) return;
          _lastPingSentAt = now;

          try {
            await widget.offlineQueue.flushPings(widget.api.sendRideLocation);
            await widget.api.sendRideLocation(rideId, pos.latitude, pos.longitude);
          } catch (_) {
            // Highway cellular dead zone -> persist to SQLite queue for auto-flush.
            await widget.offlineQueue.enqueuePing(
              rideId: rideId,
              lat: pos.latitude,
              lng: pos.longitude,
            );
          }
        },
      );
    } catch (_) {}
  }

  Future<void> _stopGpsStream() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
  }

  Future<void> _loadRouteAlternatives(Map<String, dynamic> ride) async {
    final rid = (ride['id'] as num).toInt();
    final bookings = (ride['bookings'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];
    if (bookings.isEmpty) return;
    final p = bookings.first['pickup'] as Map?;
    final d = bookings.last['dropoff'] as Map?;
    if (p?['lat'] == null ||
        p?['lng'] == null ||
        d?['lat'] == null ||
        d?['lng'] == null) {
      return;
    }
    _routesLoadedForRideId = rid;
    try {
      final res = await widget.api.previewRoutes(
        pickup: {'lat': p!['lat'], 'lng': p['lng']},
        dropoff: {'lat': d!['lat'], 'lng': d['lng']},
      );
      if (!mounted) return;
      final parsed = (res['routes'] is List)
          ? (res['routes'] as List)
              .whereType<Map>()
              .map((e) => RouteOption.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const <RouteOption>[];
      setState(() {
        _routes = parsed;
        _selectedRouteIndex = 0;
      });
    } catch (_) {}
  }

  Future<void> _switchRoute(int rideId, int routeIdx) async {
    final chosen = _routes.where((r) => r.index == routeIdx).firstOrNull;
    if (chosen == null || chosen.points.length < 2) return;
    setState(() => _selectedRouteIndex = routeIdx);
    try {
      await widget.api.switchRideRoute(
        rideId,
        polyline: chosen.points
            .map((pt) => <double>[pt.latitude, pt.longitude])
            .toList(),
        distanceKm: chosen.distanceKm,
        durationMin: chosen.durationMin,
        summary: chosen.summary,
        routeIndex: chosen.index,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Route updated: ${chosen.summary} (${formatRouteDuration(chosen.durationMin)})',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _startRide(int rideId) async {
    setState(() => _busy = true);
    try {
      await widget.api.startRide(rideId);
      HiwaysMotion.confirmImpact();
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPickupPin(int rideId, int bookingId) async {
    final ctrl = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.i18n.t('driver.enterPin')),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '4-digit passenger Pickup PIN',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Verify & Board'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (pin == null || pin.length < 4) return;

    try {
      await widget.api.pickupBooking(rideId, bookingId, pin);
      HiwaysMotion.confirmImpact();
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _dropoffPassenger(int rideId, int bookingId) async {
    final pos = _myPos.value;
    try {
      await widget.api.dropoffBooking(
        rideId,
        bookingId,
        lat: pos?.latitude,
        lng: pos?.longitude,
      );
      HiwaysMotion.confirmImpact();
      await _load();
      if (!mounted) return;
      await showDigitalReceiptSheet(
        context: context,
        bookingId: bookingId,
        api: widget.api,
        i18n: widget.i18n,
        driverView: true,
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _completeRide(int rideId) async {
    setState(() => _busy = true);
    try {
      await widget.offlineQueue.flushPings(widget.api.sendRideLocation);
      await widget.api.completeRide(rideId);
      HiwaysMotion.confirmImpact();
      await _stopGpsStream();
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _callPassenger(int bookingId) async {
    try {
      final contact = await widget.api.getBookingContact(bookingId);
      final phone = contact['phone']?.toString();
      if (phone != null && phone.isNotEmpty && contact['masked'] != true) {
        await launchUrl(Uri(scheme: 'tel', path: phone));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final ride = _ride;
    final bookings = (ride?['bookings'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];

    LatLng? firstPickup;
    LatLng? lastDrop;
    if (bookings.isNotEmpty) {
      final p = bookings.first['pickup'] as Map?;
      final d = bookings.last['dropoff'] as Map?;
      if (p?['lat'] != null && p?['lng'] != null) {
        firstPickup =
            LatLng((p!['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
      }
      if (d?['lat'] != null && d?['lng'] != null) {
        lastDrop =
            LatLng((d!['lat'] as num).toDouble(), (d['lng'] as num).toDouble());
      }
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: HiwaysMap(
              pickup: firstPickup,
              dropoff: lastDrop,
              routePoints: _routes.isEmpty
                  ? parseRoutePolyline(ride?['route_polyline'])
                  : const [],
              routes: _routes,
              selectedRouteIndex: _selectedRouteIndex,
              onSelectRoute: ride == null
                  ? null
                  : (idx) => _switchRoute((ride['id'] as num).toInt(), idx),
              liveVehicleNotifier: _myPos,
              bottomOverlayPadding: 310,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  ListenableBuilder(
                    listenable: widget.offlineQueue,
                    builder: (_, __) {
                      final count = widget.offlineQueue.pendingCount;
                      if (count == 0) return const SizedBox.shrink();
                      return HiwaysOfflineBanner(
                        message: i18n.t(
                          'driver.offlineQueue',
                          {'count': count},
                        ),
                      );
                    },
                  ),
                  if (ride != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                      child: Row(
                        children: [
                          HiwaysBadge(
                            label:
                                'Ride #${ride['id']} · ${ride['odometer_km'] ?? 0} km',
                            icon: Icons.speed_rounded,
                          ),
                          const Spacer(),
                          FilledButton.icon(
                            onPressed: () => showSosEmergencyDialog(
                              context: context,
                              api: widget.api,
                              i18n: i18n,
                              rideId: (ride['id'] as num).toInt(),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: HiwaysColors.clay500,
                              minimumSize: const Size(84, 42),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                            ),
                            icon: const Icon(Icons.emergency_rounded, size: 18),
                            label: Text(i18n.t('active.sos')),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.56,
            minChildSize: 0.25,
            maxChildSize: 0.90,
            snap: true,
            snapSizes: const [0.25, 0.56, 0.90],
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
                child: RefreshIndicator(
                  onRefresh: _load,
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
                      if (_loading)
                        const HiwaysListSkeleton(itemCount: 2)
                      else if (_error != null)
                        HiwaysErrorState(message: _error!, onRetry: _load)
                      else if (ride == null)
                        HiwaysEmptyState(
                          icon: Icons.directions_car_filled_outlined,
                          title: 'No active highway ride',
                          subtitle:
                              'Accept a passenger offer or send a counter-bid in the Pool tab.',
                          actionLabel: 'Browse Pool',
                          onAction: widget.onGoPool,
                        )
                      else
                        ..._buildRideConsole(ride, bookings, i18n),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRideConsole(
    Map<String, dynamic> ride,
    List<Map<String, dynamic>> bookings,
    AppI18n i18n,
  ) {
    final rideId = (ride['id'] as num).toInt();
    final status = (ride['status'] ?? 'waiting').toString();
    final hasUnfinished = bookings.any(
      (b) => b['status'] == 'confirmed' || b['status'] == 'onboard',
    );

    return [
      Row(
        children: [
          HiwaysBadge(
            label: i18n.statusLabel(status),
            tone: status == 'in_progress'
                ? HiwaysBadgeTone.moss
                : HiwaysBadgeTone.sand,
          ),
          const SizedBox(width: 8),
          HiwaysBadge(
            label:
                '${ride['seats_taken'] ?? 0}/${ride['seats_capacity'] ?? 4} seats',
            tone: HiwaysBadgeTone.neutral,
          ),
          if (ride['is_locked'] == true) ...[
            const SizedBox(width: 8),
            const HiwaysBadge(
              label: 'Full-Car Locked',
              tone: HiwaysBadgeTone.sand,
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      if (status == 'waiting')
        HiwaysPrimaryButton(
          label: i18n.t('driver.startRide'),
          icon: Icons.play_arrow_rounded,
          loading: _busy,
          onPressed: () => _startRide(rideId),
        )
      else if (status == 'in_progress' && !hasUnfinished)
        HiwaysPrimaryButton(
          label: i18n.t('driver.completeRide'),
          icon: Icons.check_circle_outline_rounded,
          loading: _busy,
          onPressed: () => _completeRide(rideId),
        ),
      const SizedBox(height: 16),
      Text(
        'Passenger Manifest (${bookings.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 10),
      for (final b in bookings) ...[
        _passengerCard(rideId, b, status, i18n),
        const SizedBox(height: 10),
      ],
    ];
  }

  Widget _passengerCard(
    int rideId,
    Map<String, dynamic> b,
    String rideStatus,
    AppI18n i18n,
  ) {
    final bookingId = (b['id'] as num).toInt();
    final bStatus = (b['status'] ?? '').toString();
    final passenger = b['passenger'] as Map? ?? const {};

    return HiwaysCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${passenger['first_name'] ?? 'Passenger'} · ${b['seats'] ?? 1} seat(s)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              HiwaysBadge(
                label: i18n.statusLabel(bStatus),
                tone: bStatus == 'onboard'
                    ? HiwaysBadgeTone.moss
                    : HiwaysBadgeTone.sand,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Agreed: ${HiwaysFormat.bdt((b['agreed_fare'] as num?) ?? 0)} · ${HiwaysFormat.km((b['contracted_km'] as num?) ?? 0)} · ${(b['payment_method'] ?? 'cash').toString().toUpperCase()}',
            style: HiwaysFormat.tabularStyle(
              Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          if (bStatus == 'confirmed' || bStatus == 'onboard')
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showBookingChatSheet(
                      context: context,
                      bookingId: bookingId,
                      currentUserId: widget.auth.user?.id ?? 0,
                      api: widget.api,
                      realtime: widget.realtime,
                      i18n: i18n,
                      offlineQueue: widget.offlineQueue,
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded,
                        size: 17),
                    label: Text(i18n.t('active.chat')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _callPassenger(bookingId),
                    icon: const Icon(Icons.call_outlined, size: 17),
                    label: Text(i18n.t('active.call')),
                  ),
                ),
              ],
            ),
          if (bStatus == 'confirmed') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: HiwaysColors.clay500,
                      side: const BorderSide(color: HiwaysColors.clay500),
                    ),
                    onPressed: () async {
                      await widget.api.driverCancelBooking(rideId, bookingId);
                      await _load();
                    },
                    child: Text(i18n.t('driver.noShow')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: HiwaysPrimaryButton(
                    label: i18n.t('driver.enterPin'),
                    onPressed: rideStatus == 'in_progress'
                        ? () => _verifyPickupPin(rideId, bookingId)
                        : null,
                  ),
                ),
              ],
            ),
          ] else if (bStatus == 'onboard') ...[
            const SizedBox(height: 8),
            HiwaysPrimaryButton(
              label: i18n.t('driver.dropoff'),
              icon: Icons.flag_outlined,
              onPressed: () => _dropoffPassenger(rideId, bookingId),
            ),
          ] else if (bStatus == 'completed') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => showDigitalReceiptSheet(
                context: context,
                bookingId: bookingId,
                api: widget.api,
                i18n: i18n,
                driverView: true,
              ),
              icon: const Icon(Icons.receipt_long_rounded, size: 17),
              label: Text(i18n.t('receipt.title')),
            ),
          ],
        ],
      ),
    );
  }
}
