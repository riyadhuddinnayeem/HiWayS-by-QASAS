import { useEffect, useState } from 'react'
import { Alert, Badge, Button, Card, Field, Input, PageHeader, Select, money } from '../components/ui'
import PlaceField from '../components/PlaceField'
import { api } from '../lib/api'
import { roadKm } from '../lib/geo'
import useCategories from '../lib/useCategories'
import useTitle from '../lib/useTitle'

const services = [
  ['Intercity Shared Pool', 'Travel between cities in a shared vehicle. Sedans & MPVs confirm instantly; Microbuses & Coasters support Per-Seat Quorum Pool.'],
  ['Full-Car Private Booking', 'Reserve the entire cabin exclusively with bilateral bidding—no other passengers can join once confirmed.'],
  ['7-Factor BD-DPM Pricing', 'Transparent Bangladesh Dynamic Pricing incorporating distance taper, live weather, time-of-day, route demand, destination return-trip risk, and Eid peak caps.'],
  ['Two-Way Bidding', 'Drivers accept your offered fare or counter-bid. Compare ratings, verified badges, and co-rider previews before deciding.'],
  ['Win-Win Fare Splitting', 'Each common highway stretch is divided by seat weight. Passengers save up to 40% while drivers earn a multi-stop bonus.'],
  ['Rent-a-Car Charter', 'Published daily body rent + fuel across 6 vehicle classes with clear 10h / 200km daily allowance and night-halt rules.'],
]

