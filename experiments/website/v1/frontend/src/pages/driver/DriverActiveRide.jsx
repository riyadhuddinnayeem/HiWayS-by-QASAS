import { useEffect, useRef, useState } from 'react'
import ChatDrawer from '../../components/ChatDrawer'
import RouteMap from '../../components/RouteMap'
import SosModal from '../../components/SosModal'
import { GivenRating, RatingBadge } from '../../components/Stars'
import { Alert, Badge, Button, Card, Input, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { nearestPlaceName } from '../../lib/geo'
import { enqueueGpsPing, flushGpsQueue, queuedPingCount } from '../../lib/offlineQueue'
import { useRealtime } from '../../lib/RealtimeContext'
import { HOURS_BEFORE_START, formatWhen, tooEarlyToStart } from '../../lib/time'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

function PinVerifyModal({ booking, rideId, onVerified, onClose }) {
  const [pin, setPin] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  const submit = async (e) => {
    e.preventDefault()
    setBusy(true); setError('')
    try {
      await api(`/api/rides/${rideId}/bookings/${booking.id}/pickup`, {
        method: 'POST',
        body: pin.trim() ? { pickup_pin: pin.trim() } : {},
      })
      onVerified()
      onClose()
    } catch (err) {
      setError(err.message)
      setBusy(false)
    }
  }

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-moss-950/50 p-4" role="dialog" aria-modal="true" aria-label="Verify Pickup PIN">
      <div className="card-shadow w-full max-w-sm rounded-2xl bg-white p-6">
        <h2 className="text-lg font-extrabold text-moss-950">Verify 4-Digit Pickup PIN</h2>
        <p className="mt-1 text-xs text-moss-600">
          Ask <strong>{booking.passenger?.first_name || 'the passenger'}</strong> for their 4-digit Pickup PIN to confirm boarding.
        </p>
        <form onSubmit={submit} className="mt-4 space-y-4">
          <Input
            inputMode="numeric"
            maxLength={4}
            placeholder="0000"
            value={pin}
            onChange={(e) => setPin(e.target.value.replace(/\D/g, '').slice(0, 4))}
            className="text-center font-mono text-2xl font-extrabold tracking-[0.35em] tabular-nums"
          />
          <Alert>{error}</Alert>
          <div className="flex justify-end gap-2">
            <Button type="button" variant="outline" onClick={onClose}>Cancel</Button>
            <Button type="submit" disabled={busy}>{busy ? 'Verifying...' : 'Confirm Boarding'}</Button>
          </div>
        </form>
      </div>
    </div>
  )
}

