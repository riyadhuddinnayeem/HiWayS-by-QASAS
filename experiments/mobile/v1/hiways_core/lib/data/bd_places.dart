/// Bangladesh Division -> District -> Intercity Hub coordinates (synced with Web).
class BdPlace {
  const BdPlace({
    required this.name,
    required this.division,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String division;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': lat,
        'lng': lng,
      };
}

const List<BdPlace> kBdPopularPlaces = [
  BdPlace(name: 'Dhaka (Mohakhali / Gabtoli)', division: 'Dhaka', lat: 23.7808, lng: 90.4009),
  BdPlace(name: 'Dhaka (Sayedabad)', division: 'Dhaka', lat: 23.7104, lng: 90.4252),
  BdPlace(name: 'Gazipur', division: 'Dhaka', lat: 23.9999, lng: 90.4203),
  BdPlace(name: 'Narayanganj', division: 'Dhaka', lat: 23.6238, lng: 90.5000),
  BdPlace(name: 'Tangail', division: 'Dhaka', lat: 24.2513, lng: 89.9167),
  BdPlace(name: 'Faridpur', division: 'Dhaka', lat: 23.6070, lng: 89.8429),
  BdPlace(name: 'Chattogram (GEC / Dampara)', division: 'Chattogram', lat: 22.3569, lng: 91.8215),
  BdPlace(name: 'Cumilla (Paduar Bazar)', division: 'Chattogram', lat: 23.4607, lng: 91.1809),
  BdPlace(name: 'Feni (Mohipal)', division: 'Chattogram', lat: 23.0159, lng: 91.3976),
  BdPlace(name: "Cox's Bazar", division: 'Chattogram', lat: 21.4272, lng: 92.0058),
  BdPlace(name: 'Noakhali (Maijdee)', division: 'Chattogram', lat: 22.8696, lng: 91.0994),
  BdPlace(name: 'Sylhet (Kadamtali)', division: 'Sylhet', lat: 24.8949, lng: 91.8687),
  BdPlace(name: 'Moulvibazar / Sreemangal', division: 'Sylhet', lat: 24.3065, lng: 91.7296),
  BdPlace(name: 'Rajshahi', division: 'Rajshahi', lat: 24.3745, lng: 88.6042),
  BdPlace(name: 'Bogura (Satmatha)', division: 'Rajshahi', lat: 24.8465, lng: 89.3773),
  BdPlace(name: 'Pabna', division: 'Rajshahi', lat: 24.0064, lng: 89.2372),
  BdPlace(name: 'Khulna (Sonadanga)', division: 'Khulna', lat: 22.8456, lng: 89.5403),
  BdPlace(name: 'Jashore', division: 'Khulna', lat: 23.1634, lng: 89.2182),
  BdPlace(name: 'Barishal (Nathullabad)', division: 'Barishal', lat: 22.7010, lng: 90.3535),
  BdPlace(name: 'Kuakata', division: 'Barishal', lat: 21.8167, lng: 90.1194),
  BdPlace(name: 'Rangpur', division: 'Rangpur', lat: 25.7439, lng: 89.2752),
  BdPlace(name: 'Dinajpur', division: 'Rangpur', lat: 25.6217, lng: 88.6354),
  BdPlace(name: 'Mymensingh', division: 'Mymensingh', lat: 24.7471, lng: 90.4203),
];

const List<String> kBdDivisions = [
  'Dhaka',
  'Chattogram',
  'Sylhet',
  'Rajshahi',
  'Khulna',
  'Barishal',
  'Rangpur',
  'Mymensingh',
];
