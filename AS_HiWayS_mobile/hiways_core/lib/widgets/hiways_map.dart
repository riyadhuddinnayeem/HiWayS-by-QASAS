import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/bd_places.dart';
import '../theme/hiways_theme.dart';

/// RepaintBoundary-isolated, 120 Hz-ready Bangladesh highway map with
/// smoothly tweened live vehicle marker (position + heading bearing).
class HiwaysMap extends StatefulWidget {
  const HiwaysMap({
    super.key,
    this.pickup,
    this.dropoff,
    this.routePoints = const <LatLng>[],
    this.waypoints = const <LatLng>[],
    this.liveVehicleNotifier,
    this.tollAdvisory,
    this.interactive = true,
    this.onTapMap,
    this.topOverlayPadding = 12,
    this.bottomOverlayPadding = 12,
  });

  final LatLng? pickup;
  final LatLng? dropoff;
  final List<LatLng> routePoints;
  final List<LatLng> waypoints;
  final ValueNotifier<LatLng?>? liveVehicleNotifier;
  final String? tollAdvisory;
  final bool interactive;
  final ValueChanged<LatLng>? onTapMap;
  final double topOverlayPadding;
  final double bottomOverlayPadding;

  @override
  State<HiwaysMap> createState() => _HiwaysMapState();
}

