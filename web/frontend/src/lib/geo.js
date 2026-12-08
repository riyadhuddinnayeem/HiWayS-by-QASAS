// Same maths as backend/app/services/geo.py, so the estimate on screen matches what the server checks.
const R = 6371.0088
const rad = (d) => (d * Math.PI) / 180

export function haversineKm(a, b) {
  const dp = rad(b.lat - a.lat)
  const dl = rad(b.lng - a.lng)
  const h = Math.sin(dp / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dl / 2) ** 2
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h)))
}

export const ROAD_FACTOR = 1.25
export const roadKm = (a, b) => Math.round(haversineKm(a, b) * ROAD_FACTOR * 10) / 10

// Nearest quick-pick place, to give a clicked map point a readable name
import { PLACES } from '../data/places'
export function nearestPlaceName(point) {
  let best = null
  for (const p of PLACES) {
    const d = haversineKm(point, p)
    if (!best || d < best.d) best = { d, name: p.name }
  }
  return best && best.d <= 40 ? (best.d < 5 ? best.name : `Near ${best.name}`) : 'Selected point'
}

export const latlng = (p) => [p.lat, p.lng]
