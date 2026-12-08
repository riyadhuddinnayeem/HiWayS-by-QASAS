import { useState } from 'react'
import RouteMap from '../../components/RouteMap'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money, timeLeft } from '../../components/ui'
import { GivenRating, RatingBadge } from '../../components/Stars'
import { api } from '../../lib/api'
import { haversineKm, nearestPlaceName } from '../../lib/geo'
import { reversePlace } from '../../lib/places'
import { formatWhen } from '../../lib/time'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import RequestForm from './RequestForm'

const routeName = (r) => `${r.pickup.name || 'Pickup'} to ${r.dropoff.name || 'Drop-off'}`
const delta = (amount, base) => {
  const d = amount - base
  return d === 0 ? 'your offer' : `${d > 0 ? '+' : '-'}${money(Math.abs(d))} vs your offer`
}

function BidRow({ bid, request, onDone }) {
  const [busy, setBusy] = useState('')
  const [error, setError] = useState('')
  const act = async (what) => {
    setBusy(what); setError('')
    try {
      await api(`/api/bids/${bid.id}/${what}`, { method: 'POST' })
      onDone()
    } catch (e) {
      setError(e.message); setBusy('')
    }
  }
  const v = bid.driver.vehicle
  return (
    <li className="rounded-xl border border-moss-200 bg-white p-3.5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="font-bold">
            {bid.driver.first_name || 'Driver'}{' '}
            {bid.driver.verified && <Badge tone="moss" className="mr-1">Verified</Badge>}
            <span className="font-medium text-moss-600">{v ? `· ${v.model || v.category} · ${v.plate}` : ''}</span>{' '}
            <RatingBadge rating={bid.driver.rating} className="ml-1" />
          </p>
          <p className="text-xs text-moss-600">{delta(bid.amount, request.offered_fare)}</p>
        </div>
        <div className="flex items-center gap-2">
          <span className="text-xl font-extrabold">{money(bid.amount)}</span>
          <Button className="px-4 py-1.5" disabled={!!busy} onClick={() => act('accept')}>{busy === 'accept' ? '...' : 'Accept'}</Button>
          <Button variant="outline" className="px-4 py-1.5" disabled={!!busy} onClick={() => act('reject')}>{busy === 'reject' ? '...' : 'Reject'}</Button>
        </div>
      </div>
      {error && <p className="mt-2 text-xs font-medium text-clay-500">{error}</p>}
    </li>
  )
}

function OpenRequest({ r, refreshKey, onChanged, selected, onSelect }) {
  const { data: bids } = useFetch(`/api/requests/${r.id}/bids`, refreshKey)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const pending = (bids || []).filter((b) => b.status === 'pending').sort((a, b) => a.amount - b.amount)

  const cancel = async () => {
    if (!window.confirm('Cancel this request?')) return
    setBusy(true); setError('')
    try { await api(`/api/requests/${r.id}/cancel`, { method: 'POST' }); onChanged() } catch (e) { setError(e.message); setBusy(false) }
  }

  return (
    <Card className={`p-5 ${selected ? 'ring-2 ring-moss-600' : ''}`}>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <button className="text-left" onClick={() => onSelect(r.id)}>
          <p className="text-lg font-extrabold tracking-tight">{routeName(r)}</p>
          <p className="text-sm text-moss-700">{r.distance_km} km · {r.seats} passenger{r.seats > 1 ? 's' : ''} · {r.category}</p>
          <p className="mt-1"><Badge tone={r.pickup_time ? 'dark' : 'moss'}>Pickup: {formatWhen(r.pickup_time)}</Badge></p>
        </button>
        <div className="text-right">
          <StatusBadge status="open" />
          <p className="mt-1 text-xl font-extrabold">{money(r.offered_fare)}</p>
          <p className="text-xs text-moss-600">fair fare {money(r.suggested_fare)}</p>
        </div>
      </div>

      <div className="mt-4">
        {pending.length === 0 ? (
          <p className="rounded-xl bg-moss-50 px-4 py-3 text-sm text-moss-700">Waiting for drivers. You will see their bids here the moment they arrive.</p>
        ) : (
          <>
            <p className="mb-2 text-xs font-bold uppercase tracking-wider text-moss-600">{pending.length} bid{pending.length > 1 ? 's' : ''} from drivers</p>
            <ul className="space-y-2">{pending.map((b) => <BidRow key={b.id} bid={b} request={r} onDone={onChanged} />)}</ul>
            <p className="mt-2 text-xs text-moss-600">Rejecting a bid keeps your original offer open for other drivers.</p>
          </>
        )}
      </div>
      {error && <p className="mt-3 text-xs font-medium text-clay-500">{error}</p>}
      <div className="mt-4 text-right">
        <Button variant="danger" className="px-4 py-1.5 text-xs" disabled={busy} onClick={cancel}>Cancel request</Button>
      </div>
    </Card>
  )
}

