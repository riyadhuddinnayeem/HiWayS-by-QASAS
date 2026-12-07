import { useEffect, useState } from 'react'
import PlaceField from '../../components/PlaceField'
import { Alert, Button, Card, Field, Input, Select, money } from '../../components/ui'
import { api } from '../../lib/api'
import { roadKm } from '../../lib/geo'
import { atHour, formatWhen, toLocalInput } from '../../lib/time'
import useCategories, { seatsText } from '../../lib/useCategories'
import { useRealtime } from '../../lib/RealtimeContext'

const EXPIRY = [[30, '30 minutes'], [60, '1 hour'], [180, '3 hours'], [720, '12 hours'], [1440, '24 hours']]

export default function RequestForm({ pickup, dropoff, setPickup, setDropoff, target, setTarget, onCreated }) {
  const { categories } = useCategories()
  const { toast } = useRealtime()
  const [category, setCategory] = useState('sedan')
  const [seats, setSeats] = useState(1)
  const [offer, setOffer] = useState('')
  const [edited, setEdited] = useState(false)
  const [expires, setExpires] = useState(60)
  const [when, setWhen] = useState('now') // 'now' = as soon as possible, 'later' = a chosen time
  const [pickupAt, setPickupAt] = useState(() => toLocalInput(new Date(Math.ceil((Date.now() + 3 * 3600000) / 900000) * 900000))) // in about 3 hours, on a quarter hour
  const [est, setEst] = useState(null)
  const [state, setState] = useState({ busy: false, error: '' })

  const distance = pickup && dropoff ? roadKm(pickup, dropoff) : null
  const card = categories?.find((c) => c.key === category)

  // Fair fare for the chosen vehicle and distance (same engine the server uses to check the offer)
  useEffect(() => {
    if (!distance || distance < 1) { setEst(null); return undefined }
    const id = setTimeout(() => {
      api('/api/fare/estimate', { method: 'POST', auth: false, body: { category, distance_km: distance } })
        .then(setEst).catch(() => setEst(null))
    }, 200)
    return () => clearTimeout(id)
  }, [category, distance])

  useEffect(() => { if (est && !edited) setOffer(String(est.total)) }, [est, edited])
  useEffect(() => { if (card && seats > card.seats_max) setSeats(card.seats_max) }, [card, seats])

  const offerNum = parseInt(offer, 10)
  const validOffer = Number.isInteger(offerNum) && offerNum > 0 && offerNum % 5 === 0
  const nudge = (d) => { setEdited(true); setOffer(String(Math.max(5, (validOffer ? offerNum : est?.total || 0) + d))) }
  const tooClose = distance !== null && distance < 1.25
  const pickupMs = new Date(pickupAt).getTime()
  const timeError = when === 'later' && !(Number.isFinite(pickupMs) && pickupMs >= Date.now() + 10 * 60000)
    ? 'Choose a pickup time at least 10 minutes from now.'
    : when === 'later' && pickupMs > Date.now() + 14 * 86400000 ? 'You can book at most 14 days ahead.' : ''
  const pickIn = (d) => setPickupAt(toLocalInput(d))

  const submit = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '' })
    try {
      await api('/api/requests', {
        method: 'POST',
        body: {
          category, seats: Number(seats), offered_fare: offerNum, expires_in_minutes: expires,
          pickup_time: when === 'later' ? new Date(pickupAt).toISOString() : null,
          pickup: { name: pickup.name, lat: pickup.lat, lng: pickup.lng },
          dropoff: { name: dropoff.name, lat: dropoff.lat, lng: dropoff.lng },
        },
      })
      toast('Your request is in the Passenger Pool. Drivers can now bid.', 'ok')
      setPickup(null); setDropoff(null); setTarget('pickup'); setOffer(''); setEdited(false); setEst(null); setWhen('now')
      setState({ busy: false, error: '' })
      onCreated?.()
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  return (
    <Card className="p-5 sm:p-6">
      <h2 className="text-xl font-extrabold tracking-tight">Request a ride</h2>
      <p className="mt-1 text-sm text-moss-700">Pick your route, name your fare. Drivers heading your way will bid.</p>
      <form onSubmit={submit} className="mt-5 space-y-4">
        <PlaceField label="Pickup point" value={pickup} onChange={(p) => { setPickup(p); if (p) setTarget('dropoff') }} active={target === 'pickup'} onActivate={() => setTarget('pickup')} />
        <PlaceField label="Drop-off point" value={dropoff} onChange={setDropoff} active={target === 'dropoff'} onActivate={() => setTarget('dropoff')} pinColor="bg-moss-950" />
        <p className="-mt-1 text-xs text-moss-600">Tip: press <strong>Map</strong> next to a field, then click the exact spot on the map.</p>

        <div className="grid gap-4 sm:grid-cols-[1fr_7rem]">
          <Field label="Vehicle">
            <Select value={category} onChange={(e) => { setCategory(e.target.value); setEdited(false) }}>
              {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label} ({seatsText(c)} seats)</option>)}
            </Select>
          </Field>
          <Field label="Passengers">
            <Input type="number" min="1" max={card?.seats_max || 4} value={seats} onChange={(e) => setSeats(e.target.value)} />
          </Field>
        </div>

        <fieldset>
          <legend className="mb-1.5 text-sm font-semibold text-moss-900">Pickup time</legend>
          <div role="radiogroup" aria-label="Pickup time" className="grid grid-cols-2 gap-2">
            {[['now', 'As soon as possible'], ['later', 'Schedule for later']].map(([k, l]) => (
              <button key={k} type="button" role="radio" aria-checked={when === k} onClick={() => setWhen(k)}
                className={`rounded-xl border px-3 py-2.5 text-sm font-semibold transition-colors ${when === k ? 'border-moss-800 bg-moss-800 text-white' : 'border-moss-200 bg-white text-moss-800 hover:bg-moss-50'}`}>{l}</button>
            ))}
          </div>
          {when === 'later' && (
            <div className="mt-3 space-y-2">
              <Input type="datetime-local" aria-label="Pickup date and time" required value={pickupAt} onChange={(e) => setPickupAt(e.target.value)}
                min={toLocalInput(new Date(Date.now() + 10 * 60000))} max={toLocalInput(new Date(Date.now() + 14 * 86400000))} />
              <div className="flex flex-wrap gap-2 text-xs">
                {[['In 2 hours', () => new Date(Date.now() + 2 * 3600000)], ['Tomorrow 8:00', () => atHour(1, 8)], ['Tomorrow 18:00', () => atHour(1, 18)]].map(([l, f]) => (
                  <button key={l} type="button" onClick={() => pickIn(f())} className="rounded-full bg-moss-100 px-3 py-1 font-semibold text-moss-800 hover:bg-moss-200">{l}</button>
                ))}
              </div>
              {timeError
                ? <p className="text-xs font-medium text-clay-500">{timeError}</p>
                : <p className="text-xs text-moss-600">Pickup: <strong>{formatWhen(new Date(pickupAt).toISOString())}</strong>. Your request stays open until shortly after this time, so drivers can plan ahead.</p>}
            </div>
          )}
        </fieldset>

        <div className="rounded-2xl bg-moss-50 p-4">
          {!distance && <p className="text-sm text-moss-600">Choose pickup and drop-off to see the fair fare.</p>}
          {tooClose && <p className="text-sm font-medium text-clay-500">These points are too close together for an intercity trip.</p>}
          {est && !tooClose && (
            <div className="flex flex-wrap items-end justify-between gap-3">
              <div>
                <p className="text-xs font-bold uppercase tracking-wider text-moss-600">Fair fare for {distance} km</p>
                <p className="text-3xl font-extrabold tracking-tight">{money(est.total)}</p>
              </div>
              <p className="text-sm text-moss-700">Usual bids: <strong>{money(est.bid_min)}</strong> to <strong>{money(est.bid_max)}</strong></p>
            </div>
          )}
        </div>

        <Field label="Your offer (BDT)" hint="In steps of 5. Drivers can accept it as it is, or counter. You decide on every counter.">
          <div className="flex gap-2">
            <button type="button" onClick={() => nudge(-50)} className="rounded-xl border border-moss-200 bg-white px-3.5 text-sm font-bold hover:bg-moss-50" aria-label="Decrease offer by 50">-50</button>
            <Input type="number" min="5" step="5" required value={offer} onChange={(e) => { setEdited(true); setOffer(e.target.value) }} className="text-center text-lg font-bold" />
            <button type="button" onClick={() => nudge(50)} className="rounded-xl border border-moss-200 bg-white px-3.5 text-sm font-bold hover:bg-moss-50" aria-label="Increase offer by 50">+50</button>
          </div>
          {est && validOffer && offerNum < est.bid_min && <span className="mt-1 block text-xs font-medium text-sand-700">Below the usual range, so fewer drivers may accept.</span>}
          {est && validOffer && offerNum > est.bid_max && <span className="mt-1 block text-xs font-medium text-sand-700">Above the usual range. You may be paying more than needed.</span>}
        </Field>

        {when === 'now' && (
          <Field label="Keep the request open for">
            <Select value={expires} onChange={(e) => setExpires(Number(e.target.value))}>
              {EXPIRY.map(([m, label]) => <option key={m} value={m}>{label}</option>)}
            </Select>
          </Field>
        )}

        <Alert>{state.error}</Alert>
        <Button type="submit" className="w-full" disabled={state.busy || !pickup || !dropoff || tooClose || !validOffer || !!timeError}>
          {state.busy ? 'Posting...' : 'Post to Passenger Pool'}
        </Button>
      </form>
    </Card>
  )
}
