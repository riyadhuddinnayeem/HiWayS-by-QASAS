import { useState } from 'react'
import { Link } from 'react-router-dom'
import ChatDrawer from '../../components/ChatDrawer'
import RouteMap from '../../components/RouteMap'
import SosModal from '../../components/SosModal'
import TripJourneyBanner from '../../components/TripJourneyBanner'
import { RatingBadge } from '../../components/Stars'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { haversineKm, nearestPlaceName } from '../../lib/geo'
import { useRealtime } from '../../lib/RealtimeContext'
import { formatWhen } from '../../lib/time'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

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
  const v = bid.driver?.vehicle
  const coRiders = bid.co_riders || bid.ride_co_riders || []
  const diff = bid.amount - request.offered_fare

  return (
    <li className="rounded-xl border border-moss-200 bg-white p-3.5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="font-bold text-moss-950">
            {bid.driver?.first_name || 'Driver'}{' '}
            {bid.driver?.verified && <Badge tone="moss">Verified</Badge>}{' '}
            <RatingBadge rating={bid.driver?.rating} />
          </p>
          <p className="text-xs text-moss-600">
            {v ? `${v.model || v.category} · ${v.plate}` : 'Assigned vehicle'} ·{' '}
            {diff === 0 ? 'Matched your offer' : `${diff > 0 ? '+' : '-'}${money(Math.abs(diff))} vs offer`}
          </p>
          {coRiders.length > 0 && (
            <p className="mt-1 text-xs font-medium text-moss-700">
              Co-riders already aboard: {coRiders.map((c) => `${c.first_name}${c.gender ? ` (${c.gender})` : ''}`).join(', ')}
            </p>
          )}
        </div>
        <div className="flex items-center gap-2">
          <span className="text-xl font-extrabold tabular-nums">{money(bid.amount)}</span>
          <Button className="px-4 py-1.5 text-xs" disabled={!!busy} onClick={() => act('accept')}>{busy === 'accept' ? '...' : 'Accept'}</Button>
          <Button variant="outline" className="px-3 py-1.5 text-xs" disabled={!!busy} onClick={() => act('reject')}>{busy === 'reject' ? '...' : 'Decline'}</Button>
        </div>
      </div>
      {error && <p className="mt-2 text-xs font-medium text-clay-500">{error}</p>}
    </li>
  )
}

function OpenRequestCard({ r, refreshKey, onChanged }) {
  const { data: bids } = useFetch(`/api/requests/${r.id}/bids`, refreshKey)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const pending = (bids || []).filter((b) => b.status === 'pending').sort((a, b) => a.amount - b.amount)

  const cancel = async () => {
    if (!window.confirm('Cancel this ride request?')) return
    setBusy(true); setError('')
    try { await api(`/api/requests/${r.id}/cancel`, { method: 'POST' }); onChanged() } catch (e) { setError(e.message); setBusy(false) }
  }

  return (
    <Card className="p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <StatusBadge status="open" />
            {r.trip_mode === 'private_full' && <Badge tone="dark">Full-Car Private</Badge>}
            {r.pool_preference === 'women_only' && <Badge tone="sand">Women-Only Pool</Badge>}
          </div>
          <h3 className="mt-2 text-lg font-extrabold tracking-tight">
            {r.pickup?.name || 'Pickup'} → {r.dropoff?.name || 'Drop-off'}
          </h3>
          <p className="text-xs text-moss-600">
            {r.distance_km} km · {r.seats} seat{r.seats > 1 ? 's' : ''} · {r.category} · Pickup: {formatWhen(r.pickup_time)}
          </p>
        </div>
        <div className="text-right">
          <p className="text-2xl font-extrabold tabular-nums">{money(r.offered_fare)}</p>
          <p className="text-xs text-moss-600">fair {money(r.suggested_fare)}</p>
        </div>
      </div>

      <div className="mt-4">
        {pending.length === 0 ? (
          <p className="rounded-xl bg-moss-50 px-4 py-3 text-xs text-moss-700">
            Waiting for verified drivers on this corridor. Incoming bids will appear here live.
          </p>
        ) : (
          <ul className="space-y-2">
            {pending.map((b) => <BidRow key={b.id} bid={b} request={r} onDone={onChanged} />)}
          </ul>
        )}
      </div>

      {error && <p className="mt-2 text-xs font-medium text-clay-500">{error}</p>}
      <div className="mt-4 flex justify-end">
        <Button variant="danger" className="px-3.5 py-1.5 text-xs" disabled={busy} onClick={cancel}>Cancel request</Button>
      </div>
    </Card>
  )
}