export default function DriverActiveRide() {
  useTitle('Active Ride')
  const { tick, locations, toast, refresh } = useRealtime()
  const { data: rides, loading, error: loadErr } = useFetch('/api/rides', tick)

  const [busy, setBusy] = useState('')
  const [error, setError] = useState('')
  const [sharing, setSharing] = useState(false)
  const [driving, setDriving] = useState(false)
  const [queuedCount, setQueuedCount] = useState(0)
  const [pinBooking, setPinBooking] = useState(null)
  const [chatTarget, setChatTarget] = useState(null)
  const [sosOpen, setSosOpen] = useState(false)
  const [settlementBanner, setSettlementBanner] = useState(null)

  const activeRides = (rides || []).filter((r) => ['open', 'in_progress'].includes(r.status))
  const ride = activeRides[0]
  const posRef = useRef(null)
  const lastSent = useRef(0)

  useEffect(() => {
    if (ride?.location) posRef.current = { lat: ride.location.lat, lng: ride.location.lng }
    if (ride) setQueuedCount(queuedPingCount(ride.id))
  }, [ride])

  const sendPing = async (rideId, lat, lng) => {
    posRef.current = { lat, lng }
    try {
      await api(`/api/rides/${rideId}/location`, { method: 'POST', body: { lat, lng } })
      const flushed = await flushGpsQueue((rid, lt, lg) => api(`/api/rides/${rid}/location`, { method: 'POST', body: { lat: lt, lng: lg } }))
      setQueuedCount(flushed.remaining)
    } catch {
      const count = enqueueGpsPing(rideId, lat, lng)
      setQueuedCount(count)
    }
  }

  useEffect(() => {
    if (!sharing || !ride) return undefined
    if (!navigator.geolocation) { setError('Browser geolocation unavailable.'); setSharing(false); return undefined }
    const id = navigator.geolocation.watchPosition(
      (p) => {
        if (Date.now() - lastSent.current < 8000) return
        lastSent.current = Date.now()
        sendPing(ride.id, p.coords.latitude, p.coords.longitude)
      },
      () => { setError('Location permission denied.'); setSharing(false) },
      { enableHighAccuracy: true },
    )
    return () => navigator.geolocation.clearWatch(id)
  }, [sharing, ride])

  if (loading && !rides) return <div className="mx-auto max-w-5xl px-5 py-10"><Spinner /></div>

  if (!ride) {
    return (
      <div className="mx-auto max-w-2xl px-4 py-12">
        <Card className="p-8 text-center">
          <h1 className="text-xl font-extrabold text-moss-950">No active ride in progress</h1>
          <p className="mt-2 text-sm text-moss-600">Accept a passenger offer or wait for a counter-bid acceptance in the Passenger Pool.</p>
          <Button to="/driver/pool" className="mt-5">Go to Passenger Pool</Button>
        </Card>
      </div>
    )
  }

  const waiting = ride.bookings.filter((b) => b.status === 'confirmed')
  const aboard = ride.bookings.filter((b) => b.status === 'onboard')
  const finished = ride.bookings.filter((b) => ['completed', 'cancelled'].includes(b.status))
  const early = ride.status === 'open' && tooEarlyToStart(ride.starts_at)

  const act = async (key, fn, okMsg) => {
    setBusy(key); setError('')
    try {
      const out = await fn()
      if (okMsg) toast(okMsg(out), 'ok')
      refresh()
      return out
    } catch (e) {
      setError(e.message)
      return null
    } finally {
      setBusy('')
    }
  }

  const dropoff = async (b) => {
    const out = await act(`d-${b.id}`, () => api(`/api/rides/${ride.id}/bookings/${b.id}/dropoff`, { method: 'POST', body: {} }), (o) => `${b.passenger?.first_name} dropped off · Final fare ${money(o.final_fare)}`)
    if (out) {
      setSettlementBanner({
        passenger: b.passenger?.first_name || 'Passenger',
        agreed: b.agreed_fare,
        finalFare: out.final_fare,
        paymentMethod: b.payment_method || 'cash',
      })
    }
  }

  const nextStop = waiting[0]
    ? { point: waiting[0].pickup, label: `pickup of ${waiting[0].passenger?.first_name}` }
    : aboard[0] ? { point: aboard[0].dropoff, label: `drop-off of ${aboard[0].passenger?.first_name}` } : null

  const demoDrive = async () => {
    if (!nextStop) return
    setDriving(true); setError('')
    try {
      const t = nextStop.point
      const from = posRef.current || { lat: t.lat - 0.2, lng: t.lng - 0.2 }
      for (let i = 0; i <= 6; i += 1) {
        await sendPing(ride.id, from.lat + ((t.lat - from.lat) * i) / 6, from.lng + ((t.lng - from.lng) * i) / 6)
        await sleep(350)
      }
      refresh()
    } catch (e) {
      setError(e.message)
    } finally {
      setDriving(false)
    }
  }

  const liveCar = locations[ride.id] || ride.location
  const markers = [
    ...waiting.map((b) => ({ id: `p-${b.id}`, pos: [b.pickup.lat, b.pickup.lng], kind: 'pickup', label: `Pickup: ${b.passenger?.first_name}` })),
    ...aboard.map((b) => ({ id: `d-${b.id}`, pos: [b.dropoff.lat, b.dropoff.lng], kind: 'dropoff', label: `Drop-off: ${b.passenger?.first_name}` })),
    liveCar && { id: 'car', pos: [liveCar.lat, liveCar.lng], kind: 'car', label: 'Your Vehicle', active: true },
  ].filter(Boolean)

  const lines = [...waiting, ...aboard].map((b) => ({
    id: `line-${b.id}`,
    positions: [[b.pickup.lat, b.pickup.lng], [b.dropoff.lat, b.dropoff.lng]],
    active: b.status === 'onboard',
    dashed: b.status !== 'onboard',
  }))

  return (
    <div className="mx-auto max-w-6xl space-y-5 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Active Ride #{ride.id}</h1>
            <StatusBadge status={ride.status} />
            {ride.is_locked && <Badge tone="dark">Full-Car Locked</Badge>}
          </div>
          <p className="text-sm text-moss-600">
            {ride.seats_taken} / {ride.seats_capacity} seats · {ride.odometer_km || 0} km driven
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          {ride.status === 'open' && ride.bookings.length > 0 && (
            <Button
              disabled={!!busy || early}
              title={early ? `Starts ${HOURS_BEFORE_START}h before ${formatWhen(ride.starts_at)}` : ''}
              onClick={() => act('start', () => api(`/api/rides/${ride.id}/start`, { method: 'POST' }), () => 'Ride started!')}
            >
              Start Ride
            </Button>
          )}
          <Button
            variant="outline"
            disabled={!!busy || aboard.length > 0}
            onClick={() => window.confirm('Finish this ride?') && act('complete', () => api(`/api/rides/${ride.id}/complete`, { method: 'POST' }), () => 'Ride completed!')}
          >
            Finish Ride
          </Button>
          <Button variant="danger" onClick={() => setSosOpen(true)}>SOS</Button>
        </div>
      </div>

      {loadErr && <Alert>{loadErr}</Alert>}
      {error && <Alert>{error}</Alert>}

      {settlementBanner && (
        <div className="rounded-2xl border border-moss-300 bg-moss-100 p-4 text-sm text-moss-950">
          <div className="flex items-center justify-between">
            <p className="font-extrabold">Win-Win Drop-off Settlement — {settlementBanner.passenger}</p>
            <button type="button" onClick={() => setSettlementBanner(null)} className="text-xs font-bold text-moss-600">Dismiss</button>
          </div>
          <p className="mt-1 tabular-nums">
            Agreed solo: <strong>{money(settlementBanner.agreed)}</strong> → Final split fare: <strong className="text-lg">{money(settlementBanner.finalFare)}</strong> ({settlementBanner.paymentMethod.toUpperCase()})
          </p>
        </div>
      )}

      <RouteMap markers={markers} lines={lines} height={340} />

      {/* Live GPS + Offline Queue + Demo Drive */}
      <Card className="grid gap-4 p-4 sm:grid-cols-2">
        <div>
          <div className="flex items-center gap-2">
            <p className="text-sm font-extrabold">Live GPS Telemetry</p>
            {queuedCount > 0 && <Badge tone="sand">{queuedCount} pings queued offline</Badge>}
          </div>
          <p className="mt-0.5 text-xs text-moss-600">Pings automatically buffer offline in highway dead-zones and sync when signal returns.</p>
          <Button variant={sharing ? 'primary' : 'outline'} className="mt-2.5 px-4 py-1.5 text-xs" onClick={() => setSharing((s) => !s)}>
            {sharing ? 'Sharing GPS (Tap to Stop)' : 'Start Live GPS'}
          </Button>
        </div>
        <div>
          <p className="text-sm font-extrabold">Simulator / Demo Drive</p>
          <p className="mt-0.5 text-xs text-moss-600">
            {nextStop ? `Simulate driving toward ${nextStop.label}.` : 'All active stops completed.'}
          </p>
          <Button variant="outline" className="mt-2.5 px-4 py-1.5 text-xs" disabled={!nextStop || driving} onClick={demoDrive}>
            {driving ? 'Driving...' : 'Demo Drive to Next Stop'}
          </Button>
        </div>
      </Card>

      {/* Passenger Manifest */}
      <section className="space-y-3">
        <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">Passenger Stop Manifest</h2>
        {[...waiting, ...aboard].map((b) => (
          <Card key={b.id} className="p-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="font-extrabold text-moss-950">
                  {b.passenger?.first_name || 'Passenger'} · {b.seats} seat{b.seats > 1 ? 's' : ''}{' '}
                  <RatingBadge rating={b.passenger?.rating} />
                </p>
                <p className="text-sm text-moss-700">{nearestPlaceName(b.pickup)} → {nearestPlaceName(b.dropoff)}</p>
                <p className="text-xs text-moss-600">Agreed {money(b.agreed_fare)} · {(b.payment_method || 'cash').toUpperCase()}</p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <StatusBadge status={b.status} />
                <Button
                  variant="outline"
                  className="px-3 py-1.5 text-xs"
                  onClick={() => setChatTarget({ bookingId: b.id, peerName: b.passenger?.first_name || 'Passenger', peerPhone: b.passenger?.phone })}
                >
                  Chat / Call
                </Button>
                {b.status === 'confirmed' && (
                  <>
                    <Button className="px-4 py-1.5 text-xs" disabled={!!busy} onClick={() => setPinBooking(b)}>
                      Verify PIN & Board
                    </Button>
                    <Button
                      variant="danger"
                      className="px-3 py-1.5 text-xs"
                      disabled={!!busy}
                      onClick={() => window.confirm('Mark passenger as no-show?') && act(`ns-${b.id}`, () => api(`/api/rides/${ride.id}/bookings/${b.id}/cancel`, { method: 'POST' }), () => 'Marked no-show')}
                    >
                      No-Show
                    </Button>
                  </>
                )}
                {b.status === 'onboard' && (
                  <Button className="px-4 py-1.5 text-xs" disabled={!!busy} onClick={() => dropoff(b)}>
                    Drop Off & Settle
                  </Button>
                )}
              </div>
            </div>
          </Card>
        ))}

        {finished.map((b) => (
          <Card key={b.id} className="flex flex-wrap items-center justify-between gap-2 bg-moss-50 px-4 py-3 text-sm">
            <span><strong>{b.passenger?.first_name}</strong> · {nearestPlaceName(b.pickup)} → {nearestPlaceName(b.dropoff)}</span>
            <span className="flex items-center gap-2">
              {b.my_rating && <GivenRating stars={b.my_rating} />}
              <StatusBadge status={b.status} />
              {b.final_fare != null && <strong className="tabular-nums">{money(b.final_fare)}</strong>}
            </span>
          </Card>
        ))}
      </section>

      {pinBooking && (
        <PinVerifyModal
          booking={pinBooking}
          rideId={ride.id}
          onVerified={() => { toast(`${pinBooking.passenger?.first_name || 'Passenger'} boarded!`, 'ok'); refresh() }}
          onClose={() => setPinBooking(null)}
        />
      )}
      {chatTarget && <ChatDrawer {...chatTarget} onClose={() => setChatTarget(null)} />}
      {sosOpen && <SosModal rideId={ride.id} onClose={() => setSosOpen(false)} />}
    </div>
  )
}
