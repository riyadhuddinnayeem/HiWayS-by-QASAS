import { useEffect, useState } from 'react'
import { CircleMarker, MapContainer, Polyline, TileLayer, Tooltip, useMap, useMapEvents } from 'react-leaflet'
import 'leaflet/dist/leaflet.css'

const BD_CENTER = [23.7, 90.4]
// Strict Bangladesh bounding box covering all 64 districts
export const BD_BOUNDS = [
  [20.34, 88.0],
  [26.75, 92.75],
]

const CARTO_VOYAGER_URL = 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png'
const OSM_FALLBACK_URL = 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png'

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
  const [tileUrl, setTileUrl] = useState(CARTO_VOYAGER_URL)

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
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> &copy; <a href="https://carto.com/">CARTO</a>'
          url={tileUrl}
          eventHandlers={{
            tileerror: () => {
              if (tileUrl !== OSM_FALLBACK_URL) setTileUrl(OSM_FALLBACK_URL)
            },
          }}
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

        {markers.map((m) => (
          <CircleMarker
            key={m.id}
            center={m.pos}
            radius={m.kind === 'car' ? 9 : m.active ? 9 : 7}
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
        ))}
      </MapContainer>
    </div>
  )
}
