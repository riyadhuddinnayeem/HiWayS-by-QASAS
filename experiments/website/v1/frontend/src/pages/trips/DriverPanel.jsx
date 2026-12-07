import { useState } from 'react'
import DriverVerificationCard from '../../components/DriverVerificationCard'
import PlaceField from '../../components/PlaceField'
import RouteMap from '../../components/RouteMap'
import { Alert, Button, Card, Field, Select, Spinner, StatusBadge, money } from '../../components/ui'
import { latlng, nearestPlaceName } from '../../lib/geo'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import ActiveRide from './ActiveRide'
import CorridorsCard from './CorridorsCard'
import PoolCard from './PoolCard'
import VehicleCard from './VehicleCard'

function PoolFilters({ corridors, filter, setFilter }) {
  const modes = [['all', 'Open pool'], ['corridor', 'My corridor'], ['near', 'Near a place']]
  return (
    <div className="rounded-2xl bg-moss-50 p-4">
      <div role="tablist" aria-label="Pool filter" className="flex flex-wrap gap-2">
        {modes.map(([key, label]) => (
          <button key={key} role="tab" aria-selected={filter.mode === key} onClick={() => setFilter({ ...filter, mode: key })}
            className={`rounded-full px-4 py-1.5 text-sm font-semibold transition-colors ${filter.mode === key ? 'bg-moss-900 text-white' : 'bg-white text-moss-800 hover:bg-moss-100'}`}>{label}</button>
        ))}
      </div>
      {filter.mode === 'corridor' && (
        <div className="mt-3">
          {corridors?.length ? (
            <Select value={filter.corridorId || ''} onChange={(e) => setFilter({ ...filter, corridorId: e.target.value })} aria-label="Corridor">
              <option value="">Choose a corridor</option>
              {corridors.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
            </Select>
          ) : <p className="text-sm text-moss-700">Save a route corridor first (below), then filter the pool by it.</p>}
        </div>
      )}
      <div className="mt-3 grid gap-3 sm:grid-cols-2">
        <Field label="Sort by">
          <Select value={filter.sort} onChange={(e) => setFilter({ ...filter, sort: e.target.value })}>
            <option value="newest">Newest first</option>
            <option value="pickup">Soonest pickup</option>
          </Select>
        </Field>
        <Field label="Pickup within">
          <Select value={filter.within} onChange={(e) => setFilter({ ...filter, within: e.target.value })}>
            <option value="">Any time</option>
            {[[2, '2 hours'], [6, '6 hours'], [24, 'Today and tonight (24 h)'], [72, '3 days'], [168, '7 days']].map(([h, l]) => <option key={h} value={h}>{l}</option>)}
          </Select>
        </Field>
      </div>
      {filter.mode === 'near' && (
        <div className="mt-3 grid gap-3 sm:grid-cols-[1fr_8rem]">
          <PlaceField label="Pickups near" value={filter.near} onChange={(near) => setFilter({ ...filter, near })} />
          <Field label="Within">
            <Select value={filter.radius} onChange={(e) => setFilter({ ...filter, radius: Number(e.target.value) })}>{[10, 25, 50, 100].map((r) => <option key={r} value={r}>{r} km</option>)}</Select>
          </Field>
        </div>
      )}
    </div>
  )
}

export default function DriverPanel() {
  const { tick, locations } = useRealtime()
  const [rk, setRk] = useState(0)
  const key = tick + rk
  const bump = () => setRk((k) => k + 1)

  const [filter, setFilter] = useState({ mode: 'all', corridorId: '', near: null, radius: 50, sort: 'newest', within: '' })
  const [selected, setSelected] = useState(null)

  const vehicle = useFetch('/api/drivers/me/vehicle', key)
  const corridors = useFetch('/api/drivers/me/corridors', key)
  const rides = useFetch('/api/rides', key) // the running ride first, then the waiting ones by planned start
  const bids = useFetch('/api/bids/mine', key)

  const hasVehicle = !!vehicle.data
  const params = new URLSearchParams()
  if (filter.mode === 'corridor' && filter.corridorId) params.set('corridor_id', filter.corridorId)
  if (filter.mode === 'near' && filter.near) {
    params.set('near_lat', filter.near.lat)
    params.set('near_lng', filter.near.lng)
    params.set('radius_km', filter.radius)
  }
  if (filter.sort !== 'newest') params.set('sort', filter.sort)
  if (filter.within) params.set('leaving_within_hours', filter.within)
  const poolPath = params.toString() ? `/api/pool?${params}` : '/api/pool'
  const pool = useFetch(hasVehicle ? poolPath : '/api/drivers/me/vehicle', key)

  if (vehicle.loading) return <Spinner />
  if (vehicle.error) return <Alert>{vehicle.error}</Alert>
  if (!hasVehicle) return <div className="mx-auto max-w-xl"><VehicleCard first onSaved={bump} /></div>

  const requests = Array.isArray(pool.data) ? pool.data : []
  const myBids = (bids.data || []).filter((b) => b.status === 'pending')
  const rideList = Array.isArray(rides.data) ? rides.data : []

  // Map: pool requests, the chosen corridor, and the driver's rides
  const markers = []
  const lines = []
  const corridor = filter.mode === 'corridor' && corridors.data?.find((c) => String(c.id) === String(filter.corridorId))
  if (corridor) lines.push({ id: 'corr', positions: [latlng(corridor.origin), ...corridor.via.map(latlng), latlng(corridor.destination)] })
  requests.forEach((r) => {
    lines.push({ id: `r${r.id}`, positions: [latlng(r.pickup), latlng(r.dropoff)], dashed: true, active: selected === r.id })
    markers.push({ id: `p${r.id}`, pos: latlng(r.pickup), kind: 'pickup', active: selected === r.id, label: `${r.pickup.name || 'Pickup'}: ${money(r.offered_fare)}` })
    if (selected === r.id) markers.push({ id: `d${r.id}`, pos: latlng(r.dropoff), kind: 'dropoff', label: r.dropoff.name || 'Drop-off' })
  })
  rideList.forEach((ride) => {
    ride.bookings.filter((b) => ['confirmed', 'onboard'].includes(b.status)).forEach((b) => {
      if (b.status === 'confirmed') markers.push({ id: `bp${b.id}`, pos: latlng(b.pickup), kind: 'pickup', label: `Pick up ${b.passenger?.first_name}` })
      markers.push({ id: `bd${b.id}`, pos: latlng(b.dropoff), kind: 'dropoff', label: `Drop ${b.passenger?.first_name}` })
    })
    const where = locations[ride.id] || ride.location
    if (where && ride.status === 'in_progress') markers.push({ id: `me${ride.id}`, pos: [where.lat, where.lng], kind: 'car', label: 'You' })
  })

  return (
    <div className="space-y-6">
      {rideList.map((ride, i) => (
        <ActiveRide key={ride.id} ride={ride} title={i === 0 ? 'Your ride' : 'Upcoming ride'} onChanged={bump} />
      ))}

      <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]">
        <div className="space-y-4">
          <div className="flex items-end justify-between gap-3">
            <div>
              <h2 className="text-xl font-extrabold tracking-tight">Passenger Pool</h2>
              <p className="text-sm text-moss-700">Open requests for your vehicle class. New ones appear live.</p>
            </div>
            <span className="text-sm font-semibold text-moss-600">{requests.length} open</span>
          </div>
          <PoolFilters corridors={corridors.data} filter={filter} setFilter={setFilter} />
          {pool.error && <Alert>{pool.error}</Alert>}
          {pool.loading && !pool.data && <Spinner />}
          {requests.map((r) => <PoolCard key={r.id} r={r} selected={selected === r.id} onSelect={setSelected} onChanged={bump} />)}
          {pool.data && !requests.length && (
            <Card className="border-dashed bg-moss-50 p-8 text-center text-sm text-moss-700">
              {filter.mode === 'all' ? 'No open requests right now. Keep this page open: new requests show up instantly.' : 'No requests match this filter. Try the open pool.'}
            </Card>
          )}
        </div>
        <div>
          <div className="lg:sticky lg:top-24">
            <RouteMap markers={markers} lines={lines} height={460} />
          </div>
        </div>
      </div>

      <div className="grid gap-6 lg:grid-cols-2">
        <VehicleCard vehicle={vehicle.data} onSaved={bump} />
        <CorridorsCard corridors={corridors.data} onChanged={bump} />
      </div>

      <DriverVerificationCard />

      {myBids.length > 0 && (
        <Card className="p-5">
          <h2 className="text-lg font-bold">Your pending counter-bids</h2>
          <ul className="mt-3 divide-y divide-moss-100 text-sm">
            {myBids.map((b) => (
              <li key={b.id} className="flex flex-wrap items-center justify-between gap-2 py-2.5">
                <span>{nearestPlaceName(b.request.pickup)} to {nearestPlaceName(b.request.dropoff)} · offer {money(b.request.offered_fare)}</span>
                <span className="flex items-center gap-2"><strong>{money(b.amount)}</strong><StatusBadge status={b.status} /></span>
              </li>
            ))}
          </ul>
        </Card>
      )}
    </div>
  )
}
