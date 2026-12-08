import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// A geographic point in Bangladesh.
class BdPlace {
  const BdPlace({
    required this.name,
    required this.lat,
    required this.lng,
    this.division = '',
    this.district = '',
    this.upazila = '',
    this.tier = 1,
    this.isHub = false,
  });

  final String name;
  final double lat;
  final double lng;
  final String division;
  final String district;
  final String upazila;
  final int tier; // 1 = Major Hub, 2 = District, 3 = Remote Upazila
  final bool isHub;

  LatLng get latLng => LatLng(lat, lng);

  Map<String, dynamic> toApiJson() => <String, dynamic>{
        'name': name,
        'lat': lat,
        'lng': lng,
      };

  factory BdPlace.fromJson(Map<String, dynamic> json) {
    return BdPlace(
      name: (json['name'] ?? json['label'] ?? 'Pinned Point').toString(),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      division: (json['division'] ?? '').toString(),
      district: (json['district'] ?? '').toString(),
      upazila: (json['upazila'] ?? '').toString(),
    );
  }
}

/// Official HiWayS Bangladesh 6-class vehicle rate card (100% synced with backend).
class VehicleClassSpec {
  const VehicleClassSpec({
    required this.key,
    required this.label,
    required this.examples,
    required this.seatsMin,
    required this.seatsMax,
    required this.fuelMin,
    required this.fuelMax,
    required this.fareMin,
    required this.fareMax,
    required this.rentMin,
    required this.rentMax,
    required this.supportsQuorumPool,
  });

  final String key;
  final String label;
  final String examples;
  final int seatsMin;
  final int seatsMax;
  final int fuelMin;
  final int fuelMax;
  final int fareMin;
  final int fareMax;
  final int rentMin;
  final int rentMax;
  final bool supportsQuorumPool;

  double get fareMid => (fareMin + fareMax) / 2.0;
  double get rentMid => (rentMin + rentMax) / 2.0;
}

/// Major Bangladesh bridge, tunnel, and expressway toll crossing.
class TollCrossing {
  const TollCrossing({
    required this.name,
    required this.lat,
    required this.lng,
    required this.radiusKm,
    required this.corridorHint,
  });

  final String name;
  final double lat;
  final double lng;
  final double radiusKm;
  final String corridorHint;
}

/// Bangladesh geographic data, vehicle specs, toll crossings, and geo math.
abstract final class BdGeo {
  static const double minLat = 20.34;
  static const double maxLat = 26.64;
  static const double minLng = 88.00;
  static const double maxLng = 92.68;

  static const LatLng bangladeshCenter = LatLng(23.6850, 90.3563);

  static bool isInsideBangladesh(double lat, double lng) {
    return lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
  }

  /// Great-circle Haversine distance in kilometers.
  static double haversineKm(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  /// Road distance fallback (Bangladesh highway detour factor ~1.28x straight line).
  static double estimatedRoadKm(LatLng a, LatLng b) {
    return (haversineKm(a.latitude, a.longitude, b.latitude, b.longitude) * 1.28)
        .clamp(1.0, 2500.0);
  }

  /// Bearing in degrees [0, 360) from [from] to [to] for smooth vehicle rotation.
  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = _degToRad(from.latitude);
    final lat2 = _degToRad(to.latitude);
    final dLng = _degToRad(to.longitude - from.longitude);
    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    final deg = math.atan2(y, x) * 180.0 / math.pi;
    return (deg + 360.0) % 360.0;
  }

  static double _degToRad(double d) => d * math.pi / 180.0;

  /// Detects known Bangladesh toll crossings near the straight-line corridor.
  static List<String> detectTollCrossings(LatLng pickup, LatLng dropoff) {
    final hits = <String>[];
    for (final crossing in tollCrossings) {
      final d = _pointToSegmentKm(
        LatLng(crossing.lat, crossing.lng),
        pickup,
        dropoff,
      );
      if (d <= crossing.radiusKm) {
        hits.add(crossing.name);
      }
    }
    return hits;
  }

