/// All 64 districts of Bangladesh + major intercity transit hubs (English & Bangla, synced with Web).
class BdPlace {
  const BdPlace({
    required this.name,
    required this.bn,
    required this.division,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String bn;
  final String division;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => {
        'name': name,
        'bn': bn,
        'lat': lat,
        'lng': lng,
      };
}

const List<BdPlace> kBdPopularPlaces = [
  // Dhaka Division (13 districts)
  BdPlace(name: 'Dhaka', bn: 'ঢাকা', division: 'Dhaka', lat: 23.8103, lng: 90.4125),
  BdPlace(name: 'Gazipur', bn: 'গাজীপুর', division: 'Dhaka', lat: 23.9999, lng: 90.4203),
  BdPlace(name: 'Narayanganj', bn: 'নারায়ণগঞ্জ', division: 'Dhaka', lat: 23.6238, lng: 90.5000),
  BdPlace(name: 'Narsingdi', bn: 'নরসিংদী', division: 'Dhaka', lat: 23.9322, lng: 90.7154),
  BdPlace(name: 'Munshiganj', bn: 'মুন্সিগঞ্জ', division: 'Dhaka', lat: 23.5422, lng: 90.5305),
  BdPlace(name: 'Manikganj', bn: 'মানিকগঞ্জ', division: 'Dhaka', lat: 23.8617, lng: 90.0003),
  BdPlace(name: 'Tangail', bn: 'টাঙ্গাইল', division: 'Dhaka', lat: 24.2513, lng: 89.9167),
  BdPlace(name: 'Kishoreganj', bn: 'কিশোরগঞ্জ', division: 'Dhaka', lat: 24.4449, lng: 90.7766),
  BdPlace(name: 'Faridpur', bn: 'ফরিদপুর', division: 'Dhaka', lat: 23.6070, lng: 89.8429),
  BdPlace(name: 'Gopalganj', bn: 'গোপালগঞ্জ', division: 'Dhaka', lat: 23.0050, lng: 89.8266),
  BdPlace(name: 'Madaripur', bn: 'মাদারীপুর', division: 'Dhaka', lat: 23.1641, lng: 90.1896),
  BdPlace(name: 'Rajbari', bn: 'রাজবাড়ী', division: 'Dhaka', lat: 23.7574, lng: 89.6444),
  BdPlace(name: 'Shariatpur', bn: 'শরীয়তপুর', division: 'Dhaka', lat: 23.2423, lng: 90.4348),

  // Chattogram Division (11 districts)
  BdPlace(name: 'Chattogram', bn: 'চট্টগ্রাম', division: 'Chattogram', lat: 22.3569, lng: 91.7832),
  BdPlace(name: "Cox's Bazar", bn: 'কক্সবাজার', division: 'Chattogram', lat: 21.4272, lng: 92.0058),
  BdPlace(name: 'Cumilla', bn: 'কুমিল্লা', division: 'Chattogram', lat: 23.4607, lng: 91.1809),
  BdPlace(name: 'Feni', bn: 'ফেনী', division: 'Chattogram', lat: 23.0159, lng: 91.3976),
  BdPlace(name: 'Noakhali', bn: 'নোয়াখালী', division: 'Chattogram', lat: 22.8696, lng: 91.0995),
  BdPlace(name: 'Lakshmipur', bn: 'লক্ষ্মীপুর', division: 'Chattogram', lat: 22.9425, lng: 90.8412),
  BdPlace(name: 'Chandpur', bn: 'চাঁদপুর', division: 'Chattogram', lat: 23.2332, lng: 90.6713),
  BdPlace(name: 'Brahmanbaria', bn: 'ব্রাহ্মণবাড়িয়া', division: 'Chattogram', lat: 23.9571, lng: 91.1115),
  BdPlace(name: 'Bandarban', bn: 'বান্দরবান', division: 'Chattogram', lat: 22.1953, lng: 92.2184),
  BdPlace(name: 'Rangamati', bn: 'রাঙামাটি', division: 'Chattogram', lat: 22.7324, lng: 92.2985),
  BdPlace(name: 'Khagrachhari', bn: 'খাগড়াছড়ি', division: 'Chattogram', lat: 23.1193, lng: 91.9847),

  // Rajshahi Division (8 districts)
  BdPlace(name: 'Rajshahi', bn: 'রাজশাহী', division: 'Rajshahi', lat: 24.3745, lng: 88.6042),
  BdPlace(name: 'Bogura', bn: 'বগুড়া', division: 'Rajshahi', lat: 24.8465, lng: 89.3776),
  BdPlace(name: 'Pabna', bn: 'পাবনা', division: 'Rajshahi', lat: 24.0064, lng: 89.2372),
  BdPlace(name: 'Sirajganj', bn: 'সিরাজগঞ্জ', division: 'Rajshahi', lat: 24.4534, lng: 89.7007),
  BdPlace(name: 'Natore', bn: 'নাটোর', division: 'Rajshahi', lat: 24.4206, lng: 89.0003),
  BdPlace(name: 'Naogaon', bn: 'নওগাঁ', division: 'Rajshahi', lat: 24.7936, lng: 88.9318),
  BdPlace(name: 'Chapainawabganj', bn: 'চাঁপাইনবাবগঞ্জ', division: 'Rajshahi', lat: 24.5965, lng: 88.2775),
  BdPlace(name: 'Joypurhat', bn: 'জয়পুরহাট', division: 'Rajshahi', lat: 25.0968, lng: 89.0227),

  // Khulna Division (10 districts)
  BdPlace(name: 'Khulna', bn: 'খুলনা', division: 'Khulna', lat: 22.8456, lng: 89.5403),
  BdPlace(name: 'Jashore', bn: 'যশোর', division: 'Khulna', lat: 23.1664, lng: 89.2081),
  BdPlace(name: 'Satkhira', bn: 'সাতক্ষীরা', division: 'Khulna', lat: 22.7185, lng: 89.0705),
  BdPlace(name: 'Bagerhat', bn: 'বাগেরহাট', division: 'Khulna', lat: 22.6516, lng: 89.7859),
  BdPlace(name: 'Kushtia', bn: 'কুষ্টিয়া', division: 'Khulna', lat: 23.9013, lng: 89.1205),
  BdPlace(name: 'Jhenaidah', bn: 'ঝিনাইদহ', division: 'Khulna', lat: 23.5448, lng: 89.1539),
  BdPlace(name: 'Magura', bn: 'মাগুরা', division: 'Khulna', lat: 23.4873, lng: 89.4199),
  BdPlace(name: 'Narail', bn: 'নড়াইল', division: 'Khulna', lat: 23.1725, lng: 89.5127),
  BdPlace(name: 'Chuadanga', bn: 'চুয়াডাঙ্গা', division: 'Khulna', lat: 23.6402, lng: 88.8418),
  BdPlace(name: 'Meherpur', bn: 'মেহেরপুর', division: 'Khulna', lat: 23.7622, lng: 88.6318),

  // Barishal Division (6 districts)
  BdPlace(name: 'Barishal', bn: 'বরিশাল', division: 'Barishal', lat: 22.7010, lng: 90.3535),
  BdPlace(name: 'Patuakhali', bn: 'পটুয়াখালী', division: 'Barishal', lat: 22.3596, lng: 90.3299),
  BdPlace(name: 'Bhola', bn: 'ভোলা', division: 'Barishal', lat: 22.6859, lng: 90.6482),
  BdPlace(name: 'Pirojpur', bn: 'পিরোজপুর', division: 'Barishal', lat: 22.5841, lng: 89.9720),
  BdPlace(name: 'Jhalokati', bn: 'ঝালকাঠি', division: 'Barishal', lat: 22.6406, lng: 90.1987),
  BdPlace(name: 'Barguna', bn: 'বরগুনা', division: 'Barishal', lat: 22.1592, lng: 90.1256),

  // Sylhet Division (4 districts)
  BdPlace(name: 'Sylhet', bn: 'সিলেট', division: 'Sylhet', lat: 24.8949, lng: 91.8687),
  BdPlace(name: 'Moulvibazar', bn: 'মৌলভীবাজার', division: 'Sylhet', lat: 24.4829, lng: 91.7774),
  BdPlace(name: 'Habiganj', bn: 'হবিগঞ্জ', division: 'Sylhet', lat: 24.3745, lng: 91.4155),
  BdPlace(name: 'Sunamganj', bn: 'সুনামগঞ্জ', division: 'Sylhet', lat: 25.0658, lng: 91.3950),

  // Rangpur Division (8 districts)
  BdPlace(name: 'Rangpur', bn: 'রংপুর', division: 'Rangpur', lat: 25.7439, lng: 89.2752),
  BdPlace(name: 'Dinajpur', bn: 'দিনাজপুর', division: 'Rangpur', lat: 25.6279, lng: 88.6332),
  BdPlace(name: 'Thakurgaon', bn: 'ঠাকুরগাঁও', division: 'Rangpur', lat: 26.0337, lng: 88.4617),
  BdPlace(name: 'Panchagarh', bn: 'পঞ্চগড়', division: 'Rangpur', lat: 26.3411, lng: 88.5542),
  BdPlace(name: 'Nilphamari', bn: 'নীলফামারী', division: 'Rangpur', lat: 25.9318, lng: 88.8560),
  BdPlace(name: 'Lalmonirhat', bn: 'লালমনিরহাট', division: 'Rangpur', lat: 25.9923, lng: 89.2847),
  BdPlace(name: 'Kurigram', bn: 'কুড়িগ্রাম', division: 'Rangpur', lat: 25.8054, lng: 89.6362),
  BdPlace(name: 'Gaibandha', bn: 'গাইবান্ধা', division: 'Rangpur', lat: 25.3288, lng: 89.5281),

  // Mymensingh Division (4 districts)
  BdPlace(name: 'Mymensingh', bn: 'ময়মনসিংহ', division: 'Mymensingh', lat: 24.7471, lng: 90.4203),
  BdPlace(name: 'Jamalpur', bn: 'জামালপুর', division: 'Mymensingh', lat: 24.9375, lng: 89.9372),
  BdPlace(name: 'Netrokona', bn: 'নেত্রকোনা', division: 'Mymensingh', lat: 24.8710, lng: 90.7279),
  BdPlace(name: 'Sherpur', bn: 'শেরপুর', division: 'Mymensingh', lat: 25.0205, lng: 90.0153),

  // Major Intercity Hubs
  BdPlace(name: 'Dhaka (Mohakhali)', bn: 'ঢাকা (মহাখালী)', division: 'Dhaka', lat: 23.7776, lng: 90.4054),
  BdPlace(name: 'Dhaka (Gabtoli)', bn: 'ঢাকা (গাবতলী)', division: 'Dhaka', lat: 23.7837, lng: 90.3442),
  BdPlace(name: 'Dhaka (Sayedabad)', bn: 'ঢাকা (সায়েদাবাদ)', division: 'Dhaka', lat: 23.7104, lng: 90.4252),
  BdPlace(name: 'Sreemangal', bn: 'শ্রীমঙ্গল', division: 'Sylhet', lat: 24.3065, lng: 91.7296),
  BdPlace(name: 'Teknaf', bn: 'টেকনাফ', division: 'Chattogram', lat: 20.8624, lng: 92.3058),
  BdPlace(name: 'Kuakata', bn: 'কুয়াকাটা', division: 'Barishal', lat: 21.8167, lng: 90.1194),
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
