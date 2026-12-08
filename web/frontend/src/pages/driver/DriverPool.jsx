import { useState } from 'react'
import PlaceField from '../../components/PlaceField'
import RouteMap from '../../components/RouteMap'
import { Alert, Badge, Button, Card, Field, Input, Select, Spinner, money } from '../../components/ui'
import PoolCard from '../trips/PoolCard'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function DriverPool() {
  useTitle('Passenger Pool')
  const { tick, refresh } = useRealtime()
  const { data: corridors } = useFetch('/api/drivers/me/corridors', tick)
  const { data: vehicle } = useFetch('/api/drivers/me/vehicle', tick)

  const [scope, setScope] = useState('open') // 'open' | 'corridor' | 'near'
  const [corridorId, setCorridorId] = useState('')
  const [nearPlace, setNearPlace] = useState(null)
  const [radiusKm, setRadiusKm] = useState('30')
  const [modeFilter, setModeFilter] = useState('all') // 'all' | 'shared' | 'private_full'
  const [comfortFilter, setComfortFilter] = useState('all') // 'all' | 'ac' | 'women_only'
  const [selectedId, setSelectedId] = useState(null)

  const qs = new URLSearchParams()
  if (scope === 'corridor' && corridorId) qs.set('corridor_id', corridorId)
  if (scope === 'near' && nearPlace) {
    qs.set('near_lat', String(nearPlace.lat))
    qs.set('near_lng', String(nearPlace.lng))
    qs.set('radius_km', radiusKm)
  }
  const url = `/api/pool${qs.toString() ? `?${qs.toString()}` : ''}`
  const { data: pool, loading, error } = useFetch(url, tick)

  const rawList = Array.isArray(pool) ? pool : []
  const filtered = rawList.filter((r) => {
    if (modeFilter !== 'all' && (r.trip_mode || 'shared') !== modeFilter) return false
    if (comfortFilter === 'ac' && !r.ac_preferred) return false
    if (comfortFilter === 'women_only' && r.pool_preference !== 'women_only') return false
    return true
  })

  const selected = filtered.find((r) => r.id === selectedId) || filtered[0]
  const markers = filtered.flatMap((r) => [
    { id: `p-${r.id}`, pos: [r.pickup.lat, r.pickup.lng], kind: 'pickup', label: `${r.pickup.name} (${money(r.offered_fare)})`, active: r.id === selected?.id },
    { id: `d-${r.id}`, pos: [r.dropoff.lat, r.dropoff.lng], kind: 'dropoff', label: r.dropoff.name, active: r.id === selected?.id },
  ])
  const lines = filtered.map((r) => ({
    id: `l-${r.id}`,
    positions: [[r.pickup.lat, r.pickup.lng], [r.dropoff.lat, r.dropoff.lng]],
    active: r.id === selected?.id,
    dashed: r.id !== selected?.id,
  }))

  return (
    <div className="flex min-h-[calc(100vh-3.5rem)] flex-col lg:min-h-screen lg:flex-row">
      {/* Left Pool List & Filters */}
      <div className="w-full shrink-0 border-b border-moss-200 bg-moss-50 p-4 sm:p-5 lg:h-screen lg:w-[480px] lg:overflow-y-auto lg:border-b-0 lg:border-r">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-xl font-extrabold tracking-tight text-moss-950">Passenger Pool</h1>
            <p className="text-xs text-moss-600">Accept offers immediately or send a counter-bid (max 3 pending).</p>
          </div>
          {vehicle && <Badge tone="moss">{vehicle.category}</Badge>}
        </div>

        {/* Scope Tabs */}
        <div className="mt-4 grid grid-cols-3 rounded-xl bg-moss-200/60 p-1">
          {[['open', 'All Open'], ['corridor', 'My Corridor'], ['near', 'Near Place']].map(([k, l]) => (
            <button
              key={k}
              type="button"
              onClick={() => setScope(k)}
              className={`rounded-lg py-1.5 text-xs font-bold transition-colors ${scope === k ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700'}`}
            >
              {l}
            </button>
          ))}
        </div>

        {scope === 'corridor' && (
          <div className="mt-3">
            <Field label="Saved corridor">
              <Select value={corridorId} onChange={(e) => setCorridorId(e.target.value)}>
                <option value="">Select a corridor...</option>
                {(corridors || []).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
              </Select>
            </Field>
          </div>
        )}

        {scope === 'near' && (
          <div className="mt-3 grid grid-cols-[1fr_6rem] gap-2">
            <PlaceField label="Center point" value={nearPlace} onChange={setNearPlace} />
            <Field label="Radius km">
              <Input type="number" min="5" max="200" value={radiusKm} onChange={(e) => setRadiusKm(e.target.value)} />
            </Field>
          </div>
        )}

        {/* Mode & Comfort Filters */}
        <div className="mt-3 grid grid-cols-2 gap-2">
          <Select value={modeFilter} onChange={(e) => setModeFilter(e.target.value)} className="py-2 text-xs" aria-label="Filter by trip mode">
            <option value="all">All Modes</option>
            <option value="shared">Shared Pool Only</option>
            <option value="private_full">Full-Car Private Only</option>
          </Select>
          <Select value={comfortFilter} onChange={(e) => setComfortFilter(e.target.value)} className="py-2 text-xs" aria-label="Filter by comfort">
            <option value="all">All Preferences</option>
            <option value="ac">AC Preferred</option>
            <option value="women_only">Women-Only Pool</option>
          </Select>
        </div>

        {error && <div className="mt-4"><Alert>{error}</Alert></div>}
        {loading && !pool && <Spinner />}

        <div className="mt-4 space-y-3">
          {filtered.map((r) => (
            <PoolCard key={r.id} r={r} selected={selected?.id === r.id} onSelect={setSelectedId} onChanged={refresh} />
          ))}
          {!loading && filtered.length === 0 && (
            <Card className="p-6 text-center text-sm text-moss-600">
              No open passenger requests match your current filters.
            </Card>
          )}
        </div>
      </div>

      {/* Right Live Map */}
      <div className="min-h-[360px] flex-1 bg-moss-100 lg:h-screen">
        <RouteMap markers={markers} lines={lines} height="100%" className="h-full rounded-none border-0 shadow-none" />
      </div>
    </div>
  )
}
