import { useState } from 'react'
import RouteMap from '../../components/RouteMap'
import { Spinner } from '../../components/ui'
import CorridorsCard from '../trips/CorridorsCard'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function DriverCorridors() {
  useTitle('Route Corridors')
  const { tick, refresh } = useRealtime()
  const { data: corridors, loading } = useFetch('/api/drivers/me/corridors', tick)
  const [activeId, setActiveId] = useState(null)

  const list = Array.isArray(corridors) ? corridors : []
  const lines = list.map((c) => ({
    id: `cor-${c.id}`,
    positions: (c.waypoints || []).map((w) => [w.lat, w.lng]),
    active: c.id === activeId || list.length === 1,
  })).filter((l) => l.positions.length > 1)

  const markers = list.flatMap((c) =>
    (c.waypoints || []).map((w, idx) => ({
      id: `cor-${c.id}-${idx}`,
      pos: [w.lat, w.lng],
      kind: idx === 0 ? 'pickup' : idx === c.waypoints.length - 1 ? 'dropoff' : 'other',
      label: `${c.name}: ${w.name || `Stop ${idx + 1}`}`,
    })),
  )

  return (
    <div className="mx-auto max-w-6xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Highway Route Corridors</h1>
        <p className="text-sm text-moss-600">Define your regular intercity highways with intermediate stops to filter Passenger Pool requests automatically.</p>
      </div>

      {lines.length > 0 && <RouteMap markers={markers} lines={lines} height={300} />}

      {loading && !corridors ? (
        <Spinner />
      ) : (
        <CorridorsCard
          corridors={list}
          selected={activeId}
          onSelect={setActiveId}
          onChanged={refresh}
        />
      )}
    </div>
  )
}
