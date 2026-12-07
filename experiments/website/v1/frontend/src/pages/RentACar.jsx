import { useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Alert, Badge, Button, Card, Field, Input, PageHeader, Select, Spinner, money } from '../components/ui'
import { useAuth } from '../lib/AuthContext'
import useCategories, { seatsText } from '../lib/useCategories'
import useTitle from '../lib/useTitle'

export default function RentACar() {
  useTitle('Rent a car')
  const { user } = useAuth()
  const navigate = useNavigate()
  const { categories, error } = useCategories()
  const [category, setCategory] = useState('sedan')
  const [days, setDays] = useState('2')
  const [pickupCity, setPickupCity] = useState('Dhaka')
  const [destCity, setDestCity] = useState('Sylhet')

  const selected = categories?.find((c) => c.key === category)
  const numDays = Math.max(1, Math.min(30, parseInt(days, 10) || 1))
  const dailyMid = selected ? Math.round((selected.rent_min + selected.rent_max) / 2) : 0
  const estTotal = dailyMid * numDays

  const startBooking = (e) => {
    e.preventDefault()
    const params = new URLSearchParams({ category, days: String(numDays), pickup: pickupCity, destination: destCity })
    if (user) {
      navigate(`/rider/rent?${params.toString()}`)
    } else {
      navigate(`/login?next=${encodeURIComponent(`/rider/rent?${params.toString()}`)}`)
    }
  }

  return (
    <>
      <PageHeader eyebrow="HiWayS Rent-a-Car" title="Fixed-quote intercity & daily rentals">
        Book any of six vehicle classes with a verified driver. Transparent daily allowance, no hidden surprises.
      </PageHeader>

      <section className="mx-auto max-w-6xl px-5">
        {!categories && !error && <Spinner />}
        {error && <Alert>{error}</Alert>}
        {categories && (
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {categories.map((c) => (
              <Card key={c.key} className={`flex flex-col justify-between p-5 ${category === c.key ? 'ring-2 ring-moss-700' : ''}`}>
                <div>
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <h3 className="text-lg font-extrabold text-moss-950">{c.label}</h3>
                      <p className="text-xs text-moss-600">{c.examples}</p>
                    </div>
                    <Badge tone="moss">{seatsText(c)} seats</Badge>
                  </div>
                  <dl className="mt-4 space-y-1.5 border-t border-moss-100 pt-3 text-sm">
                    <div className="flex justify-between">
                      <dt className="text-moss-600">Daily body rent</dt>
                      <dd className="font-bold tabular-nums">{money(c.rent_min)} – {money(c.rent_max)}</dd>
                    </div>
                    <div className="flex justify-between">
                      <dt className="text-moss-600">All-inclusive / km</dt>
                      <dd className="font-semibold tabular-nums">{money(c.fare_min)} – {money(c.fare_max)}</dd>
                    </div>
                  </dl>
                </div>
                <Button
                  type="button"
                  variant={category === c.key ? 'primary' : 'outline'}
                  className="mt-5 w-full py-2 text-xs"
                  onClick={() => setCategory(c.key)}
                >
                  {category === c.key ? 'Selected for Quote' : 'Select Vehicle'}
                </Button>
              </Card>
            ))}
          </div>
        )}
      </section>

      {/* Fixed-Quote Quick Entry & Transparent Terms */}
      <section className="mx-auto mt-14 grid max-w-6xl gap-6 px-5 pb-10 lg:grid-cols-[1.15fr_0.85fr]">
        <Card className="p-6 sm:p-8">
          <h2 className="text-2xl font-extrabold tracking-tight">Get a Fixed Quote & Book</h2>
          <p className="mt-1 text-sm text-moss-700">Lock your daily body rent quote and dispatch directly to verified HiWayS drivers.</p>
          <form onSubmit={startBooking} className="mt-5 space-y-4">
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Vehicle class">
                <Select value={category} onChange={(e) => setCategory(e.target.value)}>
                  {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label}</option>)}
                </Select>
              </Field>
              <Field label="Number of days">
                <Input type="number" min="1" max="30" value={days} onChange={(e) => setDays(e.target.value)} />
              </Field>
            </div>
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Pickup city / area">
                <Input required value={pickupCity} onChange={(e) => setPickupCity(e.target.value)} placeholder="e.g., Dhaka (Uttara)" />
              </Field>
              <Field label="Destination / circuit">
                <Input required value={destCity} onChange={(e) => setDestCity(e.target.value)} placeholder="e.g., Sylhet & Sreemangal" />
              </Field>
            </div>
            {selected && (
              <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl bg-moss-50 px-4 py-3.5">
                <div>
                  <p className="text-xs font-bold uppercase tracking-wider text-moss-600">Estimated Body Rent ({numDays}d)</p>
                  <p className="text-2xl font-extrabold text-moss-950 tabular-nums">{money(estTotal)}</p>
                </div>
                <p className="text-xs text-moss-600">Exact quote confirmed on next step</p>
              </div>
            )}
            <Button type="submit" className="w-full py-3">
              {user ? 'Continue to Rental Booking' : 'Sign in to Book Rental'}
            </Button>
          </form>
        </Card>

        <Card className="bg-moss-900 p-6 text-white sm:p-8">
          <p className="text-xs font-bold uppercase tracking-widest text-moss-300">Standard Bangladesh Charter Terms</p>
          <h3 className="mt-2 text-xl font-extrabold">Clear Allowance & No Hidden Fees</h3>
          <dl className="mt-5 space-y-4 text-sm">
            <div className="border-b border-moss-800 pb-3">
              <dt className="font-bold text-sand-300">Daily Allowance</dt>
              <dd className="mt-1 text-moss-200">10 hours duty & up to 200 km/day included in the base daily quote.</dd>
            </div>
            <div className="border-b border-moss-800 pb-3">
              <dt className="font-bold text-sand-300">Extra Distance & Overtime</dt>
              <dd className="mt-1 text-moss-200">Extra km billed at 1.25× fuel rate. Duty beyond 10h: ৳200 – ৳400/hr depending on vehicle class.</dd>
            </div>
            <div className="border-b border-moss-800 pb-3">
              <dt className="font-bold text-sand-300">Night Halt & Tolls</dt>
              <dd className="mt-1 text-moss-200">Driver night halt outside home city: ৳500 – ৳700/night. Bridge tolls & parking paid at actuals.</dd>
            </div>
            <div>
              <dt className="font-bold text-sand-300">Verified Drivers Only</dt>
              <dd className="mt-1 text-moss-200">Every rental is fulfilled by a NID & BRTA licence verified driver with live GPS tracking.</dd>
            </div>
          </dl>
          <div className="mt-6">
            <Link to="/services" className="text-xs font-bold text-moss-300 underline hover:text-white">
              Compare with Shared Pool & Full-Car Private →
            </Link>
          </div>
        </Card>
      </section>
    </>
  )
}