function FareBreakdown({ b }) {
  const d = b.fare_detail
  if (!d) return null
  return (
    <dl className="mt-3 grid grid-cols-2 gap-x-6 gap-y-1 rounded-xl bg-moss-50 p-3.5 text-sm">
      <dt className="text-moss-700">Price you agreed</dt><dd className="text-right font-semibold">{money(d.agreed_fare)}</dd>
      {d.overshoot && (<><dt className="text-moss-700">Extra for riding {d.overshoot.extra_km} km past your stop</dt><dd className="text-right font-semibold">+{money(d.overshoot.total)}</dd></>)}
      <dt className="text-moss-700">Your share of the vehicle</dt><dd className="text-right font-semibold">{Math.round(d.share_ratio * 100)}%</dd>
      <dt className="font-bold">You paid</dt><dd className="text-right text-lg font-extrabold">{money(b.final_fare)}</dd>
    </dl>
  )
}

function BookingCard({ b, live, onChanged }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const v = b.driver?.vehicle
  const where = live || b.ride?.location
  const toPickup = where && b.status === 'confirmed' ? Math.round(haversineKm(where, b.pickup)) : null

  const cancel = async () => {
    if (!window.confirm('Cancel this booking?')) return
    setBusy(true); setError('')
    try { await api(`/api/bookings/${b.id}/cancel`, { method: 'POST' }); onChanged() } catch (e) { setError(e.message); setBusy(false) }
  }
  const label = { confirmed: b.pickup_time ? `Pickup ${formatWhen(b.pickup_time).toLowerCase()}` : 'Driver is coming', onboard: 'On the way', completed: 'Trip complete', cancelled: 'Cancelled' }[b.status]

  return (
    <Card className="p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="text-lg font-extrabold tracking-tight">{nearestPlaceName(b.pickup)} to {nearestPlaceName(b.dropoff)}</p>
          <p className="text-sm text-moss-700">
            {b.driver?.first_name || 'Driver'}{' '}
            {b.driver?.verified && <Badge tone="moss" className="mr-1">Verified</Badge>}
            {v ? `· ${v.model || v.category} · ${v.plate}` : ''} <RatingBadge rating={b.driver?.rating} className="ml-1" />
          </p>
        </div>
        <div className="text-right">
          <StatusBadge status={b.status} />
          <p className="mt-1 text-xl font-extrabold">{money(b.final_fare ?? b.agreed_fare)}</p>
          <p className="text-xs text-moss-600">{b.final_fare != null ? 'final fare' : 'agreed fare'}</p>
        </div>
      </div>
      <p className="mt-3 text-sm font-semibold text-moss-800">{label}
        {toPickup !== null && <span className="font-medium text-moss-600"> · about {toPickup} km from your pickup</span>}
        {b.joined_ongoing && b.status === 'confirmed' && <span className="ml-2"><Badge tone="sand">joins a ride in progress</Badge></span>}
      </p>
      {where && ['confirmed', 'onboard'].includes(b.status) && <p className="text-xs text-moss-600">Driver location is shown on the map.</p>}
      {b.status === 'completed' && <FareBreakdown b={b} />}
      {b.status === 'completed' && (
        <p className="mt-3">
          {b.my_rating ? <GivenRating stars={b.my_rating} /> : (
            <button className="text-xs font-semibold text-moss-800 underline" onClick={() => document.getElementById(`rate-${b.id}`)?.scrollIntoView({ behavior: 'smooth', block: 'center' })}>Rate this trip</button>
          )}
        </p>
      )}
      {error && <p className="mt-3 text-xs font-medium text-clay-500">{error}</p>}
      {b.status === 'confirmed' && <div className="mt-4 text-right"><Button variant="danger" className="px-4 py-1.5 text-xs" disabled={busy} onClick={cancel}>Cancel booking</Button></div>}
    </Card>
  )
}