  static double _pointToSegmentKm(LatLng p, LatLng a, LatLng b) {
    final abLat = b.latitude - a.latitude;
    final abLng = b.longitude - a.longitude;
    final lenSq = abLat * abLat + abLng * abLng;
    if (lenSq < 1e-9) {
      return haversineKm(p.latitude, p.longitude, a.latitude, a.longitude);
    }
    final t = (((p.latitude - a.latitude) * abLat) +
            ((p.longitude - a.longitude) * abLng)) /
        lenSq;
    final clamped = t.clamp(0.0, 1.0);
    final projLat = a.latitude + clamped * abLat;
    final projLng = a.longitude + clamped * abLng;
    return haversineKm(p.latitude, p.longitude, projLat, projLng);
  }

  static const List<VehicleClassSpec> vehicleClasses = <VehicleClassSpec>[
    VehicleClassSpec(
      key: 'sedan',
      label: 'Sedan',
      examples: 'Axio / Premio',
      seatsMin: 1,
      seatsMax: 4,
      fuelMin: 10,
      fuelMax: 25,
      fareMin: 25,
      fareMax: 50,
      rentMin: 3000,
      rentMax: 4500,
      supportsQuorumPool: false,
    ),
    VehicleClassSpec(
      key: 'mpv',
      label: 'Executive MPV',
      examples: 'New Noah / Voxy',
      seatsMin: 1,
      seatsMax: 7,
      fuelMin: 12,
      fuelMax: 22,
      fareMin: 35,
      fareMax: 65,
      rentMin: 5000,
      rentMax: 6000,
      supportsQuorumPool: false,
    ),
    VehicleClassSpec(
      key: 'microbus',
      label: 'Standard Microbus',
      examples: 'Noah / HiAce',
      seatsMin: 1,
      seatsMax: 11,
      fuelMin: 12,
      fuelMax: 28,
      fareMin: 40,
      fareMax: 70,
      rentMin: 4000,
      rentMax: 5500,
      supportsQuorumPool: true,
    ),
    VehicleClassSpec(
      key: 'grand_cabin',
      label: 'Grand Cabin',
      examples: 'High-Roof Micro',
      seatsMin: 1,
      seatsMax: 15,
      fuelMin: 20,
      fuelMax: 40,
      fareMin: 55,
      fareMax: 90,
      rentMin: 6000,
      rentMax: 9000,
      supportsQuorumPool: true,
    ),
    VehicleClassSpec(
      key: 'suv',
      label: 'Luxury SUV',
      examples: 'Prado / Fortuner',
      seatsMin: 1,
      seatsMax: 7,
      fuelMin: 25,
      fuelMax: 40,
      fareMin: 80,
      fareMax: 150,
      rentMin: 12000,
      rentMax: 22000,
      supportsQuorumPool: false,
    ),
    VehicleClassSpec(
      key: 'coaster',
      label: 'Tourist Minibus',
      examples: 'Coaster',
      seatsMin: 1,
      seatsMax: 29,
      fuelMin: 35,
      fuelMax: 50,
      fareMin: 80,
      fareMax: 130,
      rentMin: 10000,
      rentMax: 16000,
      supportsQuorumPool: true,
    ),
  ];

  static VehicleClassSpec vehicleByKey(String key) {
    return vehicleClasses.firstWhere(
      (v) => v.key == key,
      orElse: () => vehicleClasses.first,
    );
  }

  static const List<TollCrossing> tollCrossings = <TollCrossing>[
    TollCrossing(
      name: 'Padma Bridge',
      lat: 23.4461,
      lng: 90.2624,
      radiusKm: 28,
      corridorHint: 'N8 Dhaka–Mawa–Bhanga',
    ),
    TollCrossing(
      name: 'Dhaka–Mawa Expressway',
      lat: 23.5620,
      lng: 90.3050,
      radiusKm: 18,
      corridorHint: 'N8 Expressway',
    ),
    TollCrossing(
      name: 'Jamuna Bridge',
      lat: 24.3995,
      lng: 89.7785,
      radiusKm: 28,
      corridorHint: 'N405 Dhaka–North Bengal',
    ),
    TollCrossing(
      name: 'Meghna–Gumti Bridge',
      lat: 23.5912,
      lng: 90.6194,
      radiusKm: 22,
      corridorHint: 'N1 Dhaka–Chattogram',
    ),
    TollCrossing(
      name: 'Karnaphuli Tunnel',
      lat: 22.2371,
      lng: 91.8126,
      radiusKm: 16,
      corridorHint: 'Chattogram–Anwara–Cox\'s Bazar',
    ),
    TollCrossing(
      name: 'Bhairab Bridge',
      lat: 24.0410,
      lng: 90.9896,
      radiusKm: 20,
      corridorHint: 'N2 Dhaka–Sylhet',
    ),
  ];

