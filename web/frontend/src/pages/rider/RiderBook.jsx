import { useEffect, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import PlaceField from '../../components/PlaceField'
import RouteMap, { formatDuration } from '../../components/RouteMap'
import { Alert, Badge, Button, Field, Input, Select, money } from '../../components/ui'
import { api } from '../../lib/api'
import { roadKm } from '../../lib/geo'
import { reversePlace } from '../../lib/places'
import { useRealtime } from '../../lib/RealtimeContext'
import { atHour, formatWhen, toLocalInput } from '../../lib/time'
import useCategories, { seatsText } from '../../lib/useCategories'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const QUORUM_CATS = new Set(['microbus', 'grand_cabin', 'coaster'])

export default function RiderBook() {
  useTitle('Book a Ride')
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const { categories } = useCategories()
  const { toast } = useRealtime()
  const { data: savedPlaces } = useFetch('/api/places/saved', 0)

  const [tripMode, setTripMode] = useState(params.get('mode') === 'private_full' ? 'private_full' : 'shared')
  const [pickup, setPickup] = useState(null)
  const [dropoff, setDropoff] = useState(null)
  const [target, setTarget] = useState('pickup') // 'pickup' | 'dropoff'
  const [category, setCategory] = useState('sedan')
  const [seats, setSeats] = useState(1)
  const [when, setWhen] = useState('now')
  const [pickupAt, setPickupAt] = useState(() => toLocalInput(new Date(Math.ceil((Date.now() + 3 * 3600000) / 900000) * 900000)))
  const [paymentMethod, setPaymentMethod] = useState('cash')
  const [luggage, setLuggage] = useState('small')
  const [acPreferred, setAcPreferred] = useState(true)
  const [poolPref, setPoolPref] = useState('any') // 'any' | 'women_only' | 'family_only'

  const [est, setEst] = useState(null)
  const [routes, setRoutes] = useState([])
  const [selectedRouteIdx, setSelectedRouteIdx] = useState(0)
  const [routeLoading, setRouteLoading] = useState(false)
  const [offer, setOffer] = useState('')
  const [edited, setEdited] = useState(false)
  const [state, setState] = useState({ busy: false, error: '' })

  const primaryRoute = routes[0] || null
  const activeRoute = routes.find((r) => r.index === selectedRouteIdx) || primaryRoute
  const distance = primaryRoute?.distance_km ?? (pickup && dropoff ? roadKm(pickup, dropoff) : null)
  const card = categories?.find((c) => c.key === category)
  const isQuorum = tripMode === 'shared' && QUORUM_CATS.has(category)

  useEffect(() => {
    if (!pickup || !dropoff) {
      setRoutes([])
      setSelectedRouteIdx(0)
      return undefined
    }
    let cancelled = false
    setRouteLoading(true)
    const id = setTimeout(() => {
      api('/api/routes/preview', {
        method: 'POST',
        auth: false,
        body: {
          pickup: { lat: pickup.lat, lng: pickup.lng },
          dropoff: { lat: dropoff.lat, lng: dropoff.lng },
          pickup_time: when === 'later' ? new Date(pickupAt).toISOString() : null,
          alternatives: 3,
        },
      })
        .then((res) => {
          if (cancelled) return
          const list = Array.isArray(res?.routes) ? res.routes : []
          setRoutes(list)
          setSelectedRouteIdx(0)
        })
        .catch(() => {
          if (!cancelled) setRoutes([])
        })
        .finally(() => {
          if (!cancelled) setRouteLoading(false)
        })
    }, 180)
    return () => {
      cancelled = true
      clearTimeout(id)
    }
  }, [pickup, dropoff, when, pickupAt])

  useEffect(() => {
    if (!distance || distance < 1) { setEst(null); return undefined }
    const id = setTimeout(() => {
      api('/api/fare/estimate', {
        method: 'POST',
        auth: false,
        body: {
          category,
          distance_km: distance,
          pickup_lat: pickup.lat,
          pickup_lng: pickup.lng,
          dropoff_lat: dropoff.lat,
          dropoff_lng: dropoff.lng,
          pickup_time: when === 'later' ? new Date(pickupAt).toISOString() : null,
        },
      })
        .then(setEst)
        .catch(() => setEst(null))
    }, 220)
    return () => clearTimeout(id)
  }, [category, distance, pickup, dropoff, when, pickupAt])

  useEffect(() => {
    if (est && !edited) setOffer(String(est.total))
  }, [est, edited])

  useEffect(() => {
    if (card && seats > card.seats_max) setSeats(card.seats_max)
  }, [card, seats])

  const pickOnMap = async ({ lat, lng }) => {
    const place = { name: `${lat.toFixed(4)}, ${lng.toFixed(4)}`, lat, lng }
    if (target === 'pickup') { setPickup(place); setTarget('dropoff') } else { setDropoff(place) }
    try {
      const rev = await reversePlace(lat, lng)
      if (rev?.name) {
        const named = { name: rev.name, detail: rev.detail || '', lat, lng }
        if (target === 'pickup') setPickup(named)
        else setDropoff(named)
      }
    } catch { /* keep coords */ }
  }

  const offerNum = parseInt(offer, 10)
  const validOffer = Number.isInteger(offerNum) && offerNum > 0 && offerNum % 5 === 0
  const tooClose = distance !== null && distance < 1.25
  const nudge = (d) => { setEdited(true); setOffer(String(Math.max(5, (validOffer ? offerNum : est?.total || 0) + d))) }

  const submit = async (e) => {
    e.preventDefault()
    if (!pickup || !dropoff || !validOffer) return
    setState({ busy: true, error: '' })
    try {
      await api('/api/requests', {
        method: 'POST',
        body: {
          category,
          seats: Math.max(1, Math.min(card?.seats_max || 4, Number(seats) || 1)),
          offered_fare: offerNum,
          distance_km: distance || undefined,
          trip_mode: tripMode,
          payment_method: paymentMethod,
          luggage,
          ac_preferred: acPreferred,
          pool_preference: tripMode === 'shared' ? poolPref : 'any',
          expires_in_minutes: when === 'now' ? 30 : 120,
          pickup_time: when === 'later' ? new Date(pickupAt).toISOString() : null,
          pickup: { name: pickup.name, lat: pickup.lat, lng: pickup.lng },
          dropoff: { name: dropoff.name, lat: dropoff.lat, lng: dropoff.lng },
        },
      })
      toast('Request posted to the Passenger Pool! Watching for driver bids.', 'ok')
      navigate('/rider/active')
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  const markers = [
    pickup && { id: 'pickup', pos: [pickup.lat, pickup.lng], kind: 'pickup', label: `Pickup: ${pickup.name}` },
    dropoff && { id: 'dropoff', pos: [dropoff.lat, dropoff.lng], kind: 'dropoff', label: `Drop-off: ${dropoff.name}` },
  ].filter(Boolean)

  const lines = []
  if (routes.length === 0 && pickup && dropoff) {
    lines.push({ id: 'route', positions: [[pickup.lat, pickup.lng], [dropoff.lat, dropoff.lng]], dashed: true })
  }

  const tolls = activeRoute?.toll_advisory ? [activeRoute.toll_advisory] : (est?.tolls || est?.toll_advisory || [])
  const savedList = Array.isArray(savedPlaces) ? savedPlaces : (savedPlaces?.items || [])

  return (
    <div className="relative flex min-h-[calc(100vh-3.5rem)] flex-col lg:min-h-screen lg:flex-row">
      {/* Left Floating Booking Panel */}
      <div className="z-20 w-full shrink-0 border-b border-moss-200 bg-white p-4 sm:p-5 lg:h-screen lg:w-[440px] lg:overflow-y-auto lg:border-b-0 lg:border-r">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-xl font-extrabold tracking-tight text-moss-950">Book Intercity Ride</h1>
            <p className="text-xs text-moss-600">Pick route, name your fare, get bids from verified drivers.</p>
          </div>
          {target && (
            <Badge tone="moss">Pin: {target}</Badge>
          )}
        </div>

        {/* Trip Mode Switcher */}
        <div className="mt-4 grid grid-cols-2 gap-1.5 rounded-xl bg-moss-100 p-1" role="radiogroup" aria-label="Trip mode">
          {[
            ['shared', 'Shared Pool', 'Split common road'],
            ['private_full', 'Full-Car Private', 'Locked whole car'],
          ].map(([k, title, sub]) => (
            <button
              key={k}
              type="button"
              role="radio"
              aria-checked={tripMode === k}
              onClick={() => setTripMode(k)}
              className={`rounded-lg px-3 py-2 text-left transition-colors ${tripMode === k ? 'bg-moss-900 text-white shadow-xs' : 'text-moss-800 hover:bg-moss-200/60'}`}
            >
              <p className="text-xs font-bold">{title}</p>
              <p className={`text-[10px] ${tripMode === k ? 'text-moss-300' : 'text-moss-600'}`}>{sub}</p>
            </button>
          ))}
        </div>

        <form onSubmit={submit} className="mt-4 space-y-3.5">
          <PlaceField
            label="Pickup point"
            value={pickup}
            savedPlaces={savedList}
            onChange={(p) => { setPickup(p); if (p) setTarget('dropoff') }}
            active={target === 'pickup'}
            onActivate={() => setTarget('pickup')}
          />
          <PlaceField
            label="Drop-off point"
            value={dropoff}
            savedPlaces={savedList}
            onChange={setDropoff}
            active={target === 'dropoff'}
            onActivate={() => setTarget('dropoff')}
            pinColor="bg-moss-950"
          />

          <div className="grid grid-cols-[1fr_5.5rem] gap-3">
            <Field label="Vehicle">
              <Select value={category} onChange={(e) => { setCategory(e.target.value); setEdited(false) }}>
                {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label} ({seatsText(c)} seats)</option>)}
              </Select>
            </Field>
            <Field label="Seats">
              <Input type="number" min="1" max={card?.seats_max || 4} value={seats} onChange={(e) => setSeats(e.target.value)} />
            </Field>
          </div>

          {isQuorum && (
            <div className="rounded-xl border border-sand-300 bg-sand-100/70 px-3.5 py-2.5 text-xs text-sand-700">
              <strong>Per-Seat Quorum Pool:</strong> Large vehicles confirm automatically once ≥60% of seats meet the driver&apos;s floor.
            </div>
          )}

          {/* Schedule */}
          <div>
            <p className="mb-1.5 text-xs font-bold uppercase tracking-wider text-moss-600">Departure</p>
            <div className="grid grid-cols-2 gap-2">
              {[['now', 'Leave Now'], ['later', 'Schedule']].map(([k, l]) => (
                <button
                  key={k}
                  type="button"
                  onClick={() => setWhen(k)}
                  className={`rounded-xl border py-2 text-xs font-bold transition-colors ${when === k ? 'border-moss-900 bg-moss-900 text-white' : 'border-moss-200 bg-white text-moss-800 hover:bg-moss-50'}`}
                >
                  {l}
                </button>
              ))}
            </div>
            {when === 'later' && (
              <div className="mt-2 space-y-1.5">
                <Input
                  type="datetime-local"
                  required
                  value={pickupAt}
                  onChange={(e) => setPickupAt(e.target.value)}
                  min={toLocalInput(new Date(Date.now() + 10 * 60000))}
                  max={toLocalInput(new Date(Date.now() + 14 * 86400000))}
                />
                <div className="flex flex-wrap gap-1.5 text-[11px]">
                  {[['In 2h', () => new Date(Date.now() + 2 * 3600000)], ['Tomorrow 8am', () => atHour(1, 8)], ['Tomorrow 6pm', () => atHour(1, 18)]].map(([l, fn]) => (
                    <button key={l} type="button" onClick={() => setPickupAt(toLocalInput(fn()))} className="rounded-full bg-moss-100 px-2.5 py-1 font-semibold text-moss-800 hover:bg-moss-200">{l}</button>
                  ))}
                </div>
                <p className="text-[11px] text-moss-600">Pickup: <strong>{formatWhen(new Date(pickupAt).toISOString())}</strong></p>
              </div>
            )}
          </div>

          {/* Comfort & Safety Preferences */}
          <div className="rounded-2xl border border-moss-100 bg-moss-50/70 p-3.5 space-y-3">
            <p className="text-xs font-bold uppercase tracking-wider text-moss-600">Comfort & Co-Rider Options</p>
            <div className="grid grid-cols-2 gap-2.5">
              <Field label="Luggage">
                <Select value={luggage} onChange={(e) => setLuggage(e.target.value)} className="py-2 text-xs">
                  <option value="none">No luggage</option>
                  <option value="small">Small (1 bag)</option>
                  <option value="medium">Medium (2 bags)</option>
                  <option value="large">Large / Trunk</option>
                </Select>
              </Field>
              <Field label="Payment">
                <Select value={paymentMethod} onChange={(e) => setPaymentMethod(e.target.value)} className="py-2 text-xs">
                  <option value="cash">Cash to Driver</option>
                  <option value="online">Online (bKash / Card)</option>
                </Select>
              </Field>
            </div>
            <label className="flex items-center gap-2 text-xs font-semibold text-moss-800">
              <input type="checkbox" checked={acPreferred} onChange={(e) => setAcPreferred(e.target.checked)} className="h-4 w-4 accent-moss-800" />
              AC preferred for highway comfort
            </label>
            {tripMode === 'shared' && (
              <Field label="Co-rider pool preference">
                <Select value={poolPref} onChange={(e) => setPoolPref(e.target.value)} className="py-2 text-xs">
                  <option value="any">Any verified co-riders</option>
                  <option value="women_only">Women-Only Co-Riders (Verified Driver)</option>
                  <option value="family_only">Family Pool Only</option>
                </Select>
              </Field>
            )}
          </div>

          {/* 7-Factor BD-DPM Estimate + Bid Input */}
          <div className="rounded-2xl border border-moss-200 bg-moss-50 p-4">
            {!distance && <p className="text-xs text-moss-600">Select pickup and drop-off (or click the map) to calculate the 7-factor fair fare.</p>}
            {tooClose && <p className="text-xs font-semibold text-clay-500">Points are too close for an intercity highway trip.</p>}
            {est && !tooClose && (
              <>
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <p className="text-[11px] font-bold uppercase tracking-wider text-moss-600">
                      {est.distance_km || Math.round(distance)} km {est.eta_minutes ? `· ~${Math.round(est.eta_minutes)} min` : ''}
                    </p>
                    <p className="text-xs text-moss-700 tabular-nums">
                      Fair fare: <strong>{money(est.total)}</strong> · Range {money(est.bid_min)}–{money(est.bid_max)}
                    </p>
                  </div>
                  {est.multiplier && Number(est.multiplier) > 1.02 && (
                    <Badge tone={Number(est.multiplier) > 1.3 ? 'sand' : 'moss'}>{Number(est.multiplier).toFixed(2)}× Peak</Badge>
                  )}
                </div>

                {Array.isArray(tolls) && tolls.length > 0 && (
                  <p className="mt-2 rounded-lg bg-sand-100 px-2.5 py-1.5 text-[11px] font-semibold text-sand-700">
                    Toll advisory: {tolls.map((t) => (typeof t === 'string' ? t : `${t.name} (~${money(t.fee || t.amount || 0)})`)).join(', ')}
                  </p>
                )}

                <div className="mt-3 flex items-center gap-2">
                  <button type="button" onClick={() => nudge(-50)} className="rounded-xl border border-moss-300 bg-white px-3 py-2 text-xs font-bold text-moss-900 hover:bg-moss-100">-50</button>
                  <Input
                    type="number"
                    step="5"
                    min="5"
                    required
                    value={offer}
                    onChange={(e) => { setEdited(true); setOffer(e.target.value) }}
                    className="text-center text-lg font-extrabold tabular-nums"
                    aria-label="Your offered fare"
                  />
                  <button type="button" onClick={() => nudge(50)} className="rounded-xl border border-moss-300 bg-white px-3 py-2 text-xs font-bold text-moss-900 hover:bg-moss-100">+50</button>
                </div>
                {paymentMethod === 'online' && tripMode === 'shared' && (
                  <p className="mt-2 text-[11px] text-moss-700">
                    Online Shared Pool: pay your agreed solo fare upfront; shared-ride savings are credited instantly to your HiWayS Wallet on drop-off.
                  </p>
                )}
              </>
            )}
          </div>

          <Alert>{state.error}</Alert>
          <Button type="submit" disabled={state.busy || !pickup || !dropoff || tooClose || !validOffer} className="w-full py-3">
            {state.busy ? 'Posting to Passenger Pool...' : `Post ${tripMode === 'private_full' ? 'Full-Car' : 'Shared'} Request`}
          </Button>
        </form>
      </div>

      {/* Right Full-Bleed Map */}
      <div className="relative min-h-[380px] flex-1 bg-moss-100 lg:h-screen">
        <RouteMap
          markers={markers}
          lines={lines}
          routes={routes}
          selectedRouteIndex={selectedRouteIdx}
          onSelectRoute={setSelectedRouteIdx}
          onPick={pickOnMap}
          height="100%"
          className="h-full rounded-none border-0 shadow-none"
        />
        <div className="pointer-events-none absolute left-4 top-4 z-[400] rounded-full border border-moss-200 bg-white/95 px-3.5 py-1.5 text-xs font-bold text-moss-900 shadow-sm backdrop-blur">
          {routeLoading ? 'Calculating Bangladesh road routes...' : <>Click map to set <span className="text-moss-600">{target}</span> pin</>}
        </div>
        {routes.length > 0 && (
          <div className="absolute bottom-4 left-4 right-4 z-[400] flex flex-wrap gap-2">
            {routes.map((r) => {
              const active = r.index === selectedRouteIdx
              return (
                <button
                  key={r.index}
                  type="button"
                  onClick={() => setSelectedRouteIdx(r.index)}
                  className={`rounded-xl border px-3 py-2 text-left text-xs shadow-sm backdrop-blur transition-colors ${
                    active
                      ? 'border-moss-900 bg-moss-900/95 text-white'
                      : 'border-moss-200 bg-white/95 text-moss-900 hover:bg-moss-50'
                  }`}
                >
                  <p className="font-extrabold tabular-nums">
                    {formatDuration(r.duration_min)} · {Math.round(r.distance_km)} km
                    {r.is_fastest && <span className={`ml-1.5 rounded-full px-1.5 py-0.5 text-[10px] ${active ? 'bg-white/20 text-white' : 'bg-moss-100 text-moss-700'}`}>Fastest</span>}
                  </p>
                  <p className={`mt-0.5 max-w-[220px] truncate text-[11px] ${active ? 'text-moss-200' : 'text-moss-600'}`}>
                    {r.summary}
                  </p>
                </button>
              )
            })}
          </div>
        )}
      </div>
    </div>
  )
}