export default function RiderPanel() {
  const { tick, locations, toast } = useRealtime()
  const [rk, setRk] = useState(0)
  const key = tick + rk
  const bump = () => setRk((k) => k + 1)

  const [pickup, setPickup] = useState(null)
  const [dropoff, setDropoff] = useState(null)
  const [target, setTarget] = useState('pickup')
  const [selected, setSelected] = useState(null)

  const requests = useFetch('/api/requests/mine', key)
  const bookings = useFetch('/api/bookings/mine', key)

  const open = (requests.data || []).filter((r) => r.status === 'open')
  const active = (bookings.data || []).filter((b) => ['confirmed', 'onboard'].includes(b.status))
  const history = (bookings.data || []).filter((b) => ['completed', 'cancelled'].includes(b.status)).slice(0, 5)

  // Map content: the draft route, open requests, and active bookings with the driver's live position
  const markers = []
  const lines = []
  if (pickup) markers.push({ id: 'dp', pos: [pickup.lat, pickup.lng], kind: 'pickup', label: `Pickup: ${pickup.name}` })
  if (dropoff) markers.push({ id: 'dd', pos: [dropoff.lat, dropoff.lng], kind: 'dropoff', label: `Drop-off: ${dropoff.name}` })
  if (pickup && dropoff) lines.push({ id: 'draft', positions: [[pickup.lat, pickup.lng], [dropoff.lat, dropoff.lng]], dashed: true, active: true })
  if (!pickup && !dropoff) {
    open.forEach((r) => {
      lines.push({ id: `r${r.id}`, positions: [[r.pickup.lat, r.pickup.lng], [r.dropoff.lat, r.dropoff.lng]], dashed: true, active: selected === r.id })
      markers.push({ id: `rp${r.id}`, pos: [r.pickup.lat, r.pickup.lng], kind: 'pickup', label: routeName(r) })
    })
    active.forEach((b) => {
      lines.push({ id: `b${b.id}`, positions: [[b.pickup.lat, b.pickup.lng], [b.dropoff.lat, b.dropoff.lng]] })
      markers.push({ id: `bp${b.id}`, pos: [b.pickup.lat, b.pickup.lng], kind: 'pickup', label: 'Pickup' }, { id: `bd${b.id}`, pos: [b.dropoff.lat, b.dropoff.lng], kind: 'dropoff', label: 'Drop-off' })
      const where = locations[b.ride_id] || b.ride?.location
      if (where) markers.push({ id: `car${b.id}`, pos: [where.lat, where.lng], kind: 'car', label: `${b.driver?.first_name || 'Driver'} (live)` })
    })
  }

  const onPick = (pt) => {
    // Name it at once from the nearest city, then replace it with the real place name when the lookup answers
    const point = { ...pt, name: nearestPlaceName(pt) }
    const set = target === 'pickup' ? setPickup : setDropoff
    set(point)
    if (target === 'pickup') setTarget('dropoff')
    const same = (cur) => cur && cur.lat === pt.lat && cur.lng === pt.lng
    reversePlace(pt.lat, pt.lng)
      .then((p) => {
        if (p?.country && p.country !== 'bd') {
          // HiWayS runs in Bangladesh only: take the point back
          set((cur) => (same(cur) ? null : cur))
          toast('That spot is outside Bangladesh. Please choose a place inside the country.', 'warn')
        } else if (p?.name) {
          set((cur) => (same(cur) ? { ...cur, name: p.name, detail: p.detail } : cur))
        }
      })
      .catch(() => {}) // lookup unavailable: the nearest-city name stays
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.05fr)]">
      <div className="space-y-6">
        <RequestForm pickup={pickup} dropoff={dropoff} setPickup={setPickup} setDropoff={setDropoff} target={target} setTarget={setTarget} onCreated={bump} />
      </div>

      <div>
        <div className="lg:sticky lg:top-24">
          <RouteMap markers={markers} lines={lines} onPick={onPick} height={440} />
          <p className="mt-2 text-center text-xs text-moss-600">
            {target === 'pickup' ? 'Click the map to set your pickup point.' : 'Click the map to set your drop-off point.'}
          </p>
        </div>
      </div>

      <div className="space-y-4 lg:col-span-2">
        <h2 className="text-xl font-extrabold tracking-tight">Your trips</h2>
        {requests.error && <Alert>{requests.error}</Alert>}
        {(requests.loading || bookings.loading) && !requests.data && <Spinner />}

        {active.map((b) => <BookingCard key={b.id} b={b} live={locations[b.ride_id]} onChanged={bump} />)}
        {open.map((r) => <OpenRequest key={r.id} r={r} refreshKey={key} onChanged={bump} selected={selected === r.id} onSelect={setSelected} />)}

        {requests.data && !open.length && !active.length && (
          <Card className="border-dashed bg-moss-50 p-8 text-center text-sm text-moss-700">No open requests or active trips. Post your first request above.</Card>
        )}

        {history.length > 0 && (
          <>
            <h3 className="pt-4 text-sm font-bold uppercase tracking-wider text-moss-600">Recent</h3>
            {history.map((b) => <BookingCard key={b.id} b={b} onChanged={bump} />)}
          </>
        )}
      </div>
    </div>
  )
}
