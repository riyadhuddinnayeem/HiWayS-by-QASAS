// Vehicle classes of the animation. Rates come from the HiWayS rate card (backend/app/services/fare.py):
// the fare per km falls from the maximum on short trips (30 km) to the minimum on long ones (300 km).
// `seats` is a typical seating inside the rate-card range; `length` is the drawn size of the vehicle (sedan smallest).
export const VEHICLES = {
  sedan: { label: 'Sedan', model: 'Axio / Premio', seats: 4, fareMin: 25, fareMax: 50, length: 16, width: 9, speed: 10 },
  microbus: { label: 'Microbus', model: 'Noah / HiAce', seats: 10, fareMin: 40, fareMax: 70, length: 21, width: 11, speed: 9 },
  // Noah and HiAce are the two vehicles of the rate card's "Standard Microbus (Noah / HiAce)" class
  noah: { label: 'Noah', model: 'Toyota Noah', rate: 'microbus', seats: 8, fareMin: 40, fareMax: 70, length: 20, width: 10, speed: 9.5 },
  hiace: { label: 'HiAce', model: 'Toyota HiAce', rate: 'microbus', seats: 11, fareMin: 40, fareMax: 70, length: 24, width: 11, speed: 9 },
  suv: { label: 'Prado', model: 'Luxury SUV', seats: 7, fareMin: 80, fareMax: 150, length: 24, width: 12.5, speed: 9.5 },
  coaster: { label: 'Coaster', model: 'Tourist minibus', seats: 26, fareMin: 80, fareMax: 130, length: 32, width: 12.5, speed: 8 },
}

const SHORT_KM = 30
const LONG_KM = 300

export function perKm(category, km) {
  const v = VEHICLES[VEHICLES[category].rate ?? category]
  const w = km <= SHORT_KM ? 0 : km >= LONG_KM ? 1 : (Math.log(km) - Math.log(SHORT_KM)) / (Math.log(LONG_KM) - Math.log(SHORT_KM))
  return v.fareMax - (v.fareMax - v.fareMin) * w
}

/** Fare for a trip in BDT, rounded to 5 like the real engine. */
export function fareFor(category, km) {
  return Math.round((perKm(category, Math.max(km, 5)) * Math.max(km, 5)) / 5) * 5
}
