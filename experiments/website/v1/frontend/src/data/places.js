// Quick-pick places for choosing pickup, drop-off and corridor points without typing coordinates.
// Approximate city-centre coordinates. Passengers can also click anywhere on the map.
export const PLACES = [
  ['Dhaka', 23.8103, 90.4125], ['Chattogram', 22.3569, 91.7832], ["Cox's Bazar", 21.4272, 91.978],
  ['Sylhet', 24.8949, 91.8687], ['Rajshahi', 24.3745, 88.6042], ['Khulna', 22.8456, 89.5403],
  ['Barishal', 22.701, 90.3535], ['Rangpur', 25.7439, 89.2752], ['Mymensingh', 24.7471, 90.4203],
  ['Cumilla', 23.4607, 91.1809], ['Feni', 23.0159, 91.3976], ['Noakhali', 22.8696, 91.0995],
  ['Bogura', 24.8465, 89.3776], ['Dinajpur', 25.6279, 88.6332], ['Jashore', 23.1664, 89.2081],
  ['Kushtia', 23.9013, 89.1205], ['Pabna', 24.0064, 89.2372], ['Tangail', 24.2513, 89.9167],
  ['Narayanganj', 23.6238, 90.5], ['Gazipur', 23.9999, 90.4203], ['Faridpur', 23.607, 89.8429],
  ['Brahmanbaria', 23.9571, 91.1115], ['Chandpur', 23.2332, 90.6713], ['Bandarban', 22.1953, 92.2184],
  ['Rangamati', 22.7324, 92.2985], ['Teknaf', 20.8624, 92.3058], ['Habiganj', 24.3745, 91.4155],
  ['Moulvibazar', 24.4829, 91.7774], ['Sreemangal', 24.3065, 91.7296], ['Jamalpur', 24.9375, 89.9372],
  ['Kishoreganj', 24.426, 90.7766], ['Patuakhali', 22.3596, 90.3299], ['Satkhira', 22.7185, 89.0705],
  ['Sirajganj', 24.4534, 89.7007], ['Naogaon', 24.7936, 88.9318], ['Thakurgaon', 26.0337, 88.4617],
  ['Panchagarh', 26.3411, 88.5542], ['Sunamganj', 25.0658, 91.395], ['Lakshmipur', 22.9425, 90.8412],
  ['Gopalganj', 23.005, 89.8266], ['Madaripur', 23.1641, 90.1896], ['Munshiganj', 23.5422, 90.5305],
].map(([name, lat, lng]) => ({ name, lat, lng }))

export const placeByName = (name) => PLACES.find((p) => p.name === name)
