import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiways_core/hiways_core.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Map-first Rider Active screen:
/// - Smoothly gliding live vehicle marker driven by WS `ride.location` pings
/// - 4-digit Pickup PIN card protected by Android `FLAG_SECURE`
/// - Co-rider trust preview (first name, gender, rating only)
/// - Incoming counter-bids (Accept / Reject), Share Live Trip link, Chat, Time-Boxed Call, SOS
class RiderActiveScreen extends StatefulWidget {
  const RiderActiveScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.realtime,
    required this.i18n,
    required this.offlineQueue,
    required this.onGoBook,
  });

  final ApiClient api;
  final AuthController auth;
  final RealtimeService realtime;
  final AppI18n i18n;
  final GpsPingQueue offlineQueue;
  final VoidCallback onGoBook;

  @override
  State<RiderActiveScreen> createState() => _RiderActiveScreenState();
}

class _RiderActiveScreenState extends State<RiderActiveScreen> {
  final ValueNotifier<LatLng?> _driverMarker = ValueNotifier<LatLng?>(null);
  StreamSubscription<RealtimeEvent>? _wsSub;

  List<Map<String, dynamic>> _openRequests = const [];
  final Map<int, List<Map<String, dynamic>>> _bidsByRequest = {};
  Map<String, dynamic>? _activeBooking;

  bool _loading = true;
  bool _securePinActive = false;
  String? _error;
  String? _reminderBanner;

  @override
  void initState() {
    super.initState();
    _load();
    widget.realtime.addResyncListener(_resyncOnReconnect);
    _wsSub = widget.realtime.events.listen(_handleWsEvent);
  }

  @override
  void dispose() {
    if (_securePinActive) {
      ScreenSecurity.setSecure(false);
    }
    widget.realtime.removeResyncListener(_resyncOnReconnect);
    _wsSub?.cancel();
    _driverMarker.dispose();
    super.dispose();
  }

  Future<void> _resyncOnReconnect() => _load(silent: true);