  /// 65+ Major Bangladesh intercity highway hubs & Division/District centers.
  static const List<BdPlace> majorHubs = <BdPlace>[
    // Dhaka Division Hubs
    BdPlace(name: 'Dhaka — Uttara / Abdullahpur', lat: 23.8759, lng: 90.4004, division: 'Dhaka', district: 'Dhaka', upazila: 'Uttara', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Airport (HSIA)', lat: 23.8433, lng: 90.3978, division: 'Dhaka', district: 'Dhaka', upazila: 'Airport', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Mohakhali Terminal', lat: 23.7785, lng: 90.4018, division: 'Dhaka', district: 'Dhaka', upazila: 'Banani', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Gulshan 2', lat: 23.7949, lng: 90.4143, division: 'Dhaka', district: 'Dhaka', upazila: 'Gulshan', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Gabtoli Terminal', lat: 23.7837, lng: 90.3442, division: 'Dhaka', district: 'Dhaka', upazila: 'Mirpur', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Sayedabad / Jatrabari', lat: 23.7104, lng: 90.4342, division: 'Dhaka', district: 'Dhaka', upazila: 'Jatrabari', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Dhanmondi / Kalabagan', lat: 23.7465, lng: 90.3760, division: 'Dhaka', district: 'Dhaka', upazila: 'Dhanmondi', tier: 1, isHub: true),
    BdPlace(name: 'Dhaka — Motijheel / Arambagh', lat: 23.7330, lng: 90.4172, division: 'Dhaka', district: 'Dhaka', upazila: 'Motijheel', tier: 1, isHub: true),
    BdPlace(name: 'Savar / Hemayetpur', lat: 23.8483, lng: 90.2667, division: 'Dhaka', district: 'Dhaka', upazila: 'Savar', tier: 1, isHub: true),
    BdPlace(name: 'Gazipur — Chandana Chowrasta', lat: 23.9917, lng: 90.3822, division: 'Dhaka', district: 'Gazipur', upazila: 'Gazipur Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Narayanganj — Signboard / Kanchpur', lat: 23.6947, lng: 90.5142, division: 'Dhaka', district: 'Narayanganj', upazila: 'Sonargaon', tier: 1, isHub: true),
    BdPlace(name: 'Mawa — Padma Bridge North', lat: 23.4706, lng: 90.2640, division: 'Dhaka', district: 'Munshiganj', upazila: 'Lohajang', tier: 2, isHub: true),
    BdPlace(name: 'Tangail — Elenga / Bypass', lat: 24.3358, lng: 89.9225, division: 'Dhaka', district: 'Tangail', upazila: 'Kalihati', tier: 2, isHub: true),
    BdPlace(name: 'Narsingdi — Itakhola / Madhabdi', lat: 23.9229, lng: 90.7177, division: 'Dhaka', district: 'Narsingdi', upazila: 'Narsingdi Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Faridpur — Bhanga Interchange', lat: 23.3854, lng: 89.9852, division: 'Dhaka', district: 'Faridpur', upazila: 'Bhanga', tier: 2, isHub: true),
    BdPlace(name: 'Faridpur Town', lat: 23.6070, lng: 89.8429, division: 'Dhaka', district: 'Faridpur', upazila: 'Faridpur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Gopalganj Sadar', lat: 23.0051, lng: 89.8266, division: 'Dhaka', district: 'Gopalganj', upazila: 'Gopalganj Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Madaripur — Shibchar', lat: 23.3547, lng: 90.1636, division: 'Dhaka', district: 'Madaripur', upazila: 'Shibchar', tier: 2, isHub: true),
    BdPlace(name: 'Manikganj Bus Stand', lat: 23.8644, lng: 90.0047, division: 'Dhaka', district: 'Manikganj', upazila: 'Manikganj Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Kishoreganj — Bhairab', lat: 24.0524, lng: 90.9764, division: 'Dhaka', district: 'Kishoreganj', upazila: 'Bhairab', tier: 2, isHub: true),
    BdPlace(name: 'Rajbari — Goalanda / Daulatdia', lat: 23.7675, lng: 89.7764, division: 'Dhaka', district: 'Rajbari', upazila: 'Goalanda', tier: 2, isHub: true),
    BdPlace(name: 'Shariatpur — Jajira', lat: 23.3472, lng: 90.3055, division: 'Dhaka', district: 'Shariatpur', upazila: 'Jajira', tier: 2, isHub: true),

    // Chattogram Division Hubs
    BdPlace(name: 'Chattogram — GEC Circle / Dampara', lat: 22.3591, lng: 91.8215, division: 'Chattogram', district: 'Chattogram', upazila: 'Kotwali', tier: 1, isHub: true),
    BdPlace(name: 'Chattogram — AK Khan Gate', lat: 22.3752, lng: 91.7878, division: 'Chattogram', district: 'Chattogram', upazila: 'Pahartali', tier: 1, isHub: true),
    BdPlace(name: 'Chattogram — Shah Amanat Airport', lat: 22.2496, lng: 91.8133, division: 'Chattogram', district: 'Chattogram', upazila: 'Patenga', tier: 1, isHub: true),
    BdPlace(name: 'Cox\'s Bazar — Kolatoli / Dolphin Mor', lat: 21.4192, lng: 91.9830, division: 'Chattogram', district: 'Cox\'s Bazar', upazila: 'Cox\'s Bazar Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Teknaf', lat: 20.8624, lng: 92.2981, division: 'Chattogram', district: 'Cox\'s Bazar', upazila: 'Teknaf', tier: 3, isHub: true),
    BdPlace(name: 'Cumilla — Paduar Bazar / Cantonment', lat: 23.4607, lng: 91.1809, division: 'Chattogram', district: 'Cumilla', upazila: 'Cumilla Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Feni — Mohipal Flyover', lat: 23.0159, lng: 91.3976, division: 'Chattogram', district: 'Feni', upazila: 'Feni Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Noakhali — Maijdee / Chowmuhani', lat: 22.8724, lng: 91.0973, division: 'Chattogram', district: 'Noakhali', upazila: 'Noakhali Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Brahmanbaria — Bishwa Road', lat: 23.9571, lng: 91.1119, division: 'Chattogram', district: 'Brahmanbaria', upazila: 'Brahmanbaria Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Chandpur Launch Ghat', lat: 23.2333, lng: 90.6713, division: 'Chattogram', district: 'Chandpur', upazila: 'Chandpur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Lakshmipur Sadar', lat: 22.9447, lng: 90.8282, division: 'Chattogram', district: 'Lakshmipur', upazila: 'Lakshmipur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Bandarban Town', lat: 22.1953, lng: 92.2184, division: 'Chattogram', district: 'Bandarban', upazila: 'Bandarban Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Rangamati Reserve Bazar', lat: 22.6533, lng: 92.1789, division: 'Chattogram', district: 'Rangamati', upazila: 'Rangamati Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Khagrachhari — Sajek Gateway', lat: 23.1193, lng: 91.9847, division: 'Chattogram', district: 'Khagrachhari', upazila: 'Khagrachhari Sadar', tier: 3, isHub: true),

    // Sylhet Division Hubs
    BdPlace(name: 'Sylhet — Ambarkhana / Zindabazar', lat: 24.8949, lng: 91.8687, division: 'Sylhet', district: 'Sylhet', upazila: 'Sylhet Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Sylhet — Osmani Airport', lat: 24.9632, lng: 91.8668, division: 'Sylhet', district: 'Sylhet', upazila: 'Sylhet Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Jaflong / Gowainghat', lat: 25.1634, lng: 92.0175, division: 'Sylhet', district: 'Sylhet', upazila: 'Gowainghat', tier: 3, isHub: true),
    BdPlace(name: 'Sreemangal', lat: 24.3065, lng: 91.7296, division: 'Sylhet', district: 'Moulvibazar', upazila: 'Sreemangal', tier: 2, isHub: true),
    BdPlace(name: 'Moulvibazar Town', lat: 24.4829, lng: 91.7774, division: 'Sylhet', district: 'Moulvibazar', upazila: 'Moulvibazar Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Habiganj — Shayestaganj', lat: 24.2737, lng: 91.4519, division: 'Sylhet', district: 'Habiganj', upazila: 'Shayestaganj', tier: 2, isHub: true),
    BdPlace(name: 'Sunamganj Town', lat: 25.0658, lng: 91.3950, division: 'Sylhet', district: 'Sunamganj', upazila: 'Sunamganj Sadar', tier: 3, isHub: true),

    // Rajshahi Division Hubs
    BdPlace(name: 'Rajshahi — Railgate / Shaheb Bazar', lat: 24.3745, lng: 88.6042, division: 'Rajshahi', district: 'Rajshahi', upazila: 'Boalia', tier: 1, isHub: true),
    BdPlace(name: 'Bogura — Satmatha / Banani', lat: 24.8465, lng: 89.3773, division: 'Rajshahi', district: 'Bogura', upazila: 'Bogura Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Sirajganj — Hatikumrul Interchange', lat: 24.4260, lng: 89.5665, division: 'Rajshahi', district: 'Sirajganj', upazila: 'Ullahpara', tier: 2, isHub: true),
    BdPlace(name: 'Pabna Bus Terminal', lat: 24.0064, lng: 89.2372, division: 'Rajshahi', district: 'Pabna', upazila: 'Pabna Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Natore — Bonpara Bypass', lat: 24.2940, lng: 89.0807, division: 'Rajshahi', district: 'Natore', upazila: 'Baraigram', tier: 2, isHub: true),
    BdPlace(name: 'Naogaon Sadar', lat: 24.8131, lng: 88.9410, division: 'Rajshahi', district: 'Naogaon', upazila: 'Naogaon Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Chapainawabganj Sadar', lat: 24.5965, lng: 88.2775, division: 'Rajshahi', district: 'Chapainawabganj', upazila: 'Chapainawabganj Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Joypurhat Sadar', lat: 25.0968, lng: 89.0227, division: 'Rajshahi', district: 'Joypurhat', upazila: 'Joypurhat Sadar', tier: 2, isHub: true),

    // Khulna Division Hubs
    BdPlace(name: 'Khulna — Sonadanga / Shib Bari', lat: 22.8200, lng: 89.5500, division: 'Khulna', district: 'Khulna', upazila: 'Sonadanga', tier: 1, isHub: true),
    BdPlace(name: 'Jashore — Monihar / Airport', lat: 23.1634, lng: 89.2182, division: 'Khulna', district: 'Jashore', upazila: 'Jashore Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Benapole Land Port', lat: 23.0445, lng: 88.8950, division: 'Khulna', district: 'Jashore', upazila: 'Sharsha', tier: 2, isHub: true),
    BdPlace(name: 'Kushtia — Majampur', lat: 23.9013, lng: 89.1205, division: 'Khulna', district: 'Kushtia', upazila: 'Kushtia Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Satkhira Sadar', lat: 22.7185, lng: 89.0705, division: 'Khulna', district: 'Satkhira', upazila: 'Satkhira Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Bagerhat / Mongla', lat: 22.6516, lng: 89.7859, division: 'Khulna', district: 'Bagerhat', upazila: 'Bagerhat Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Jhenaidah Sadar', lat: 23.5448, lng: 89.1539, division: 'Khulna', district: 'Jhenaidah', upazila: 'Jhenaidah Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Magura Sadar', lat: 23.4855, lng: 89.4198, division: 'Khulna', district: 'Magura', upazila: 'Magura Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Narail Sadar', lat: 23.1657, lng: 89.4990, division: 'Khulna', district: 'Narail', upazila: 'Narail Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Chuadanga Sadar', lat: 23.6402, lng: 88.8418, division: 'Khulna', district: 'Chuadanga', upazila: 'Chuadanga Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Meherpur Sadar', lat: 23.7622, lng: 88.6318, division: 'Khulna', district: 'Meherpur', upazila: 'Meherpur Sadar', tier: 3, isHub: true),

    // Barishal Division Hubs
    BdPlace(name: 'Barishal — Nathullabad Terminal', lat: 22.7244, lng: 90.3490, division: 'Barishal', district: 'Barishal', upazila: 'Barishal Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Kuakata Sea Beach', lat: 21.8167, lng: 90.1194, division: 'Barishal', district: 'Patuakhali', upazila: 'Kalapara', tier: 3, isHub: true),
    BdPlace(name: 'Patuakhali Sadar', lat: 22.3596, lng: 90.3299, division: 'Barishal', district: 'Patuakhali', upazila: 'Patuakhali Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Bhola Sadar', lat: 22.6859, lng: 90.6482, division: 'Barishal', district: 'Bhola', upazila: 'Bhola Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Pirojpur Sadar', lat: 22.5791, lng: 89.9759, division: 'Barishal', district: 'Pirojpur', upazila: 'Pirojpur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Jhalokati Sadar', lat: 22.6406, lng: 90.1987, division: 'Barishal', district: 'Jhalokati', upazila: 'Jhalokati Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Barguna Sadar', lat: 22.1592, lng: 90.1256, division: 'Barishal', district: 'Barguna', upazila: 'Barguna Sadar', tier: 3, isHub: true),

    // Rangpur Division Hubs
    BdPlace(name: 'Rangpur — Modern Mor / Terminal', lat: 25.7439, lng: 89.2752, division: 'Rangpur', district: 'Rangpur', upazila: 'Rangpur Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Saidpur Airport', lat: 25.7592, lng: 88.9089, division: 'Rangpur', district: 'Nilphamari', upazila: 'Saidpur', tier: 1, isHub: true),
    BdPlace(name: 'Dinajpur Sadar', lat: 25.6279, lng: 88.6332, division: 'Rangpur', district: 'Dinajpur', upazila: 'Dinajpur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Thakurgaon Sadar', lat: 26.0337, lng: 88.4617, division: 'Rangpur', district: 'Thakurgaon', upazila: 'Thakurgaon Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Panchagarh — Tetulia', lat: 26.3411, lng: 88.5542, division: 'Rangpur', district: 'Panchagarh', upazila: 'Panchagarh Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Gaibandha — Gobindaganj', lat: 25.1342, lng: 89.3860, division: 'Rangpur', district: 'Gaibandha', upazila: 'Gobindaganj', tier: 2, isHub: true),
    BdPlace(name: 'Kurigram Sadar', lat: 25.8054, lng: 89.6362, division: 'Rangpur', district: 'Kurigram', upazila: 'Kurigram Sadar', tier: 3, isHub: true),
    BdPlace(name: 'Lalmonirhat Sadar', lat: 25.9172, lng: 89.4459, division: 'Rangpur', district: 'Lalmonirhat', upazila: 'Lalmonirhat Sadar', tier: 3, isHub: true),

    // Mymensingh Division Hubs
    BdPlace(name: 'Mymensingh — Maskanda / Town Hall', lat: 24.7471, lng: 90.4203, division: 'Mymensingh', district: 'Mymensingh', upazila: 'Mymensingh Sadar', tier: 1, isHub: true),
    BdPlace(name: 'Jamalpur Sadar', lat: 24.9375, lng: 89.9378, division: 'Mymensingh', district: 'Jamalpur', upazila: 'Jamalpur Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Netrokona — Birisiri / Sadar', lat: 24.8835, lng: 90.7290, division: 'Mymensingh', district: 'Netrokona', upazila: 'Netrokona Sadar', tier: 2, isHub: true),
    BdPlace(name: 'Sherpur Sadar', lat: 25.0205, lng: 90.0153, division: 'Mymensingh', district: 'Sherpur', upazila: 'Sherpur Sadar', tier: 2, isHub: true),
  ];

  /// All 8 Bangladesh Divisions mapped to their Districts for 4-Way Location Picker.
  static Map<String, List<String>> get divisionDistricts {
    final map = <String, Set<String>>{};
    for (final p in majorHubs) {
      if (p.division.isEmpty || p.district.isEmpty) continue;
      map.putIfAbsent(p.division, () => <String>{}).add(p.district);
    }
    return map.map((k, v) => MapEntry(k, v.toList()..sort()));
  }

  static List<BdPlace> placesInDistrict(String division, String district) {
    return majorHubs
        .where((p) => p.division == division && p.district == district)
        .toList();
  }

  static List<BdPlace> searchLocal(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return majorHubs.take(12).toList();
    return majorHubs
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.district.toLowerCase().contains(q) ||
              p.division.toLowerCase().contains(q) ||
              p.upazila.toLowerCase().contains(q),
        )
        .toList();
  }
}
