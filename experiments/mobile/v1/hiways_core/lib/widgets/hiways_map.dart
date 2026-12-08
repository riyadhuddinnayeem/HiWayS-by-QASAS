import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/hiways_theme.dart';

/// Strict Bangladesh bounding box covering all 64 districts.
final LatLngBounds kBangladeshBounds = LatLngBounds(
  const LatLng(20.34, 88.0),
  const LatLng(26.75, 92.75),
);

String formatRouteDuration(double minutes) {
  final m = minutes.round().clamp(1, 99999);
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final rem = m % 60;
  return rem == 0 ? '${h}h' : '${h}h ${rem}m';
}

class RouteOption {
  const RouteOption({
    required this.index,
    required this.label,
    required this.summary,
    required this.distanceKm,
    required this.durationMin,
    required this.points,
    this.tollAdvisory,
    this.isFastest = false,
    this.source = 'osrm',
  });

  final int index;
  final String label;
  final String summary;
  final double distanceKm;
  final double durationMin;
  final List<LatLng> points;
  final String? tollAdvisory;
  final bool isFastest;
  final String source;

  factory RouteOption.fromJson(Map<String, dynamic> json) {
    final rawPoly = json['polyline'];
    final pts = <LatLng>[];
    if (rawPoly is List) {
      for (final p in rawPoly) {
        if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
          pts.add(LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()));
        }
      }
    }
    return RouteOption(
      index: (json['index'] as num?)?.toInt() ?? 0,
      label: json['label']?.toString() ?? 'Route',
      summary: json['summary']?.toString() ?? 'Highway route',
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
      durationMin: (json['duration_min'] as num?)?.toDouble() ?? 0,
      points: pts,
      tollAdvisory: json['toll_advisory']?.toString(),
      isFastest: json['is_fastest'] == true,
      source: json['source']?.toString() ?? 'osrm',
    );
  }
}

class MapPin {
  const MapPin({
    required this.point,
    required this.kind,
    this.label,
  });

  final LatLng point;

  /// 'pickup' | 'dropoff' | 'car'
  final String kind;
  final String? label;
}

class HiwaysMap extends StatelessWidget {
  const HiwaysMap({
    super.key,
    this.pins = const [],
    this.polyline = const [],
    this.routes = const [],
    this.selectedRouteIndex = 0,
    this.onSelectRoute,
    this.onTap,
    this.height = 280,
    this.initialCenter = const LatLng(23.7808, 90.4009),
    this.initialZoom = 7.0,
  });

  final List<MapPin> pins;
  final List<LatLng> polyline;
  final List<RouteOption> routes;
  final int selectedRouteIndex;
  final ValueChanged<int>? onSelectRoute;
  final void Function(LatLng point)? onTap;
  final double height;
  final LatLng initialCenter;
  final double initialZoom;

  @override
  Widget build(BuildContext context) {
    final center = pins.isNotEmpty ? pins.first.point : initialCenter;
    final orderedRoutes = [...routes]..sort((a, b) {
        final aSel = a.index == selectedRouteIndex ? 1 : 0;
        final bSel = b.index == selectedRouteIndex ? 1 : 0;
        return aSel.compareTo(bSel);
      });

    final polylines = <Polyline>[];
    if (orderedRoutes.isNotEmpty) {
      for (final r in orderedRoutes) {
        if (r.points.length < 2) continue;
        final isSel = r.index == selectedRouteIndex;
        if (isSel) {
          polylines.add(
            Polyline(
              points: r.points,
              color: Colors.white,
              strokeWidth: 8.5,
            ),
          );
        }
        polylines.add(
          Polyline(
            points: r.points,
            color: isSel ? HiwaysColors.moss900 : const Color(0xFF7B8F79),
            strokeWidth: isSel ? 5.0 : 4.0,
          ),
        );
      }
    } else if (polyline.length >= 2) {
      polylines.add(
        Polyline(
          points: polyline,
          color: HiwaysColors.moss700,
          strokeWidth: 4.5,
        ),
      );
    }

    final etaMarkers = <Marker>[];
    for (final r in orderedRoutes) {
      if (r.points.length < 2) continue;
      final mid = r.points[r.points.length ~/ 2];
      final isSel = r.index == selectedRouteIndex;
      etaMarkers.add(
        Marker(
          point: mid,
          width: 118,
          height: 30,
          child: GestureDetector(
            onTap: onSelectRoute == null ? null : () => onSelectRoute!(r.index),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isSel ? HiwaysColors.moss900 : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSel ? HiwaysColors.moss950 : const Color(0xFFCBD5C7),
                ),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                ],
              ),
              child: Text(
                '${formatRouteDuration(r.durationMin)} · ${r.distanceKm.round()} km',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isSel ? Colors.white : HiwaysColors.moss950,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: pins.isNotEmpty ? 8.2 : initialZoom,
            minZoom: 6.0,
            maxZoom: 18.0,
            cameraConstraint: CameraConstraint.contain(bounds: kBangladeshBounds),
            onTap: onTap == null
                ? null
                : (_, latLng) {
                    if (kBangladeshBounds.contains(latLng)) onTap!(latLng);
                  },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
              fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.qasas.hiways',
            ),
            if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
            if (etaMarkers.isNotEmpty) MarkerLayer(markers: etaMarkers),
            MarkerLayer(
              markers: pins.map((pin) {
                final color = switch (pin.kind) {
                  'pickup' => HiwaysColors.moss700,
                  'dropoff' => HiwaysColors.clay500,
                  _ => HiwaysColors.moss950,
                };
                final icon = switch (pin.kind) {
                  'pickup' => Icons.trip_origin,
                  'dropoff' => Icons.location_on,
                  _ => Icons.directions_car,
                };
                return Marker(
                  point: pin.point,
                  width: 36,
                  height: 36,
                  child: Tooltip(
                    message: pin.label ?? pin.kind,
                    child: Container(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4),
                        ],
                      ),
                      child: Icon(icon, color: Colors.white, size: 18),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