  void _handleWsEvent(RealtimeEvent ev) {
    switch (ev.type) {
      case HiwaysWsEvent.rideLocation:
        final lat = (ev.payload['lat'] as num?)?.toDouble();
        final lng = (ev.payload['lng'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          _driverMarker.value = LatLng(lat, lng);
        }
        break;
      case HiwaysWsEvent.bookingReminder:
        if (mounted) {
          setState(() {
            _reminderBanner =
                (ev.payload['message'] ?? 'Upcoming intercity pickup reminder!')
                    .toString();
          });
        }
        break;
      case HiwaysWsEvent.walletCredited:
        if (mounted) {
          final amt = (ev.payload['amount'] as num?)?.toInt() ?? 0;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Shared ride savings +${HiwaysFormat.bdt(amt)} credited to your Rider Wallet!',
              ),
            ),
          );
        }
        _load(silent: true);
        break;
      case HiwaysWsEvent.bidCountered:
      case HiwaysWsEvent.bidWithdrawn:
      case HiwaysWsEvent.quorumReached:
      case HiwaysWsEvent.bookingConfirmed:
      case HiwaysWsEvent.bookingPickedup:
      case HiwaysWsEvent.rideStarted:
      case HiwaysWsEvent.rideRouteUpdated:
      case HiwaysWsEvent.bookingCompleted:
      case HiwaysWsEvent.bookingCancelled:
        _load(silent: true);
        break;
      default:
        break;
    }
  }

  void _syncPinSecurity(bool hasVisiblePin) {
    if (_securePinActive == hasVisiblePin) return;
    _securePinActive = hasVisiblePin;
    ScreenSecurity.setSecure(hasVisiblePin);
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
        widget.api.myBookings(),
        widget.api.myRequests(status: 'open'),
      ]);
      final bookings = results[0];
      final openReqs = results[1];

      Map<String, dynamic>? active;
      for (final b in bookings) {
        final st = (b['status'] ?? '').toString();
        if (st == 'onboard' || st == 'confirmed') {
          active = b;
          break;
        }
      }

      final bidsMap = <int, List<Map<String, dynamic>>>{};
      for (final r in openReqs) {
        final reqId = (r['id'] as num).toInt();
        try {
          bidsMap[reqId] = await widget.api.requestBids(reqId);
        } catch (_) {}
      }

      final rideLoc = active?['ride']?['location'] as Map?;
      if (rideLoc != null && rideLoc['lat'] != null && rideLoc['lng'] != null) {
        _driverMarker.value = LatLng(
          (rideLoc['lat'] as num).toDouble(),
          (rideLoc['lng'] as num).toDouble(),
        );
      }

      final showPin = active != null &&
          active['status'] == 'confirmed' &&
          active['pickup_pin'] != null;
      _syncPinSecurity(showPin);

      if (!mounted) return;
      setState(() {
        _activeBooking = active;
        _openRequests = openReqs;
        _bidsByRequest
          ..clear()
          ..addAll(bidsMap);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _callDriver(int bookingId) async {
    try {
      final contact = await widget.api.getBookingContact(bookingId);
      final phone = contact['phone']?.toString();
      if (phone == null || phone.isEmpty || contact['masked'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Phone number is time-boxed and currently masked.'),
            ),
          );
        }
        return;
      }
      await launchUrl(Uri(scheme: 'tel', path: phone));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _shareLiveTrip(Map<String, dynamic> booking) async {
    final token = booking['share_token']?.toString();
    if (token == null || token.isEmpty) return;
    final url = '${widget.api.baseUrl}/track/$token';
    await Share.share(
      'Track my live HiWayS by QASAS intercity trip: $url',
      subject: 'HiWayS Live Trip Tracking',
    );
  }

  Future<void> _acceptBid(int bidId) async {
    try {
      await widget.api.acceptCounterBid(bidId);
      HiwaysMotion.confirmImpact();
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _rejectBid(int bidId) async {
    try {
      await widget.api.rejectCounterBid(bidId);
      await _load(silent: true);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _cancelActiveBooking(int bookingId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Booking?'),
        content: Text(widget.i18n.t('active.graceNote')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Trip'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: HiwaysColors.clay500),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.cancelBooking(bookingId);
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  LatLng? _pointOf(Map? m) {
    if (m == null || m['lat'] == null || m['lng'] == null) return null;
    return LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final active = _activeBooking;
    final pickup = _pointOf(
      (active?['pickup'] ??
          (_openRequests.isNotEmpty ? _openRequests.first['pickup'] : null)) as Map?,
    );
    final dropoff = _pointOf(
      (active?['dropoff'] ??
          (_openRequests.isNotEmpty ? _openRequests.first['dropoff'] : null)) as Map?,
    );

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: HiwaysMap(
              pickup: pickup,
              dropoff: dropoff,
              liveVehicleNotifier: _driverMarker,
              bottomOverlayPadding: 300,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Hero(
                          tag: 'active_status_pill',
                          child: Material(
                            color: Colors.transparent,
                            child: HiwaysBadge(
                              label: active != null
                                  ? i18n.statusLabel(
                                      (active['status'] ?? 'confirmed')
                                          .toString(),
                                    )
                                  : 'Live Requests (${_openRequests.length})',
                              icon: Icons.sensors_rounded,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (active != null)
                          FilledButton.icon(
                            onPressed: () => showSosEmergencyDialog(
                              context: context,
                              api: widget.api,
                              i18n: i18n,
                              bookingId: (active['id'] as num).toInt(),
                              rideId: (active['ride_id'] as num?)?.toInt(),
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
                    if (_reminderBanner != null) ...[
                      const SizedBox(height: 8),
                      HiwaysOfflineBanner(message: _reminderBanner!),
                    ],
                  ],
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.54,
            minChildSize: 0.24,
            maxChildSize: 0.88,
            snap: true,
            snapSizes: const [0.24, 0.54, 0.88],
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
                      else if (active != null)
                        ..._buildActiveBookingSection(active, i18n)
                      else if (_openRequests.isNotEmpty)
                        ..._buildOpenRequestsSection(i18n)
                      else
                        HiwaysEmptyState(
                          icon: Icons.directions_car_outlined,
                          title: 'No active intercity trip',
                          subtitle:
                              'Post a Shared Pool or Full-Car Private request to start receiving verified driver bids.',
                          actionLabel: 'Book a Trip',
                          onAction: widget.onGoBook,
                        ),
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

  List<Widget> _buildActiveBookingSection(
    Map<String, dynamic> b,
    AppI18n i18n,
  ) {
    final bookingId = (b['id'] as num).toInt();
    final driver = b['driver'] as Map? ?? const {};
    final vehicle = driver['vehicle'] as Map? ?? const {};
    final coRiders = (b['co_riders'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];
    final pin = b['pickup_pin']?.toString();
    final status = (b['status'] ?? '').toString();

    return [
      if (status == 'confirmed' && pin != null && pin.isNotEmpty) ...[
        HiwaysCard(
          color: HiwaysColors.moss900,
          borderColor: HiwaysColors.moss900,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i18n.t('active.pickupPin'),
                      style: const TextStyle(
                        color: HiwaysColors.moss200,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      i18n.t('active.pinHint'),
                      style: const TextStyle(
                        color: HiwaysColors.moss100,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: HiwaysColors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  pin,
                  style: HiwaysFormat.tabularStyle(
                    const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                      color: HiwaysColors.moss950,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],

      // Driver & Vehicle Card
      HiwaysCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: HiwaysColors.moss100,
                  child: const Icon(Icons.person_rounded,
                      color: HiwaysColors.moss900),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            (driver['first_name'] ?? 'Verified Driver')
                                .toString(),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (driver['verified'] == true) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.verified_rounded,
                                size: 17, color: HiwaysColors.moss700),
                          ],
                        ],
                      ),
                      Text(
                        '${vehicle['model'] ?? i18n.vehicleLabel((vehicle['category'] ?? 'sedan').toString())} · ${vehicle['plate'] ?? ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      HiwaysFormat.bdt((b['agreed_fare'] as num?) ?? 0),
                      style: HiwaysFormat.tabularStyle(
                        Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      'Max cap',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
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
                        size: 18),
                    label: Text(i18n.t('active.chat')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _callDriver(bookingId),
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: Text(i18n.t('active.call')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _shareLiveTrip(b),
                    icon: const Icon(Icons.share_location_rounded, size: 18),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),

      // Co-Rider Trust Preview
      if (coRiders.isNotEmpty) ...[
        HiwaysCard(
          color: HiwaysColors.moss50,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                i18n.t('active.coRiders'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final cr in coRiders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.person_outline_rounded,
                          size: 18, color: HiwaysColors.moss700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${cr['first_name'] ?? 'Passenger'} · ${(cr['gender'] ?? 'Verified').toString()}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (cr['rating'] != null)
                        HiwaysBadge(
                          label: '★ ${cr['rating']}',
                          tone: HiwaysBadgeTone.sand,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],

      if (status == 'confirmed')
        OutlinedButton.icon(
          onPressed: () => _cancelActiveBooking(bookingId),
          style: OutlinedButton.styleFrom(
            foregroundColor: HiwaysColors.clay500,
            side: const BorderSide(color: HiwaysColors.clay500),
          ),
          icon: const Icon(Icons.cancel_outlined),
          label: Text(i18n.t('active.cancelTrip')),
        ),
    ];
  }

  List<Widget> _buildOpenRequestsSection(AppI18n i18n) {
    return [
      Text(
        'Open Ride Requests',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 10),
      for (final r in _openRequests) ...[
        _openRequestCard(r, i18n),
        const SizedBox(height: 12),
      ],
    ];
  }

  Widget _openRequestCard(Map<String, dynamic> r, AppI18n i18n) {
    final reqId = (r['id'] as num).toInt();
    final bids = (_bidsByRequest[reqId] ?? const [])
        .where((b) => b['status'] == 'pending')
        .toList();
    final pickup = r['pickup'] as Map? ?? const {};
    final drop = r['dropoff'] as Map? ?? const {};

    return HiwaysCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HiwaysBadge(
                label: i18n.t('mode.${r['trip_mode'] ?? 'shared'}'),
              ),
              const SizedBox(width: 6),
              HiwaysBadge(
                label: i18n.vehicleLabel((r['category'] ?? 'sedan').toString()),
                tone: HiwaysBadgeTone.neutral,
              ),
              const Spacer(),
              Text(
                HiwaysFormat.bdt((r['offered_fare'] as num?) ?? 0),
                style: HiwaysFormat.tabularStyle(
                  Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${pickup['name'] ?? 'Pickup'} → ${drop['name'] ?? 'Drop-off'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            'Expires ${HiwaysFormat.bstDateTime(r['expires_at']?.toString())}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (bids.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(),
            ),
            Text(
              i18n.t('active.incomingBids'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final bid in bids)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: HiwaysColors.sand100,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${bid['driver']?['first_name'] ?? 'Driver'} · ${bid['driver']?['vehicle']?['model'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          HiwaysFormat.bdt((bid['amount'] as num?) ?? 0),
                          style: HiwaysFormat.tabularStyle(
                            Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                _rejectBid((bid['id'] as num).toInt()),
                            child: Text(i18n.t('active.rejectBid')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: HiwaysPrimaryButton(
                            label: i18n.t('active.acceptBid'),
                            onPressed: () =>
                                _acceptBid((bid['id'] as num).toInt()),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                await widget.api.cancelRequest(reqId);
                await _load();
              },
              style: TextButton.styleFrom(foregroundColor: HiwaysColors.clay500),
              child: Text(i18n.t('active.cancelTrip')),
            ),
          ),
        ],
      ),
    );
  }
}
