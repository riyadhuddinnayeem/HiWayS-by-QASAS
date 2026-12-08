import { useEffect, useRef } from 'react'
import L from 'leaflet'
import { CircleMarker, MapContainer, Marker, Polyline, TileLayer, Tooltip, useMap, useMapEvents } from 'react-leaflet'
import 'leaflet/dist/leaflet.css'

function calcBearing(a, b) {
  if (!a || !b) return 0
  const toRad = (d) => (d * Math.PI) / 180
  const dLng = toRad(b[1] - a[1])
  const lat1 = toRad(a[0])
  const lat2 = toRad(b[0])
  const y = Math.sin(dLng) * Math.cos(lat2)
  const x = Math.cos(lat1) * Math.sin(lat2) - Math.sin(lat1) * Math.cos(lat2) * Math.cos(dLng)
  return ((Math.atan2(y, x) * 180) / Math.PI + 360) % 360
}

function carDivIcon(deg = 0) {
  return L.divIcon({
    className: 'hiways-car-icon',
    iconSize: [42, 42],
    iconAnchor: [21, 21],
    html: `<div class="hiways-car-wrap">
      <span class="hiways-car-pulse"></span>
      <svg class="hiways-car-svg" style="transform:rotate(${Math.round(deg)}deg)" width="28" height="28" viewBox="0 0 32 32" fill="none" xmlns="http://www.w3.org/2000/svg">
        <rect x="8" y="3" width="16" height="26" rx="6" fill="#141d16" stroke="#ffffff" stroke-width="2"/>
        <rect x="10.5" y="8" width="11" height="5.5" rx="2" fill="#d9c993"/>
        <rect x="10.5" y="19" width="11" height="4" rx="1.5" fill="#86a181"/>
        <circle cx="11" cy="5.5" r="1.4" fill="#f1ead6"/>
        <circle cx="21" cy="5.5" r="1.4" fill="#f1ead6"/>
      </svg>
    </div>`,
  })
}

const PICKUP_ICON = L.divIcon({
  className: 'hiways-pin-icon',
  iconSize: [30, 30],
  iconAnchor: [15, 15],
  html: `<div class="hiways-pin-wrap">
    <span class="hiways-pin-ring"></span>
    <span style="position:relative;z-index:2;width:16px;height:16px;border-radius:9999px;background:#243125;border:3px solid #ffffff;box-shadow:0 2px 6px rgba(20,29,22,0.35);"></span>
  </div>`,
})

const DROPOFF_ICON = L.divIcon({
  className: 'hiways-pin-icon',
  iconSize: [30, 30],
  iconAnchor: [15, 15],
  html: `<div class="hiways-pin-wrap">
    <span style="position:relative;z-index:2;width:16px;height:16px;border-radius:5px;transform:rotate(45deg);background:#b0634f;border:2.5px solid #ffffff;box-shadow:0 2px 6px rgba(20,29,22,0.35);"></span>
  </div>`,
})

const BD_CENTER = [23.7, 90.4]
// Strict Bangladesh bounding box covering all 64 districts
export const BD_BOUNDS = [
  [20.34, 88.0],
  [26.75, 92.75],
]

const OSM_TILE_URL = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'

export function formatDuration(min) {
  const m = Math.max(1, Math.round(Number(min) || 0))
  if (m < 60) return `${m} min`
  const h = Math.floor(m / 60)
  const rem = m % 60
  return rem ? `${h}h ${rem}m` : `${h}h`
}

function routeMidpoint(positions) {
  if (!Array.isArray(positions) || positions.length === 0) return null
  return positions[Math.floor(positions.length / 2)]
}

function Fit({ points }) {
  const map = useMap()
  const key = JSON.stringify(points.length > 40 ? [points[0], points[Math.floor(points.length / 2)], points[points.length - 1], points.length] : points)
  useEffect(() => {
    if (points.length > 1) map.fitBounds(points, { padding: [44, 44], maxZoom: 13 })
    else if (points.length === 1) map.setView(points[0], 10)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, map])
  return null
}

function Picker({ onPick }) {
  useMapEvents({
    click: (e) => {
      const { lat, lng } = e.latlng
      if (lat >= BD_BOUNDS[0][0] && lat <= BD_BOUNDS[1][0] && lng >= BD_BOUNDS[0][1] && lng <= BD_BOUNDS[1][1]) {
        onPick?.({ lat, lng })
      }
    },
  })
  return null
}

const COLORS = {
  pickup: 'var(--color-moss-600)',
  dropoff: 'var(--color-moss-950)',
  car: 'var(--color-sand-500)',
  other: 'var(--color-moss-400)',
}

/**
 * Interactive Bangladesh-locked map supporting Google-Maps-style multi-route selection.
 *
 * Props:
 *   markers:            [{ id, pos: [lat, lng], kind: 'pickup'|'dropoff'|'car'|'other', label?, active? }]
 *   lines:              [{ id, positions: [[lat, lng], ...], dashed?, active? }]
 *   routes:             [{ index, label, summary, distance_km, duration_min, polyline, toll_advisory?, is_fastest? }]
 *   selectedRouteIndex: number (default 0)
 *   onSelectRoute:      (index: number) => void — enables clicking alternative routes & ETA pills
 *   onPick:             ({ lat, lng }) => void — clicking inside Bangladesh reports coordinates
 */
