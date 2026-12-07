import { useEffect } from 'react'
import { CircleMarker, MapContainer, Polyline, TileLayer, Tooltip, useMap, useMapEvents } from 'react-leaflet'
import 'leaflet/dist/leaflet.css'

const BD_CENTER = [23.7, 90.4]

function Fit({ points }) {
  const map = useMap()
  const key = JSON.stringify(points)
  useEffect(() => {
    if (points.length > 1) map.fitBounds(points, { padding: [44, 44], maxZoom: 11 })
    else if (points.length === 1) map.setView(points[0], 9)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, map])
  return null
}

function Picker({ onPick }) {
  useMapEvents({ click: (e) => onPick?.({ lat: e.latlng.lat, lng: e.latlng.lng }) })
  return null
}

const COLORS = {
  pickup: 'var(--color-moss-600)',
  dropoff: 'var(--color-moss-950)',
  car: 'var(--color-sand-500)',
  other: 'var(--color-moss-400)',
}

/**
 * markers: [{ id, pos: [lat, lng], kind: 'pickup' | 'dropoff' | 'car' | 'other', label?, active? }]
 * lines:   [{ id, positions: [[lat, lng], ...], dashed?, active? }]
 * onPick:  when given, clicking the map reports { lat, lng } (crosshair cursor)
 */
export default function RouteMap({ markers = [], lines = [], onPick, height = 420, fit = true, className = '' }) {
  const points = fit ? [...markers.map((m) => m.pos), ...lines.flatMap((l) => l.positions)] : []
  return (
    <div className={`isolate overflow-hidden rounded-2xl border border-moss-100 card-shadow ${onPick ? '[&_.leaflet-container]:cursor-crosshair' : ''} ${className}`} style={{ height }}>
      <MapContainer center={BD_CENTER} zoom={7} scrollWheelZoom style={{ height: '100%', width: '100%', background: 'var(--color-moss-100)' }}>
        <TileLayer attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png" />
        {fit && <Fit points={points} />}
        {onPick && <Picker onPick={onPick} />}
        {lines.map((l) => (
          <Polyline
            key={l.id}
            positions={l.positions}
            pathOptions={{ color: l.active ? '#243125' : '#536d51', weight: l.active ? 5 : 3, opacity: l.active ? 0.95 : 0.6, dashArray: l.dashed ? '6 8' : undefined }}
          />
        ))}
        {markers.map((m) => (
          <CircleMarker
            key={m.id}
            center={m.pos}
            radius={m.kind === 'car' ? 9 : m.active ? 9 : 7}
            pathOptions={{ color: '#ffffff', weight: 2, fillColor: COLORS[m.kind] || COLORS.other, fillOpacity: 1 }}
          >
            {m.label && <Tooltip direction="top" offset={[0, -6]}>{m.label}</Tooltip>}
          </CircleMarker>
        ))}
      </MapContainer>
    </div>
  )
}