export default function RiderActive() {
  useTitle('Active Trip')
  const { tick, locations, toast, refresh } = useRealtime()
  const { data: requests, loading: reqLoading } = useFetch('/api/requests/mine', tick)
  const { data: bookings, loading: bookLoading } = useFetch('/api/bookings/mine', tick)

  const [chatTarget, setChatTarget] = useState(null)
  const [sosTarget, setSosTarget] = useState(null)
  const [busyId, setBusyId] = useState(null)

  const openRequests = (requests || []).filter((r) => r.status === 'open')
  const activeBookings = (bookings || []).filter((b) => ['confirmed', 'onboard'].includes(b.status))

  const copyShareLink = async (b) => {
    const token = b.share_token || b.id
    const url = `${window.location.origin}/track/${token}`
    try {
      await navigator.clipboard.writeText(url)
      toast('Live trip tracking link copied!', 'ok')
    } catch {
      toast(url, 'info')
    }
  }

  const cancelBooking = async (id) => {
    if (!window.confirm('Cancel this confirmed booking?')) return
    setBusyId(id)
    try {
      await api(`/api/bookings/${id}/cancel`, { method: 'POST' })
      toast('Booking cancelled', 'warn')
      refresh()
    } catch (e) {
      toast(e.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  const primary = activeBookings[0]
  const liveLoc = primary ? (locations[primary.ride_id] || primary.ride?.location) : null

  const markers = []
  const lines = []
  if (primary) {
    if (primary.pickup) markers.push({ id: 'p', pos: [primary.pickup.lat, primary.pickup.lng], kind: 'pickup', label: `Pickup: ${nearestPlaceName(primary.pickup)}` })
    if (primary.dropoff) markers.push({ id: 'd', pos: [primary.dropoff.lat, primary.dropoff.lng], kind: 'dropoff', label: `Drop-off: ${nearestPlaceName(primary.dropoff)}` })
    if (liveLoc) markers.push({ id: 'car', pos: [liveLoc.lat, liveLoc.lng], kind: 'car', label: 'Driver Live GPS', active: true })
    if (Array.isArray(primary.ride?.route_polyline) && primary.ride.route_polyline.length > 1) {
      lines.push({ id: 'r', positions: primary.ride.route_polyline, active: true })
    } else if (primary.pickup && primary.dropoff) {
      lines.push({ id: 'r', positions: [[primary.pickup.lat, primary.pickup.lng], [primary.dropoff.lat, primary.dropoff.lng]], active: true, dashed: true })
    }
  }

  return (
    <div className="mx-auto max-w-6xl space-y-6 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Active Trips & Incoming Bids</h1>
          <p className="text-sm text-moss-600">Track live driver location, share your trip, verify your 4-digit Pickup PIN, or chat directly.</p>
        </div>
        <Button to="/rider/book" variant="outline" className="px-4 py-2 text-xs">+ New Ride Request</Button>
      </div>

      {(reqLoading || bookLoading) && !requests && !bookings && <Spinner />}

      {/* Live Highway Progress Stepper & Arrival Banner */}
      {primary && (() => {
        const distKm = liveLoc && primary.status === 'confirmed' ? haversineKm(liveLoc, primary.pickup) : null
        const dropDistKm = liveLoc && primary.status === 'onboard' ? haversineKm(liveLoc, primary.dropoff) : null
        const arrivedPickup = distKm !== null && distKm <= 1.2
        const arrivedDrop = dropDistKm !== null && dropDistKm <= 1.5
        const stage = arrivedDrop
          ? 'arrived'
          : primary.status === 'onboard'
            ? 'onboard'
            : primary.ride?.status === 'in_progress' || liveLoc
              ? 'enroute'
              : 'booked'
        const subtitle =
          primary.status === 'onboard'
            ? dropDistKm !== null
              ? `~${Math.max(1, Math.round(dropDistKm))} km to drop-off`
              : 'On highway toward drop-off'
            : distKm !== null
              ? arrivedPickup
                ? 'Driver is at your pickup point'
                : `Driver ~${Math.round(distKm)} km away`
              : 'Waiting for driver departure'
        const arrivalBanner = arrivedPickup
          ? `${primary.driver?.first_name || 'Your driver'} has arrived at your pickup spot! Share Pickup PIN ${primary.pickup_pin || ''} to board.`
          : arrivedDrop
            ? 'Approaching your drop-off destination — prepare to alight!'
            : ''
        return (
          <TripJourneyBanner
            stage={stage}
            subtitle={subtitle}
            arrivalBanner={arrivalBanner}
          />
        )
      })()}

      {/* Live Map when there is an active booking */}
      {primary && (
        <RouteMap markers={markers} lines={lines} height={340} />
      )}

      {/* Active Confirmed / Onboard Bookings */}
      {activeBookings.map((b) => {
        const where = locations[b.ride_id] || b.ride?.location
        const distToPickup = where && b.status === 'confirmed' ? Math.round(haversineKm(where, b.pickup)) : null
        const v = b.driver?.vehicle
        return (
          <Card key={b.id} className="border-moss-300 p-5 sm:p-6">
            <div className="flex flex-wrap items-start justify-between gap-4">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <StatusBadge status={b.status} />
                  {b.payment_method && <Badge tone="moss">{b.payment_method.toUpperCase()}</Badge>}
                  {b.joined_ongoing && <Badge tone="sand">Joined Ride in Progress</Badge>}
                </div>
                <h2 className="mt-2 text-xl font-extrabold tracking-tight">
                  {nearestPlaceName(b.pickup)} → {nearestPlaceName(b.dropoff)}
                </h2>
                <p className="mt-1 text-sm text-moss-700">
                  <strong>{b.driver?.first_name || 'Driver'}</strong>{' '}
                  {b.driver?.verified && <Badge tone="moss">Verified</Badge>}{' '}
                  {v ? `· ${v.model || v.category} · ${v.plate}` : ''}{' '}
                  <RatingBadge rating={b.driver?.rating} />
                </p>
                {distToPickup !== null && (
                  <p className="mt-1 text-xs font-semibold text-moss-600">Driver is ~{distToPickup} km away from your pickup point</p>
                )}
              </div>

              <div className="text-right">
                <p className="text-2xl font-extrabold tabular-nums">{money(b.agreed_fare)}</p>
                <p className="text-xs text-moss-600">Agreed solo cap</p>
              </div>
            </div>

            {/* 4-Digit Pickup PIN Card */}
            {b.status === 'confirmed' && b.pickup_pin && (
              <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-2xl bg-moss-900 px-5 py-3.5 text-white">
                <div>
                  <p className="text-xs font-bold uppercase tracking-wider text-moss-300">4-Digit Pickup PIN</p>
                  <p className="text-xs text-moss-200">Share this PIN with your driver only when you board the vehicle.</p>
                </div>
                <button
                  type="button"
                  title="Tap to copy Pickup PIN"
                  onClick={() => {
                    navigator.clipboard?.writeText(String(b.pickup_pin)).catch(() => {})
                    toast('Pickup PIN copied!', 'ok')
                  }}
                  className="rounded-xl bg-white/10 px-4 py-1.5 font-mono text-2xl font-extrabold tracking-[0.3em] text-sand-300 tabular-nums transition-colors hover:bg-white/20 active:scale-95"
                >
                  <span className="font-mono">{b.pickup_pin}</span>
                </button>
              </div>
            )}

            {/* Comms & Safety Action Bar */}
            <div className="mt-4 flex flex-wrap items-center gap-2 border-t border-moss-100 pt-4">
              <Button
                className="px-4 py-2 text-xs"
                onClick={() => setChatTarget({ bookingId: b.id, peerName: b.driver?.first_name || 'Driver', peerPhone: b.driver?.phone })}
              >
                Chat & Call
              </Button>
              <Button variant="outline" className="px-4 py-2 text-xs" onClick={() => copyShareLink(b)}>
                Share Live Trip Link
              </Button>
              {b.share_token && (
                <Link to={`/track/${b.share_token}`} className="rounded-full px-3 py-2 text-xs font-semibold text-moss-700 hover:bg-moss-100">
                  Preview Live Link ↗
                </Link>
              )}
              <Button
                variant="danger"
                className="ml-auto px-4 py-2 text-xs"
                onClick={() => setSosTarget({ rideId: b.ride_id, bookingId: b.id })}
              >
                SOS Emergency
              </Button>
              {b.status === 'confirmed' && (
                <Button variant="ghost" className="px-3 py-2 text-xs text-clay-500" disabled={busyId === b.id} onClick={() => cancelBooking(b.id)}>
                  Cancel
                </Button>
              )}
            </div>
          </Card>
        )
      })}

      {/* Open Requests Waiting for Bids */}
      {openRequests.length > 0 && (
        <section className="space-y-4">
          <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">Open Requests ({openRequests.length})</h2>
          {openRequests.map((r) => (
            <OpenRequestCard key={r.id} r={r} refreshKey={tick} onChanged={refresh} />
          ))}
        </section>
      )}

      {!reqLoading && !bookLoading && activeBookings.length === 0 && openRequests.length === 0 && (
        <Card className="p-10 text-center">
          <h2 className="text-lg font-bold text-moss-950">No active trips or open requests</h2>
          <p className="mt-1 text-sm text-moss-600">Post a Shared Pool or Full-Car Private request to start receiving bids.</p>
          <Button to="/rider/book" className="mt-5">Book an Intercity Ride</Button>
        </Card>
      )}

      {chatTarget && <ChatDrawer {...chatTarget} onClose={() => setChatTarget(null)} />}
      {sosTarget && <SosModal {...sosTarget} onClose={() => setSosTarget(null)} />}
    </div>
  )
}
