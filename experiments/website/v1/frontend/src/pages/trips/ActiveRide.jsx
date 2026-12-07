import { useEffect, useRef, useState } from 'react'
import { Alert, Badge, Button, Card, StatusBadge, money } from '../../components/ui'
import { GivenRating, RatingBadge } from '../../components/Stars'
import { api } from '../../lib/api'
import { nearestPlaceName } from '../../lib/geo'
import { useRealtime } from '../../lib/RealtimeContext'
import { HOURS_BEFORE_START, formatWhen, tooEarlyToStart } from '../../lib/time'

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

export default function ActiveRide({ ride, onChanged, title = 'Your ride' }) {
  const { toast } = useRealtime()
  const [error, setError] = useState('')
  const [busy, setBusy] = useState('')
  const [sharing, setSharing] = useState(false)
  const [driving, setDriving] = useState(false)
  const pos = useRef(ride.location ? { lat: ride.location.lat, lng: ride.location.lng } : null)
  const lastSent = useRef(0)

  const early = ride.status === 'open' && tooEarlyToStart(ride.starts_at)
  const scheduled = ride.status === 'open' && ride.starts_at && new Date(ride.starts_at).getTime() > Date.now() + 10 * 60000
  const waiting = ride.bookings.filter((b) => b.status === 'confirmed')
  const aboard = ride.bookings.filter((b) => b.status === 'onboard')
  const finished = ride.bookings.filter((b) => ['completed', 'cancelled'].includes(b.status))

  const send = async (lat, lng) => {
    pos.current = { lat, lng }
    await api(`/api/rides/${ride.id}/location`, { method: 'POST', body: { lat, lng } })
  }

  // Real GPS: share the phone's position every few seconds while switched on
  useEffect(() => {
    if (!sharing) return undefined
    if (!navigator.geolocation) { setError('This browser cannot share a location.'); setSharing(false); return undefined }
    const id = navigator.geolocation.watchPosition(
      (p) => {
        if (Date.now() - lastSent.current < 8000) return
        lastSent.current = Date.now()
        send(p.coords.latitude, p.coords.longitude).catch((e) => setError(e.message))
      },
      () => { setError('Location permission was denied.'); setSharing(false) },
      { enableHighAccuracy: true },
    )
    return () => navigator.geolocation.clearWatch(id)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sharing, ride.id])

  const act = async (key, fn, okMessage) => {
    setBusy(key); setError('')
    try {
      const out = await fn()
      if (okMessage) toast(okMessage(out), 'ok')
      onChanged()
    } catch (e) {
      setError(e.message)
    } finally {
      setBusy('')
    }
  }
  const post = (path, body) => () => api(path, { method: 'POST', body })

  // Demo: drive the car in a straight line to the next stop, so the whole flow can be tried without moving.
  const nextStop = waiting[0]
    ? { point: waiting[0].pickup, label: `pickup of ${waiting[0].passenger?.first_name}` }
    : aboard[0] ? { point: aboard[0].dropoff, label: `drop-off of ${aboard[0].passenger?.first_name}` } : null

  const demoDrive = async () => {
    if (!nextStop) return
    setDriving(true); setError('')
    try {
      const t = nextStop.point
      const from = pos.current || { lat: t.lat - 0.25, lng: t.lng - 0.25 }
      const steps = 8
      for (let i = 0; i <= steps; i++) {
        await send(from.lat + ((t.lat - from.lat) * i) / steps, from.lng + ((t.lng - from.lng) * i) / steps)
        await sleep(450)
      }
      onChanged()
    } catch (e) {
      setError(e.message)
    } finally {
      setDriving(false)
    }
  }

  const label = (b) => `${nearestPlaceName(b.pickup)} to ${nearestPlaceName(b.dropoff)}`

  return (
    <Card className="border-moss-300 p-5 sm:p-6">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex items-center gap-2">
            <h2 className="text-xl font-extrabold tracking-tight">{title}</h2>
            <StatusBadge status={ride.status} />
            {scheduled && <Badge tone="dark">{formatWhen(ride.starts_at)}</Badge>}
          </div>
          <p className="mt-1 text-sm text-moss-700">
            {ride.seats_taken} of {ride.seats_capacity} seats booked · {ride.odometer_km} km driven
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          {ride.status === 'open' && ride.bookings.length > 0 && (
            <Button className="px-4 py-2" disabled={!!busy || early} title={early ? `You can start this ride ${HOURS_BEFORE_START} hours before ${formatWhen(ride.starts_at)}` : ''} onClick={() => act('start', post(`/api/rides/${ride.id}/start`), () => 'Ride started')}>Start ride</Button>
          )}
          <Button variant="outline" className="px-4 py-2" disabled={!!busy || aboard.length > 0} onClick={() => window.confirm('Finish this ride? Passengers not picked up yet will be cancelled.') && act('complete', post(`/api/rides/${ride.id}/complete`), () => 'Ride completed')} title={aboard.length ? 'Drop off everyone on board first' : ''}>
            Finish ride
          </Button>
        </div>
      </div>

      {early && <p className="mt-3 rounded-xl bg-sand-100 px-4 py-2.5 text-sm font-medium text-sand-700">Scheduled for {formatWhen(ride.starts_at)}. You can start it {HOURS_BEFORE_START} hours before.</p>}

      <ul className="mt-5 space-y-3">
        {[...waiting, ...aboard].map((b) => (
          <li key={b.id} className="rounded-xl border border-moss-200 bg-white p-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="font-bold">{b.passenger?.first_name || 'Passenger'} <span className="font-medium text-moss-600">· {b.seats} seat{b.seats > 1 ? 's' : ''}</span> <RatingBadge rating={b.passenger?.rating} className="ml-1" /></p>
                <p className="text-sm text-moss-700">{label(b)}</p>
                <p className="text-xs text-moss-600">{b.pickup_time && <strong>Pickup {formatWhen(b.pickup_time).toLowerCase()} · </strong>}Agreed {money(b.agreed_fare)} {b.joined_ongoing && <Badge tone="sand">joined while moving</Badge>}</p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <StatusBadge status={b.status} />
                {b.status === 'confirmed' && (
                  <>
                    <Button className="px-4 py-1.5" disabled={!!busy} onClick={() => act(`p${b.id}`, post(`/api/rides/${ride.id}/bookings/${b.id}/pickup`), () => `${b.passenger?.first_name} is on board`)}>Picked up</Button>
                    <Button variant="danger" className="px-3 py-1.5 text-xs" disabled={!!busy} onClick={() => window.confirm('Cancel this booking?') && act(`c${b.id}`, post(`/api/rides/${ride.id}/bookings/${b.id}/cancel`), () => 'Booking cancelled')}>No-show</Button>
                  </>
                )}
                {b.status === 'onboard' && (
                  <Button className="px-4 py-1.5" disabled={!!busy} onClick={() => act(`d${b.id}`, post(`/api/rides/${ride.id}/bookings/${b.id}/dropoff`, {}), (o) => `${b.passenger?.first_name} dropped off. Final fare ${money(o.final_fare)}`)}>Drop off</Button>
                )}
              </div>
            </div>
          </li>
        ))}
        {finished.map((b) => (
          <li key={b.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-moss-50 px-4 py-3 text-sm">
            <span><strong>{b.passenger?.first_name}</strong> · {label(b)}</span>
            <span className="flex flex-wrap items-center gap-2">{b.status === 'completed' && (b.my_rating ? <GivenRating stars={b.my_rating} /> : <button className="text-xs font-semibold text-moss-800 underline" onClick={() => document.getElementById(`rate-${b.id}`)?.scrollIntoView({ behavior: 'smooth', block: 'center' })}>Rate passenger</button>)}<StatusBadge status={b.status} />{b.final_fare != null && <strong>{money(b.final_fare)}</strong>}</span>
          </li>
        ))}
        {!ride.bookings.length && <li className="text-sm text-moss-700">No passengers on this ride.</li>}
      </ul>

      {!early && <div className="mt-5 grid gap-3 rounded-2xl bg-moss-50 p-4 sm:grid-cols-2">
        <div>
          <p className="text-sm font-bold">Live location</p>
          <p className="text-xs text-moss-600">Passengers see your car on their map. The shared fare is measured on the distance you drive.</p>
          <Button variant={sharing ? 'primary' : 'outline'} className="mt-2 px-4 py-1.5 text-xs" onClick={() => setSharing((s) => !s)}>{sharing ? 'Sharing: tap to stop' : 'Share my GPS'}</Button>
        </div>
        <div>
          <p className="text-sm font-bold">Try it without driving</p>
          <p className="text-xs text-moss-600">Demo: moves the car in a straight line to the next stop.</p>
          <Button variant="secondary" className="mt-2 px-4 py-1.5 text-xs" disabled={!nextStop || driving} onClick={demoDrive}>
            {driving ? 'Driving...' : nextStop ? `Drive to ${nextStop.label}` : 'Nothing to drive to'}
          </Button>
        </div>
      </div>}
      {error && <div className="mt-4"><Alert>{error}</Alert></div>}
    </Card>
  )
}
