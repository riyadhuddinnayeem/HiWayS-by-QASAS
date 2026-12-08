// All 64 districts of Bangladesh + major intercity transit hubs (English & Bangla).
// Used for instant offline autocomplete alongside live Nominatim Bangladesh search.
export const PLACES = [
  // Dhaka Division (13 districts)
  ['Dhaka', 'ঢাকা', 23.8103, 90.4125, 'Dhaka'],
  ['Gazipur', 'গাজীপুর', 23.9999, 90.4203, 'Dhaka'],
  ['Narayanganj', 'নারায়ণগঞ্জ', 23.6238, 90.5000, 'Dhaka'],
  ['Narsingdi', 'নরসিংদী', 23.9322, 90.7154, 'Dhaka'],
  ['Munshiganj', 'মুন্সিগঞ্জ', 23.5422, 90.5305, 'Dhaka'],
  ['Manikganj', 'মানিকগঞ্জ', 23.8617, 90.0003, 'Dhaka'],
  ['Tangail', 'টাঙ্গাইল', 24.2513, 89.9167, 'Dhaka'],
  ['Kishoreganj', 'কিশোরগঞ্জ', 24.4449, 90.7766, 'Dhaka'],
  ['Faridpur', 'ফরিদপুর', 23.6070, 89.8429, 'Dhaka'],
  ['Gopalganj', 'গোপালগঞ্জ', 23.0050, 89.8266, 'Dhaka'],
  ['Madaripur', 'মাদারীপুর', 23.1641, 90.1896, 'Dhaka'],
  ['Rajbari', 'রাজবাড়ী', 23.7574, 89.6444, 'Dhaka'],
  ['Shariatpur', 'শরীয়তপুর', 23.2423, 90.4348, 'Dhaka'],

  // Chattogram Division (11 districts)
  ['Chattogram', 'চট্টগ্রাম', 22.3569, 91.7832, 'Chattogram'],
  ["Cox's Bazar", 'কক্সবাজার', 21.4272, 92.0058, 'Chattogram'],
  ['Cumilla', 'কুমিল্লা', 23.4607, 91.1809, 'Chattogram'],
  ['Feni', 'ফেনী', 23.0159, 91.3976, 'Chattogram'],
  ['Noakhali', 'নোয়াখালী', 22.8696, 91.0995, 'Chattogram'],
  ['Lakshmipur', 'লক্ষ্মীপুর', 22.9425, 90.8412, 'Chattogram'],
  ['Chandpur', 'চাঁদপুর', 23.2332, 90.6713, 'Chattogram'],
  ['Brahmanbaria', 'ব্রাহ্মণবাড়িয়া', 23.9571, 91.1115, 'Chattogram'],
  ['Bandarban', 'বান্দরবান', 22.1953, 92.2184, 'Chattogram'],
  ['Rangamati', 'রাঙামাটি', 22.7324, 92.2985, 'Chattogram'],
  ['Khagrachhari', 'খাগড়াছড়ি', 23.1193, 91.9847, 'Chattogram'],

  // Rajshahi Division (8 districts)
  ['Rajshahi', 'রাজশাহী', 24.3745, 88.6042, 'Rajshahi'],
  ['Bogura', 'বগুড়া', 24.8465, 89.3776, 'Rajshahi'],
  ['Pabna', 'পাবনা', 24.0064, 89.2372, 'Rajshahi'],
  ['Sirajganj', 'সিরাজগঞ্জ', 24.4534, 89.7007, 'Rajshahi'],
  ['Natore', 'নাটোর', 24.4206, 89.0003, 'Rajshahi'],
  ['Naogaon', 'নওগাঁ', 24.7936, 88.9318, 'Rajshahi'],
  ['Chapainawabganj', 'চাঁপাইনবাবগঞ্জ', 24.5965, 88.2775, 'Rajshahi'],
  ['Joypurhat', 'জয়পুরহাট', 25.0968, 89.0227, 'Rajshahi'],

  // Khulna Division (10 districts)
  ['Khulna', 'খুলনা', 22.8456, 89.5403, 'Khulna'],
  ['Jashore', 'যশোর', 23.1664, 89.2081, 'Khulna'],
  ['Satkhira', 'সাতক্ষীরা', 22.7185, 89.0705, 'Khulna'],
  ['Bagerhat', 'বাগেরহাট', 22.6516, 89.7859, 'Khulna'],
  ['Kushtia', 'কুষ্টিয়া', 23.9013, 89.1205, 'Khulna'],
  ['Jhenaidah', 'ঝিনাইদহ', 23.5448, 89.1539, 'Khulna'],
  ['Magura', 'মাগুরা', 23.4873, 89.4199, 'Khulna'],
  ['Narail', 'নড়াইল', 23.1725, 89.5127, 'Khulna'],
  ['Chuadanga', 'চুয়াডাঙ্গা', 23.6402, 88.8418, 'Khulna'],
  ['Meherpur', 'মেহেরপুর', 23.7622, 88.6318, 'Khulna'],

  // Barishal Division (6 districts)
  ['Barishal', 'বরিশাল', 22.7010, 90.3535, 'Barishal'],
  ['Patuakhali', 'পটুয়াখালী', 22.3596, 90.3299, 'Barishal'],
  ['Bhola', 'ভোলা', 22.6859, 90.6482, 'Barishal'],
  ['Pirojpur', 'পিরোজপুর', 22.5841, 89.9720, 'Barishal'],
  ['Jhalokati', 'ঝালকাঠি', 22.6406, 90.1987, 'Barishal'],
  ['Barguna', 'বরগুনা', 22.1592, 90.1256, 'Barishal'],

  // Sylhet Division (4 districts)
  ['Sylhet', 'সিলেট', 24.8949, 91.8687, 'Sylhet'],
  ['Moulvibazar', 'মৌলভীবাজার', 24.4829, 91.7774, 'Sylhet'],
  ['Habiganj', 'হবিগঞ্জ', 24.3745, 91.4155, 'Sylhet'],
  ['Sunamganj', 'সুনামগঞ্জ', 25.0658, 91.3950, 'Sylhet'],

  // Rangpur Division (8 districts)
  ['Rangpur', 'রংপুর', 25.7439, 89.2752, 'Rangpur'],
  ['Dinajpur', 'দিনাজপুর', 25.6279, 88.6332, 'Rangpur'],
  ['Thakurgaon', 'ঠাকুরগাঁও', 26.0337, 88.4617, 'Rangpur'],
  ['Panchagarh', 'পঞ্চগড়', 26.3411, 88.5542, 'Rangpur'],
  ['Nilphamari', 'নীলফামারী', 25.9318, 88.8560, 'Rangpur'],
  ['Lalmonirhat', 'লালমনিরহাট', 25.9923, 89.2847, 'Rangpur'],
  ['Kurigram', 'কুড়িগ্রাম', 25.8054, 89.6362, 'Rangpur'],
  ['Gaibandha', 'গাইবান্ধা', 25.3288, 89.5281, 'Rangpur'],

  // Mymensingh Division (4 districts)
  ['Mymensingh', 'ময়মনসিংহ', 24.7471, 90.4203, 'Mymensingh'],
  ['Jamalpur', 'জামালপুর', 24.9375, 89.9372, 'Mymensingh'],
  ['Netrokona', 'নেত্রকোনা', 24.8710, 90.7279, 'Mymensingh'],
  ['Sherpur', 'শেরপুর', 25.0205, 90.0153, 'Mymensingh'],

  // Major Intercity Transit Hubs & Tourist Areas
  ['Dhaka (Mohakhali)', 'ঢাকা (মহাখালী)', 23.7776, 90.4054, 'Dhaka'],
  ['Dhaka (Gabtoli)', 'ঢাকা (গাবতলী)', 23.7837, 90.3442, 'Dhaka'],
  ['Dhaka (Sayedabad)', 'ঢাকা (সায়েদাবাদ)', 23.7104, 90.4252, 'Dhaka'],
  ['Dhaka (Uttara)', 'ঢাকা (উত্তরা)', 23.8759, 90.3795, 'Dhaka'],
  ['Savar', 'সাভার', 23.8583, 90.2667, 'Dhaka'],
  ['Sreemangal', 'শ্রীমঙ্গল', 24.3065, 91.7296, 'Sylhet'],
  ['Teknaf', 'টেকনাফ', 20.8624, 92.3058, 'Chattogram'],
  ['Kuakata', 'কুয়াকাটা', 21.8167, 90.1194, 'Barishal'],
  ['Benapole', 'বেনাপোল', 23.0402, 88.8981, 'Khulna'],
].map(([name, bn, lat, lng, division]) => ({ name, bn, lat, lng, division }))

export const placeByName = (name) => PLACES.find((p) => p.name === name || p.bn === name)