export default function RouteMap({
  markers = [],
  lines = [],
  routes = [],
  selectedRouteIndex = 0,
  onSelectRoute,
  onPick,
  height = 420,
  fit = true,
  className = '',
}) {
  const prevCarPos = useRef(null)
  const carBearing = useRef(0)
  const carMarker = markers.find((m) => m.kind === 'car')
  if (carMarker?.pos) {
    const prev = prevCarPos.current
    if (prev && (Math.abs(prev[0] - carMarker.pos[0]) > 0.0001 || Math.abs(prev[1] - carMarker.pos[1]) > 0.0001)) {
      carBearing.current = calcBearing(prev, carMarker.pos)
    }
    prevCarPos.current = carMarker.pos
  }

  const routePoints = routes.flatMap((r) => (Array.isArray(r.polyline) ? r.polyline : []))
  const points = fit
    ? [...markers.map((m) => m.pos), ...lines.flatMap((l) => l.positions), ...routePoints]
    : []

  // Render unselected alternatives underneath the active route so the active route always stands out
  const orderedRoutes = [...routes].sort((a, b) => {
    const aSel = a.index === selectedRouteIndex ? 1 : 0
    const bSel = b.index === selectedRouteIndex ? 1 : 0
    return aSel - bSel
  })

  return (
    <div
      className={`isolate overflow-hidden rounded-2xl border border-moss-100 card-shadow ${onPick ? '[&_.leaflet-container]:cursor-crosshair' : ''} ${className}`}
      style={{ height }}
    >
      <MapContainer
        center={BD_CENTER}
        zoom={7}
        minZoom={6}
        maxZoom={18}
        maxBounds={BD_BOUNDS}
        maxBoundsViscosity={0.9}
        scrollWheelZoom
        style={{ height: '100%', width: '100%', background: 'var(--color-moss-100)' }}
      >
        <TileLayer
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
          url={OSM_TILE_URL}
        />
        {fit && <Fit points={points} />}
        {onPick && <Picker onPick={onPick} />}

        {/* Legacy / custom polylines */}
        {lines.map((l) => (
          <Polyline
            key={l.id}
            positions={l.positions}
            pathOptions={{
              color: l.active ? '#243125' : '#536d51',
              weight: l.active ? 5 : 3,
              opacity: l.active ? 0.95 : 0.6,
              dashArray: l.dashed ? '6 8' : undefined,
            }}
          />
        ))}

        {/* Google-Maps-style multi-route alternatives */}
        {orderedRoutes.map((r) => {
          const isSelected = r.index === selectedRouteIndex
          const positions = Array.isArray(r.polyline) ? r.polyline : []
          if (positions.length < 2) return null
          const mid = routeMidpoint(positions)
          const clickable = typeof onSelectRoute === 'function'
          const clickHandler = clickable
            ? {
                click: (e) => {
                  e.originalEvent?.stopPropagation?.()
                  onSelectRoute(r.index)
                },
              }
            : undefined

          return (
            <span key={`rt-${r.index}`}>
              {/* Crisp white casing underneath active route */}
              {isSelected && (
                <Polyline
                  positions={positions}
                  pathOptions={{ color: '#ffffff', weight: 9, opacity: 0.9 }}
                />
              )}
              <Polyline
                positions={positions}
                pathOptions={{
                  color: isSelected ? '#1f4d2e' : '#7b8f79',
                  weight: isSelected ? 5.5 : 4.5,
                  opacity: isSelected ? 0.96 : 0.72,
                  dashArray: r.source === 'fallback' ? '6 8' : undefined,
                }}
                eventHandlers={clickHandler}
              />
              {mid && routes.length > 0 && (
                <CircleMarker
                  center={mid}
                  radius={isSelected ? 5 : 4}
                  pathOptions={{
                    color: '#ffffff',
                    weight: 1.5,
                    fillColor: isSelected ? '#1f4d2e' : '#64748b',
                    fillOpacity: 1,
                  }}
                  eventHandlers={clickHandler}
                >
                  <Tooltip
                    permanent
                    direction="top"
                    offset={[0, -6]}
                    interactive={clickable}
                    className={isSelected ? 'hiways-eta-pill-active' : 'hiways-eta-pill'}
                  >
                    <span className="font-sans text-[11px] font-bold tabular-nums">
                      {formatDuration(r.duration_min)} · {Math.round(r.distance_km)} km
                    </span>
                  </Tooltip>
                </CircleMarker>
              )}
            </span>
          )
        })}

        {markers.map((m) => {
          if (m.kind === 'car') {
            return (
              <Marker key={m.id} position={m.pos} icon={carDivIcon(carBearing.current)} zIndexOffset={1000}>
                {m.label && (
                  <Tooltip direction="top" offset={[0, -16]}>
                    {m.label}
                  </Tooltip>
                )}
              </Marker>
            )
          }
          if (m.kind === 'pickup' || m.kind === 'dropoff') {
            return (
              <Marker key={m.id} position={m.pos} icon={m.kind === 'pickup' ? PICKUP_ICON : DROPOFF_ICON} zIndexOffset={500}>
                {m.label && (
                  <Tooltip direction="top" offset={[0, -12]}>
                    {m.label}
                  </Tooltip>
                )}
              </Marker>
            )
          }
          return (
            <CircleMarker
              key={m.id}
              center={m.pos}
              radius={m.active ? 9 : 7}
              pathOptions={{
                color: '#ffffff',
                weight: 2,
                fillColor: COLORS[m.kind] || COLORS.other,
                fillOpacity: 1,
              }}
            >
              {m.label && (
                <Tooltip direction="top" offset={[0, -6]}>
                  {m.label}
                </Tooltip>
              )}
            </CircleMarker>
          )
        })}
      </MapContainer>
    </div>
  )
}
