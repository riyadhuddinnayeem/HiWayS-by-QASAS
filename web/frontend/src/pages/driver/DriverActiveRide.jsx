import { useEffect, useRef, useState } from 'react'
import ChatDrawer from '../../components/ChatDrawer'
import RouteMap, { formatDuration } from '../../components/RouteMap'
import SosModal from '../../components/SosModal'
import TripJourneyBanner from '../../components/TripJourneyBanner'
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
        body: pin.trim() ? { pin: pin.trim() } : {},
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
  const [simPos, setSimPos] = useState(null)
  const [simOdo, setSimOdo] = useState(null)
  const [simProgress, setSimProgress] = useState(0)
  const [arrivalNotice, setArrivalNotice] = useState('')
  const [queuedCount, setQueuedCount] = useState(0)
  const [pinBooking, setPinBooking] = useState(null)
  const [chatTarget, setChatTarget] = useState(null)
  const [sosOpen, setSosOpen] = useState(false)
  const [settlementBanner, setSettlementBanner] = useState(null)
  const [altRoutes, setAltRoutes] = useState([])
  const [selectedRouteIdx, setSelectedRouteIdx] = useState(0)
  const [switchingRoute, setSwitchingRoute] = useState(false)

  const activeRides = (rides || []).filter((r) => ['open', 'in_progress'].includes(r.status))
  const ride = activeRides[0]
  const posRef = useRef(null)
  const lastSent = useRef(0)
  const stopSimRef = useRef(false)

  useEffect(() => () => { stopSimRef.current = true }, [])

  const primaryBooking = ride?.bookings?.find((b) => ['confirmed', 'onboard'].includes(b.status))
  const routeOriginLat = primaryBooking?.pickup?.lat
  const routeOriginLng = primaryBooking?.pickup?.lng
  const routeDestLat = primaryBooking?.dropoff?.lat
  const routeDestLng = primaryBooking?.dropoff?.lng

  useEffect(() => {
    if (!ride || routeOriginLat == null || routeDestLat == null) {
      setAltRoutes([])
      return undefined
    }
    let cancelled = false
    api('/api/routes/preview', {
      method: 'POST',
      auth: false,
      body: {
        pickup: { lat: routeOriginLat, lng: routeOriginLng },
        dropoff: { lat: routeDestLat, lng: routeDestLng },
        alternatives: 3,
      },
    })
      .then((res) => {
        if (cancelled) return
        setAltRoutes(Array.isArray(res?.routes) ? res.routes : [])
      })
      .catch(() => {
        if (!cancelled) setAltRoutes([])
      })
    return () => { cancelled = true }
  }, [ride?.id, routeOriginLat, routeOriginLng, routeDestLat, routeDestLng])

  const switchDriverRoute = async (idx) => {
    if (!ride) return
    const chosen = altRoutes.find((r) => r.index === idx)
    if (!chosen || !Array.isArray(chosen.polyline) || chosen.polyline.length < 2) return
    setSelectedRouteIdx(idx)
    setSwitchingRoute(true)
    setError('')
    try {
      await api(`/api/rides/${ride.id}/route`, {
        method: 'PUT',
        body: {
          polyline: chosen.polyline,
          distance_km: chosen.distance_km,
          duration_min: chosen.duration_min,
          summary: chosen.summary,
          route_index: chosen.index,
        },
      })
      toast(`Route switched: ${chosen.summary} (${formatDuration(chosen.duration_min)})`, 'ok')
      refresh()
    } catch (e) {
      setError(e.message)
    } finally {
      setSwitchingRoute(false)
    }
  }

  useEffect(() => {
    if (ride?.location) posRef.current = { lat: ride.location.lat, lng: ride.location.lng }
    if (ride) setQueuedCount(queuedPingCount(ride.id))
  }, [ride])

  const sendPing = async (rideId, lat, lng) => {
    posRef.current = { lat, lng }
    setSimPos({ lat, lng })
    try {
      const res = await api(`/api/rides/${rideId}/location`, { method: 'POST', body: { lat, lng } })
      if (res && typeof res.odometer_km === 'number') setSimOdo(res.odometer_km)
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

  const samplePolyline = (poly, maxSteps = 22) => {
    if (!Array.isArray(poly) || poly.length < 2) return []
    if (poly.length <= maxSteps) return poly.map((p) => ({ lat: p[0], lng: p[1] }))
    const pts = []
    for (let i = 0; i < maxSteps; i += 1) {
      const idx = Math.round((i * (poly.length - 1)) / (maxSteps - 1))
      pts.push({ lat: poly[idx][0], lng: poly[idx][1] })
    }
    return pts
  }

  const demoDrive = async () => {
    if (!nextStop || !ride) return
    stopSimRef.current = false
    setDriving(true); setError(''); setSimProgress(0)
    try {
      const t = nextStop.point
      const activeAlt = altRoutes.find((r) => r.index === selectedRouteIdx) || altRoutes[0]
      let waypoints = []

      if (aboard.length > 0) {
        const roadPoly = (activeAlt?.polyline?.length > 1 ? activeAlt.polyline : ride.route_polyline) || []
        waypoints = samplePolyline(roadPoly, 22)
      } else {
        const from = posRef.current || { lat: t.lat - 0.04, lng: t.lng - 0.04 }
        try {
          const preview = await api('/api/routes/preview', {
            method: 'POST',
            auth: false,
            body: { pickup: from, dropoff: t, alternatives: 1 },
          })
          const poly = preview?.routes?.[0]?.polyline
          waypoints = samplePolyline(poly, 14)
        } catch {
          waypoints = []
        }
        if (waypoints.length < 2) {
          waypoints = Array.from({ length: 12 }, (_, i) => ({
            lat: from.lat + ((t.lat - from.lat) * i) / 11,
            lng: from.lng + ((t.lng - from.lng) * i) / 11,
          }))
        }
      }

      if (waypoints.length < 2) {
        const from = posRef.current || { lat: t.lat - 0.04, lng: t.lng - 0.04 }
        waypoints = Array.from({ length: 12 }, (_, i) => ({
          lat: from.lat + ((t.lat - from.lat) * i) / 11,
          lng: from.lng + ((t.lng - from.lng) * i) / 11,
        }))
      }

      for (let i = 0; i < waypoints.length; i += 1) {
        if (stopSimRef.current) break
        const wp = waypoints[i]
        await sendPing(ride.id, wp.lat, wp.lng)
        setSimProgress(Math.round(((i + 1) / waypoints.length) * 100))
        if (i < waypoints.length - 1) await sleep(350)
      }
      if (!stopSimRef.current) {
        const msg = `Arrived at ${nextStop.label}!`
        setArrivalNotice(msg)
        toast(msg, 'ok')
      }
      refresh()
    } catch (e) {
      setError(e.message)
    } finally {
      setDriving(false)
    }
  }

  const liveCar = simPos || locations[ride.id] || ride.location
  const markers = [
    ...waiting.map((b) => ({ id: `p-${b.id}`, pos: [b.pickup.lat, b.pickup.lng], kind: 'pickup', label: `Pickup: ${b.passenger?.first_name}` })),
    ...aboard.map((b) => ({ id: `d-${b.id}`, pos: [b.dropoff.lat, b.dropoff.lng], kind: 'dropoff', label: `Drop-off: ${b.passenger?.first_name}` })),
    liveCar && { id: 'car', pos: [liveCar.lat, liveCar.lng], kind: 'car', label: 'Your Vehicle', active: true },
  ].filter(Boolean)

  const lines = altRoutes.length > 0
    ? []
    : Array.isArray(ride.route_polyline) && ride.route_polyline.length > 1
      ? [{ id: 'ride-poly', positions: ride.route_polyline, active: true }]
      : [...waiting, ...aboard].map((b) => ({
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
            {ride.seats_taken} / {ride.seats_capacity} seats · {simOdo ?? ride.odometer_km ?? 0} km driven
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

      <TripJourneyBanner
        stage={
          finished.length > 0 && waiting.length === 0 && aboard.length === 0
            ? 'arrived'
            : aboard.length > 0
              ? 'onboard'
              : ride.status === 'in_progress'
                ? 'enroute'
                : 'booked'
        }
        progressPct={driving ? Math.max(10, simProgress) : null}
        subtitle={`${simOdo ?? ride.odometer_km ?? 0} km driven · ${aboard.length} onboard · ${waiting.length} waiting`}
        arrivalBanner={arrivalNotice}
      />

      <RouteMap
        markers={markers}
        lines={lines}
        routes={altRoutes}
        selectedRouteIndex={selectedRouteIdx}
        onSelectRoute={switchDriverRoute}
        height={380}
      />

      {altRoutes.length > 1 && (
        <Card className="p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <p className="text-sm font-extrabold text-moss-950">Driver Route Control (Click to Switch)</p>
              <p className="text-xs text-moss-600">Selecting an alternative updates your passengers&apos; live map immediately.</p>
            </div>
            {switchingRoute && <Badge tone="moss">Updating route...</Badge>}
          </div>
          <div className="mt-3 grid gap-2 sm:grid-cols-3">
            {altRoutes.map((r) => {
              const active = r.index === selectedRouteIdx
              return (
                <button
                  key={r.index}
                  type="button"
                  disabled={switchingRoute}
                  onClick={() => switchDriverRoute(r.index)}
                  className={`rounded-xl border p-3 text-left transition-colors ${
                    active
                      ? 'border-moss-900 bg-moss-900 text-white'
                      : 'border-moss-200 bg-moss-50/70 text-moss-900 hover:bg-moss-100'
                  }`}
                >
                  <p className="text-sm font-extrabold tabular-nums">
                    {formatDuration(r.duration_min)} · {Math.round(r.distance_km)} km
                  </p>
                  <p className={`mt-0.5 truncate text-xs ${active ? 'text-moss-200' : 'text-moss-600'}`}>
                    {r.summary}
                  </p>
                  {r.toll_advisory && (
                    <p className={`mt-1 truncate text-[11px] font-semibold ${active ? 'text-sand-300' : 'text-sand-700'}`}>
                      {r.toll_advisory}
                    </p>
                  )}
                </button>
              )
            })}
          </div>
        </Card>
      )}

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
          <div className="mt-2.5 flex flex-wrap items-center gap-2">
            <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={!nextStop || driving} onClick={() => { setArrivalNotice(''); demoDrive() }}>
              {driving ? `Driving along route... ${simProgress}%` : 'Demo Drive to Next Stop'}
            </Button>
            {driving && (
              <Button variant="danger" className="px-3 py-1.5 text-xs" onClick={() => { stopSimRef.current = true }}>
                Stop
              </Button>
            )}
          </div>
          {driving && (
            <div className="mt-2.5 h-1.5 w-full overflow-hidden rounded-full bg-moss-100">
              <div
                className="h-full rounded-full bg-moss-800 transition-all duration-300 ease-out"
                style={{ width: `${simProgress}%` }}
              />
            </div>
          )}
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
