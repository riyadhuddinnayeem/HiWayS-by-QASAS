import { PLACES } from '../data/places'
import { api } from './api'

// Search by name through our API (which asks OpenStreetMap and caches the answer)
export const searchPlaces = (q) => api(`/api/places/search?q=${encodeURIComponent(q)}`)

// The named place at a map point, or null
export const reversePlace = (lat, lng) => api(`/api/places/reverse?lat=${lat}&lng=${lng}`)

const norm = (s) => s.toLowerCase().normalize('NFKD').replace(/[^a-z0-9 ]/g, '')

/** Built-in cities that match what the user typed. Instant, works offline from the geocoder. */
export function matchCities(q, limit = 4) {
  const n = norm(q)
  if (!n) return []
  const starts = PLACES.filter((p) => norm(p.name).startsWith(n))
  const contains = PLACES.filter((p) => !norm(p.name).startsWith(n) && norm(p.name).includes(n))
  return [...starts, ...contains].slice(0, limit).map((p) => ({ ...p, detail: 'City', kind: 'city' }))
}

export const POPULAR = ['Dhaka', 'Chattogram', "Cox's Bazar", 'Sylhet', 'Rajshahi', 'Khulna', 'Barishal', 'Rangpur']
  .map((n) => PLACES.find((p) => p.name === n))
  .map((p) => ({ ...p, detail: 'City', kind: 'city' }))

// Recently chosen places, kept in this browser only
const KEY = 'hiways_recent_places'

export function getRecent() {
  try {
    const list = JSON.parse(localStorage.getItem(KEY) || '[]')
    return Array.isArray(list) ? list.filter((p) => p && p.name && Number.isFinite(p.lat) && Number.isFinite(p.lng)) : []
  } catch {
    return []
  }
}

export function addRecent(place) {
  try {
    const item = { name: place.name, detail: place.detail || '', lat: place.lat, lng: place.lng, kind: place.kind || 'place' }
    const list = [item, ...getRecent().filter((p) => p.name !== item.name)].slice(0, 5)
    localStorage.setItem(KEY, JSON.stringify(list))
  } catch {
    /* private mode: recents are a convenience only */
  }
}