class _HiwaysMapState extends State<HiwaysMap>
    with SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _glideCtrl;

  LatLng? _fromVehicle;
  LatLng? _toVehicle;
  double _fromBearing = 0;
  double _toBearing = 0;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    _glideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _toVehicle = widget.liveVehicleNotifier?.value;
    _fromVehicle = _toVehicle;
    widget.liveVehicleNotifier?.addListener(_onVehicleMoved);
  }

  @override
  void didUpdateWidget(covariant HiwaysMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveVehicleNotifier != widget.liveVehicleNotifier) {
      oldWidget.liveVehicleNotifier?.removeListener(_onVehicleMoved);
      widget.liveVehicleNotifier?.addListener(_onVehicleMoved);
      _onVehicleMoved();
    }
    if (_mapReady &&
        (oldWidget.pickup != widget.pickup ||
            oldWidget.dropoff != widget.dropoff ||
            oldWidget.routePoints.length != widget.routePoints.length)) {
      _fitCamera();
    }
  }

  void _onVehicleMoved() {
    final next = widget.liveVehicleNotifier?.value;
    if (next == null) {
      if (_toVehicle != null && mounted) {
        setState(() {
          _fromVehicle = null;
          _toVehicle = null;
        });
      }
      return;
    }

    final current = _currentInterpolatedVehicle() ?? next;
    _fromVehicle = current;
    _toVehicle = next;
    _fromBearing = _currentInterpolatedBearing();
    if (BdGeo.haversineKm(
          current.latitude,
          current.longitude,
          next.latitude,
          next.longitude,
        ) >
        0.005) {
      _toBearing = BdGeo.bearingDegrees(current, next);
    }

    if (mounted) {
      _glideCtrl
        ..stop()
        ..reset()
        ..forward();
    }
  }

  LatLng? _currentInterpolatedVehicle() {
    final a = _fromVehicle;
    final b = _toVehicle;
    if (a == null && b == null) return null;
    if (a == null) return b;
    if (b == null) return a;
    final t = Curves.easeOutCubic.transform(_glideCtrl.value);
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  double _currentInterpolatedBearing() {
    var diff = (_toBearing - _fromBearing) % 360.0;
    if (diff > 180) diff -= 360;
    if (diff < -180) diff += 360;
    final t = Curves.easeOutCubic.transform(_glideCtrl.value);
    return (_fromBearing + diff * t + 360.0) % 360.0;
  }

  void _fitCamera() {
    final pts = <LatLng>[
      ...widget.routePoints,
      if (widget.pickup != null) widget.pickup!,
      if (widget.dropoff != null) widget.dropoff!,
      ...widget.waypoints,
      if (_toVehicle != null) _toVehicle!,
    ];
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _mapController.move(pts.first, 12.5);
      return;
    }
    try {
      final bounds = LatLngBounds.fromPoints(pts);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: EdgeInsets.fromLTRB(
            42,
            widget.topOverlayPadding + 48,
            42,
            widget.bottomOverlayPadding + 48,
          ),
          maxZoom: 14.5,
        ),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.liveVehicleNotifier?.removeListener(_onVehicleMoved);
    _glideCtrl.dispose();
    super.dispose();
  }

  List<LatLng> get _effectivePolyline {
    if (widget.routePoints.length >= 2) return widget.routePoints;
    if (widget.pickup != null && widget.dropoff != null) {
      return <LatLng>[
        widget.pickup!,
        ...widget.waypoints,
        widget.dropoff!,
      ];
    }
    return const <LatLng>[];
  }

  @override
  Widget build(BuildContext context) {
    final line = _effectivePolyline;
    final initialCenter = widget.pickup ??
        widget.dropoff ??
        _toVehicle ??
        BdGeo.bangladeshCenter;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: widget.pickup != null ? 10.5 : 7.0,
              minZoom: 6.0,
              maxZoom: 18.0,
              backgroundColor: HiwaysColors.moss100,
              interactionOptions: InteractionOptions(
                flags: widget.interactive
                    ? InteractiveFlag.all & ~InteractiveFlag.rotate
                    : InteractiveFlag.none,
              ),
              onMapReady: () {
                _mapReady = true;
                _fitCamera();
              },
              onTap: widget.onTapMap == null
                  ? null
                  : (_, latLng) => widget.onTapMap!(latLng),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.qasas.hiways.mobile',
                maxZoom: 19,
                keepBuffer: 2,
              ),
              if (line.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: line,
                      color: HiwaysColors.white.withValues(alpha: 0.85),
                      strokeWidth: 7.5,
                    ),
                    Polyline(
                      points: line,
                      color: HiwaysColors.moss700,
                      strokeWidth: 4.5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (widget.pickup != null)
                    Marker(
                      point: widget.pickup!,
                      width: 34,
                      height: 34,
                      child: const _MapPin(
                        color: HiwaysColors.moss900,
                        icon: Icons.trip_origin_rounded,
                      ),
                    ),
                  for (final wp in widget.waypoints)
                    Marker(
                      point: wp,
                      width: 24,
                      height: 24,
                      child: const _MapPin(
                        color: HiwaysColors.moss600,
                        icon: Icons.circle,
                        size: 22,
                        iconSize: 8,
                      ),
                    ),
                  if (widget.dropoff != null)
                    Marker(
                      point: widget.dropoff!,
                      width: 34,
                      height: 34,
                      child: const _MapPin(
                        color: HiwaysColors.clay500,
                        icon: Icons.flag_rounded,
                      ),
                    ),
                ],
              ),
              // Scoped rebuild ONLY for the smoothly gliding live vehicle marker.
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _glideCtrl,
                  builder: (_, __) {
                    final pos = _currentInterpolatedVehicle();
                    if (pos == null) return const SizedBox.shrink();
                    final rad = _currentInterpolatedBearing() * math.pi / 180.0;
                    return MarkerLayer(
                      markers: [
                        Marker(
                          point: pos,
                          width: 44,
                          height: 44,
                          child: Transform.rotate(
                            angle: rad,
                            child: Container(
                              decoration: BoxDecoration(
                                color: HiwaysColors.moss950,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: HiwaysColors.white,
                                  width: 2.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x33141D16),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.navigation_rounded,
                                color: HiwaysColors.sand100,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          if (widget.tollAdvisory != null && widget.tollAdvisory!.isNotEmpty)
            Positioned(
              top: widget.topOverlayPadding,
              left: 14,
              right: 14,
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: HiwaysColors.sand100,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE6D9AE)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x18141D16),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.toll_rounded,
                          size: 16,
                          color: Color(0xFF6B5B23),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            widget.tollAdvisory!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF6B5B23),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({
    required this.color,
    required this.icon,
    this.size = 32,
    this.iconSize = 17,
  });

  final Color color;
  final IconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: HiwaysColors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33141D16),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, color: HiwaysColors.white, size: iconSize),
    );
  }
}

/// Converts backend `[[lat, lng], ...]` polyline arrays into `List<LatLng>`.
List<LatLng> parseRoutePolyline(dynamic raw) {
  if (raw is! List) return const <LatLng>[];
  final pts = <LatLng>[];
  for (final item in raw) {
    if (item is List && item.length >= 2) {
      final lat = (item[0] as num?)?.toDouble();
      final lng = (item[1] as num?)?.toDouble();
      if (lat != null && lng != null) {
        pts.add(LatLng(lat, lng));
      }
    }
  }
  return pts;
}
