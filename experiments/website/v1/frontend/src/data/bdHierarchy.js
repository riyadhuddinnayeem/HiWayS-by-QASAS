// Structured Bangladesh Division -> District -> Upazila / Highway Hub hierarchy
export const BD_DIVISIONS = [
  {
    name: 'Dhaka',
    bn: 'ঢাকা',
    districts: [
      {
        name: 'Dhaka',
        upazilas: [
          { name: 'Dhaka (Mohakhali)', lat: 23.7776, lng: 90.4054 },
          { name: 'Dhaka (Gabtoli)', lat: 23.7837, lng: 90.3442 },
          { name: 'Dhaka (Sayedabad)', lat: 23.7151, lng: 90.4265 },
          { name: 'Dhaka (Uttara / Abdullahpur)', lat: 23.8794, lng: 90.4003 },
          { name: 'Savar', lat: 23.8583, lng: 90.2667 },
          { name: 'Keraniganj', lat: 23.6947, lng: 90.3711 },
        ],
      },
      {
        name: 'Gazipur',
        upazilas: [
          { name: 'Gazipur Chowrasta', lat: 23.9904, lng: 90.3812 },
          { name: 'Tongi', lat: 23.8979, lng: 90.4023 },
          { name: 'Kaliakair', lat: 24.075, lng: 90.2167 },
          { name: 'Sreepur', lat: 24.1997, lng: 90.4814 },
        ],
      },
      {
        name: 'Narayanganj',
        upazilas: [
          { name: 'Narayanganj Sadar', lat: 23.6238, lng: 90.5 },
          { name: 'Kanchpur', lat: 23.7042, lng: 90.5177 },
          { name: 'Sonargaon', lat: 23.65, lng: 90.6167 },
        ],
      },
      {
        name: 'Tangail',
        upazilas: [
          { name: 'Tangail Sadar', lat: 24.2513, lng: 89.9167 },
          { name: 'Mirzapur', lat: 24.1083, lng: 90.0917 },
          { name: 'Elenga', lat: 24.3358, lng: 89.9219 },
        ],
      },
      {
        name: 'Faridpur',
        upazilas: [
          { name: 'Faridpur Sadar', lat: 23.607, lng: 89.8429 },
          { name: 'Bhanga', lat: 23.385, lng: 89.9833 },
        ],
      },
      {
        name: 'Munshiganj',
        upazilas: [
          { name: 'Mawa (Padma Bridge North)', lat: 23.4706, lng: 90.2633 },
          { name: 'Munshiganj Sadar', lat: 23.5422, lng: 90.5305 },
        ],
      },
      {
        name: 'Madaripur',
        upazilas: [
          { name: 'Madaripur Sadar', lat: 23.1641, lng: 90.1896 },
          { name: 'Shibchar', lat: 23.3508, lng: 90.1636 },
        ],
      },
      {
        name: 'Gopalganj',
        upazilas: [
          { name: 'Gopalganj Sadar', lat: 23.005, lng: 89.8266 },
          { name: 'Tungipara', lat: 22.9006, lng: 89.8839 },
        ],
      },
      {
        name: 'Kishoreganj',
        upazilas: [
          { name: 'Kishoreganj Sadar', lat: 24.426, lng: 90.7766 },
          { name: 'Bhairab', lat: 24.0524, lng: 90.9764 },
        ],
      },
    ],
  },
  {
    name: 'Chattogram',
    bn: 'চট্টগ্রাম',
    districts: [
      {
        name: 'Chattogram',
        upazilas: [
          { name: 'Chattogram (GEC / Dampara)', lat: 22.3569, lng: 91.8215 },
          { name: 'Chattogram (AK Khan)', lat: 22.3694, lng: 91.7822 },
          { name: 'Sitakunda', lat: 22.62, lng: 91.66 },
          { name: 'Mirsharai', lat: 22.7722, lng: 91.575 },
          { name: 'Patiya', lat: 22.295, lng: 91.979 },
        ],
      },
      {
        name: "Cox's Bazar",
        upazilas: [
          { name: "Cox's Bazar (Kolatoli)", lat: 21.4184, lng: 91.9832 },
          { name: 'Chakaria', lat: 21.7858, lng: 92.0778 },
          { name: 'Teknaf', lat: 20.8624, lng: 92.3058 },
        ],
      },
      {
        name: 'Cumilla',
        upazilas: [
          { name: 'Cumilla (Paduar Bazar)', lat: 23.4375, lng: 91.1869 },
          { name: 'Daudkandi', lat: 23.5333, lng: 90.7167 },
          { name: 'Chandina', lat: 23.4833, lng: 91.0083 },
        ],
      },
      {
        name: 'Feni',
        upazilas: [
          { name: 'Feni (Mohipal)', lat: 23.0159, lng: 91.3845 },
          { name: 'Daganbhuiyan', lat: 22.9367, lng: 91.3053 },
        ],
      },
      {
        name: 'Noakhali',
        upazilas: [
          { name: 'Maijdee (Noakhali Sadar)', lat: 22.8696, lng: 91.0995 },
          { name: 'Begumganj (Chowmuhani)', lat: 22.9417, lng: 91.1233 },
        ],
      },
      {
        name: 'Brahmanbaria',
        upazilas: [
          { name: 'Brahmanbaria Sadar', lat: 23.9571, lng: 91.1115 },
          { name: 'Ashuganj', lat: 24.0333, lng: 91.0 },
        ],
      },
      {
        name: 'Bandarban',
        upazilas: [{ name: 'Bandarban Sadar', lat: 22.1953, lng: 92.2184 }],
      },
      {
        name: 'Rangamati',
        upazilas: [{ name: 'Rangamati Sadar', lat: 22.7324, lng: 92.2985 }],
      },
    ],
  },
  {
    name: 'Sylhet',
    bn: 'সিলেট',
    districts: [
      {
        name: 'Sylhet',
        upazilas: [
          { name: 'Sylhet (Kadamtali)', lat: 24.8864, lng: 91.8712 },
          { name: 'Sylhet (Zindabazar)', lat: 24.8949, lng: 91.8687 },
          { name: 'Jaflong', lat: 25.1634, lng: 92.0175 },
        ],
      },
      {
        name: 'Moulvibazar',
        upazilas: [
          { name: 'Moulvibazar Sadar', lat: 24.4829, lng: 91.7774 },
          { name: 'Sreemangal', lat: 24.3065, lng: 91.7296 },
        ],
      },
      {
        name: 'Habiganj',
        upazilas: [
          { name: 'Habiganj Sadar', lat: 24.3745, lng: 91.4155 },
          { name: 'Shaistaganj', lat: 24.2747, lng: 91.4486 },
        ],
      },
      {
        name: 'Sunamganj',
        upazilas: [{ name: 'Sunamganj Sadar', lat: 25.0658, lng: 91.395 }],
      },
    ],
  },
  {
    name: 'Rajshahi',
    bn: 'রাজশাহী',
    districts: [
      {
        name: 'Rajshahi',
        upazilas: [
          { name: 'Rajshahi (Zero Point)', lat: 24.3636, lng: 88.6241 },
          { name: 'Natore', lat: 24.4206, lng: 89.0003 },
        ],
      },
      {
        name: 'Bogura',
        upazilas: [
          { name: 'Bogura (Satmatha)', lat: 24.8465, lng: 89.3776 },
          { name: 'Sherpur', lat: 24.6717, lng: 89.4208 },
        ],
      },
      {
        name: 'Sirajganj',
        upazilas: [
          { name: 'Sirajganj (Hatikamrul)', lat: 24.4239, lng: 89.5758 },
          { name: 'Sirajganj Sadar', lat: 24.4534, lng: 89.7007 },
        ],
      },
      {
        name: 'Pabna',
        upazilas: [
          { name: 'Pabna Sadar', lat: 24.0064, lng: 89.2372 },
          { name: 'Ishwardi', lat: 24.1286, lng: 89.0657 },
        ],
      },
      {
        name: 'Naogaon',
        upazilas: [{ name: 'Naogaon Sadar', lat: 24.7936, lng: 88.9318 }],
      },
    ],
  },
  {
    name: 'Khulna',
    bn: 'খুলনা',
    districts: [
      {
        name: 'Khulna',
        upazilas: [
          { name: 'Khulna (Sonadanga)', lat: 22.8158, lng: 89.5467 },
          { name: 'Khulna (Shib Bari)', lat: 22.82, lng: 89.5536 },
        ],
      },
      {
        name: 'Jashore',
        upazilas: [
          { name: 'Jashore Sadar', lat: 23.1664, lng: 89.2081 },
          { name: 'Benapole', lat: 23.0439, lng: 88.8981 },
        ],
      },
      {
        name: 'Kushtia',
        upazilas: [{ name: 'Kushtia Sadar', lat: 23.9013, lng: 89.1205 }],
      },
      {
        name: 'Satkhira',
        upazilas: [{ name: 'Satkhira Sadar', lat: 22.7185, lng: 89.0705 }],
      },
    ],
  },
  {
    name: 'Barishal',
    bn: 'বরিশাল',
    districts: [
      {
        name: 'Barishal',
        upazilas: [
          { name: 'Barishal (Nathullabad)', lat: 22.7155, lng: 90.3497 },
          { name: 'Barishal Sadar', lat: 22.701, lng: 90.3535 },
        ],
      },
      {
        name: 'Patuakhali',
        upazilas: [
          { name: 'Patuakhali Sadar', lat: 22.3596, lng: 90.3299 },
          { name: 'Kuakata', lat: 21.8167, lng: 90.1167 },
        ],
      },
    ],
  },
  {
    name: 'Rangpur',
    bn: 'রংপুর',
    districts: [
      {
        name: 'Rangpur',
        upazilas: [
          { name: 'Rangpur (Modern Mor)', lat: 25.7222, lng: 89.2611 },
          { name: 'Rangpur Sadar', lat: 25.7439, lng: 89.2752 },
        ],
      },
      {
        name: 'Dinajpur',
        upazilas: [{ name: 'Dinajpur Sadar', lat: 25.6279, lng: 88.6332 }],
      },
      {
        name: 'Thakurgaon',
        upazilas: [{ name: 'Thakurgaon Sadar', lat: 26.0337, lng: 88.4617 }],
      },
      {
        name: 'Panchagarh',
        upazilas: [{ name: 'Panchagarh Sadar', lat: 26.3411, lng: 88.5542 }],
      },
    ],
  },
  {
    name: 'Mymensingh',
    bn: 'ময়মনসিংহ',
    districts: [
      {
        name: 'Mymensingh',
        upazilas: [
          { name: 'Mymensingh (Maskanda)', lat: 24.7325, lng: 90.4175 },
          { name: 'Bhaluka', lat: 24.375, lng: 90.3783 },
        ],
      },
      {
        name: 'Jamalpur',
        upazilas: [{ name: 'Jamalpur Sadar', lat: 24.9375, lng: 89.9372 }],
      },
    ],
  },
]