function FareEstimator() {
  const { categories } = useCategories()
  const [category, setCategory] = useState('sedan')
  const [pickup, setPickup] = useState({ name: 'Dhaka', lat: 23.8103, lng: 90.4125 })
  const [dropoff, setDropoff] = useState({ name: 'Chattogram', lat: 22.3569, lng: 91.7832 })
  const [km, setKm] = useState('250')
  const [min, setMin] = useState('')
  const [result, setResult] = useState(null)
  const [error, setError] = useState('')

  useEffect(() => {
    if (pickup && dropoff) {
      const estKm = Math.max(5, Math.round(roadKm(pickup, dropoff)))
      setKm(String(estKm))
    }
  }, [pickup, dropoff])

  useEffect(() => {
    const distance = parseFloat(km)
    if (!distance || distance <= 0) { setResult(null); setError(''); return undefined }
    const id = setTimeout(() => {
      api('/api/fare/estimate', {
        method: 'POST',
        auth: false,
        body: {
          category,
          distance_km: distance,
          duration_min: min === '' ? null : parseFloat(min),
          pickup_lat: pickup?.lat,
          pickup_lng: pickup?.lng,
          dropoff_lat: dropoff?.lat,
          dropoff_lng: dropoff?.lng,
        },
      })
        .then((r) => { setResult(r); setError('') })
        .catch((e) => { setResult(null); setError(e.message) })
    }, 250)
    return () => clearTimeout(id)
  }, [category, km, min, pickup, dropoff])

  const factors = result?.factors || result?.multipliers || null
  const tolls = result?.tolls || result?.toll_advisory || []

  return (
    <Card className="mx-auto grid max-w-5xl gap-8 p-6 sm:p-8 lg:grid-cols-[1fr_1.15fr]">
      <div className="space-y-4">
        <div>
          <Badge tone="moss">7-Factor BD-DPM</Badge>
          <h2 className="mt-2 text-2xl font-extrabold tracking-tight">Dynamic Fare Estimator</h2>
          <p className="mt-1 text-sm text-moss-700">Preview the fair fare, allowed bid band, and Bangladesh highway factors before posting.</p>
        </div>
        <div className="grid gap-3 sm:grid-cols-2">
          <PlaceField label="From" value={pickup} onChange={setPickup} />
          <PlaceField label="To" value={dropoff} onChange={setDropoff} pinColor="bg-moss-950" />
        </div>
        <Field label="Vehicle">
          <Select value={category} onChange={(e) => setCategory(e.target.value)}>
            {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label} ({c.examples})</option>)}
          </Select>
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="Distance (km)">
            <Input type="number" min="1" max="3000" step="1" value={km} onChange={(e) => setKm(e.target.value)} />
          </Field>
          <Field label="Traffic time (min)" hint="Optional">
            <Input type="number" min="0" step="1" value={min} onChange={(e) => setMin(e.target.value)} placeholder="Normal flow" />
          </Field>
        </div>
      </div>

      <div className="rounded-2xl bg-moss-50 p-6">
        {error && <Alert>{error}</Alert>}
        {!result && !error && <p className="text-sm text-moss-600">Select a route or enter distance to calculate the dynamic fare.</p>}
        {result && (
          <>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <p className="text-xs font-bold uppercase tracking-wider text-moss-600">Suggested Whole-Vehicle Fare</p>
              {result.multiplier && Number(result.multiplier) !== 1 && (
                <Badge tone={Number(result.multiplier) > 1.3 ? 'sand' : 'moss'}>
                  {Number(result.multiplier).toFixed(2)}× BD-DPM
                </Badge>
              )}
            </div>
            <p className="mt-1 text-5xl font-extrabold tracking-tight text-moss-950 tabular-nums">{money(result.total)}</p>
            <p className="mt-2 text-sm text-moss-700 tabular-nums">
              Allowed bid range: <strong>{money(result.bid_min)}</strong> – <strong>{money(result.bid_max)}</strong>
            </p>

            {Array.isArray(tolls) && tolls.length > 0 && (
              <div className="mt-4 rounded-xl border border-sand-300 bg-sand-100/80 px-3.5 py-2.5 text-xs text-sand-700">
                <p className="font-bold">Bridge / Expressway Toll Advisory (paid separately):</p>
                <p className="mt-0.5">{tolls.map((t) => (typeof t === 'string' ? t : `${t.name} (~${money(t.fee || t.amount || 0)})`)).join(' · ')}</p>
              </div>
            )}

            <dl className="mt-5 divide-y divide-moss-200 text-sm">
              {[
                ['Rate per km', `${money(result.per_km)} / km`],
                ['Distance charge', money(result.distance_charge)],
                ['Normal travel time', `${Math.round(result.free_flow_min)} min`],
                ['Delay charge', `${result.delay_min} min → ${money(result.time_charge)}`],
                ...(factors ? Object.entries(factors).map(([k, v]) => [k.replace(/_/g, ' '), typeof v === 'number' ? `${v.toFixed(2)}×` : String(v)]) : []),
              ].map(([k, v]) => (
                <div key={k} className="flex justify-between gap-4 py-2">
                  <dt className="capitalize text-moss-700">{k}</dt>
                  <dd className="font-semibold text-moss-950 tabular-nums">{v}</dd>
                </div>
              ))}
            </dl>
            <p className="mt-4 text-xs text-moss-600">
              Surge is strictly capped at 1.75× normally (2.25× during Eid Peak Demand). In Shared Pool, this fare splits across co-riders on common stretches.
            </p>
          </>
        )}
      </div>
    </Card>
  )
}

export default function Services() {
  useTitle('Services')
  return (
    <>
      <PageHeader eyebrow="Services" title="Everything you need for the long road">
        HiWayS connects passengers and verified drivers on Bangladesh intercity routes with transparent 7-factor pricing and Win-Win fare splitting.
      </PageHeader>
      <section className="mx-auto grid max-w-7xl gap-4 px-5 sm:grid-cols-2 lg:grid-cols-3">
        {services.map(([title, text]) => (
          <Card key={title} className="p-6">
            <h3 className="text-lg font-bold">{title}</h3>
            <p className="mt-2 text-sm leading-relaxed text-moss-700">{text}</p>
          </Card>
        ))}
      </section>
      <section className="mx-auto mt-16 max-w-7xl px-5"><FareEstimator /></section>
      <div className="mt-14 pb-6 text-center">
        <Button to="/signup">Create your account</Button>
      </div>
    </>
  )
}
