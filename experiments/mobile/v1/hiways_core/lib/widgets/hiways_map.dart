import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/hiways_theme.dart';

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
    this.onTap,
    this.height = 280,
    this.initialCenter = const LatLng(23.7808, 90.4009),
    this.initialZoom = 7.2,
  });

  final List<MapPin> pins;
  final List<LatLng> polyline;
  final void Function(LatLng point)? onTap;
  final double height;
  final LatLng initialCenter;
  final double initialZoom;

  @override
  Widget build(BuildContext context) {
    final center = pins.isNotEmpty ? pins.first.point : initialCenter;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: pins.isNotEmpty ? 9.5 : initialZoom,
            onTap: onTap == null ? null : (_, latLng) => onTap!(latLng),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.qasas.hiways',
            ),
            if (polyline.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: polyline,
                    color: HiwaysColors.moss700,
                    strokeWidth: 4.5,
                  ),
                ],
              ),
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
