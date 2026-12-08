import { useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import PlaceField from '../../components/PlaceField'
import { Alert, Badge, Button, Card, Field, Input, Select, Spinner, StatusBadge, money } from '../../components/ui'
import { placeByName } from '../../data/places'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useCategories, { seatsText } from '../../lib/useCategories'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const placeLabel = (v, fallback) => (typeof v === 'string' ? v : (v?.name || fallback))

export default function RiderRentals() {
  useTitle('Rent-a-Car Bookings')
  const [params] = useSearchParams()
  const { categories } = useCategories()
  const { tick, toast, refresh } = useRealtime()
  const { data: rentals, loading, error: loadErr } = useFetch('/api/rentals/mine', tick)

  const defaultPickup = placeByName(params.get('pickup') || 'Dhaka') || { name: 'Dhaka', lat: 23.8103, lng: 90.4125 }
  const defaultDest = placeByName(params.get('destination') || 'Sylhet') || { name: 'Sylhet', lat: 24.8949, lng: 91.8687 }

  const [pickup, setPickup] = useState(defaultPickup)
  const [dropoff, setDropoff] = useState(defaultDest)
  const [form, setForm] = useState({
    category: params.get('category') || 'sedan',
    start_date: new Date(Date.now() + 86400000).toISOString().slice(0, 10),
    days: params.get('days') || '2',
    payment_method: 'cash',
    notes: '',
  })
  const [state, setState] = useState({ busy: false, error: '' })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const cat = categories?.find((c) => c.key === form.category)
  const numDays = Math.max(1, Math.min(30, parseInt(form.days, 10) || 1))
  const dailyRate = cat ? Math.round((cat.rent_min + cat.rent_max) / 2) : 0
  const quotedFare = dailyRate * numDays

  const submit = async (e) => {
    e.preventDefault()
    if (!pickup || !dropoff) {
      setState({ busy: false, error: 'Select both pickup and destination locations.' })
      return
    }
    setState({ busy: true, error: '' })
    try {
      await api('/api/rentals', {
        method: 'POST',
        body: {
          category: form.category,
          pickup_name: pickup.name,
          pickup_lat: Number(pickup.lat),
          pickup_lng: Number(pickup.lng),
          dest_name: dropoff.name,
          dest_lat: Number(dropoff.lat),
          dest_lng: Number(dropoff.lng),
          start_date: `${form.start_date}T09:00:00Z`,
          days: numDays,
          payment_method: form.payment_method,
          notes: form.notes.trim() || null,
        },
      })
      toast('Rent-a-Car booking created! Verified drivers can now claim it.', 'ok')
      setForm((f) => ({ ...f, notes: '' }))
      setState({ busy: false, error: '' })
      refresh()
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  const cancelRental = async (id) => {
    if (!window.confirm('Cancel this rental booking?')) return
    try {
      await api(`/api/rentals/${id}/status`, { method: 'POST', body: { status: 'cancelled' } })
      toast('Rental cancelled', 'warn')
      refresh()
    } catch (e) {
      toast(e.message, 'error')
    }
  }

  const list = Array.isArray(rentals) ? rentals : (rentals?.items || [])

  return (
    <div className="mx-auto max-w-6xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">HiWayS Rent-a-Car</h1>
        <p className="text-sm text-moss-600">Fixed-quote daily & multi-day vehicle charter with verified drivers.</p>
      </div>

      <div className="grid gap-6 lg:grid-cols-[1.1fr_0.9fr]">
        <Card className="p-5 sm:p-6">
          <h2 className="text-lg font-extrabold">Create Fixed-Quote Rental</h2>
          <form onSubmit={submit} className="mt-4 space-y-4">
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Vehicle class">
                <Select value={form.category} onChange={set('category')}>
                  {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label} ({seatsText(c)} seats)</option>)}
                </Select>
              </Field>
              <Field label="Days">
                <Input type="number" min="1" max="30" required value={form.days} onChange={set('days')} />
              </Field>
            </div>
            <div className="grid gap-4 sm:grid-cols-2">
              <PlaceField label="Pickup location" value={pickup} onChange={setPickup} />
              <PlaceField label="Destination / Circuit" value={dropoff} onChange={setDropoff} pinColor="bg-moss-950" />
            </div>
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Start date"><Input required type="date" value={form.start_date} onChange={set('start_date')} /></Field>
              <Field label="Payment method">
                <Select value={form.payment_method} onChange={set('payment_method')}>
                  <option value="cash">Cash</option>
                  <option value="online">Online (bKash / SSLCommerz)</option>
                </Select>
              </Field>
            </div>
            <Field label="Itinerary / notes (optional)">
              <Input value={form.notes} onChange={set('notes')} placeholder="Pickup time, luggage, stops" />
            </Field>

            <div className="rounded-2xl bg-moss-50 p-4 text-xs text-moss-700 space-y-1">
              <div className="flex items-center justify-between text-sm">
                <span className="font-semibold text-moss-900">Fixed Body Rent Quote ({numDays} day{numDays > 1 ? 's' : ''})</span>
                <span className="text-xl font-extrabold text-moss-950 tabular-nums">{money(quotedFare)}</span>
              </div>
              <p>• Daily allowance: <strong>10 hours / 200 km</strong> per day.</p>
              <p>• Extra km: <strong>1.25× fuel rate</strong> · Overtime: <strong>৳200–৳400/hr</strong> · Night halt: <strong>৳500–৳700/night</strong>.</p>
            </div>

            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy || !pickup || !dropoff} className="w-full py-2.5">
              {state.busy ? 'Booking...' : 'Confirm Fixed-Quote Rental'}
            </Button>
          </form>
        </Card>

        <div className="space-y-4">
          <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">My Rental Bookings ({list.length})</h2>
          {loading && !rentals && <Spinner />}
          {loadErr && <Alert>{loadErr}</Alert>}
          {!loading && list.length === 0 && (
            <Card className="p-6 text-center text-sm text-moss-600">
              No rental bookings yet. Create a fixed-quote booking on the left.
            </Card>
          )}
          {list.map((r) => (
            <Card key={r.id} className="p-4">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <div className="flex items-center gap-2">
                    <StatusBadge status={r.status} />
                    <Badge tone="moss">{r.category}</Badge>
                  </div>
                  <p className="mt-1.5 font-bold text-moss-950">
                    {placeLabel(r.pickup, r.pickup_location || 'Pickup')} → {placeLabel(r.dropoff, r.dropoff_location || 'Destination')}
                  </p>
                  <p className="text-xs text-moss-600">Start: {String(r.start_date || '').slice(0, 10)} · {r.days} day{r.days > 1 ? 's' : ''}</p>
                  {r.driver?.first_name && (
                    <p className="mt-1 text-xs font-semibold text-moss-800">Driver: {r.driver.first_name} {r.driver.phone ? `(${r.driver.phone})` : ''}</p>
                  )}
                </div>
                <div className="text-right">
                  <p className="text-lg font-extrabold tabular-nums">{money(r.quoted_fare || 0)}</p>
                  {['pending', 'open'].includes(r.status) && (
                    <button type="button" onClick={() => cancelRental(r.id)} className="mt-1 text-xs font-semibold text-clay-500 hover:underline">
                      Cancel
                    </button>
                  )}
                </div>
              </div>
            </Card>
          ))}
        </div>
      </div>
    </div>
  )
}
