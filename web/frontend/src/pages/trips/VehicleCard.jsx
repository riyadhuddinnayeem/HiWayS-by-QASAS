import { useState } from 'react'
import { Alert, Button, Card, Field, Input, Select } from '../../components/ui'
import { api } from '../../lib/api'
import useCategories, { seatsText } from '../../lib/useCategories'

export default function VehicleCard({ vehicle, onSaved, first = false }) {
  const { categories } = useCategories()
  const [editing, setEditing] = useState(first || !vehicle)
  const [form, setForm] = useState({ category: vehicle?.category || 'sedan', plate: vehicle?.plate || '', model: vehicle?.model || '', seats: vehicle?.seats || '' })
  const [state, setState] = useState({ busy: false, error: '' })
  const card = categories?.find((c) => c.key === form.category)
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const save = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '' })
    try {
      await api('/api/drivers/me/vehicle', { method: 'PUT', body: { category: form.category, plate: form.plate, model: form.model || null, seats: form.seats ? Number(form.seats) : null } })
      setState({ busy: false, error: '' })
      setEditing(false)
      onSaved()
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  if (!editing && vehicle) {
    const c = categories?.find((x) => x.key === vehicle.category)
    return (
      <Card className="p-5">
        <div className="flex items-start justify-between gap-3">
          <div>
            <h2 className="text-lg font-bold">Your vehicle</h2>
            <p className="mt-1 text-xl font-extrabold tracking-tight">{vehicle.model || c?.label || vehicle.category}</p>
            <p className="text-sm text-moss-700">{c?.label} · {vehicle.plate} · {vehicle.seats} passenger seats</p>
          </div>
          <Button variant="outline" className="px-4 py-1.5 text-xs" onClick={() => setEditing(true)}>Edit</Button>
        </div>
        <p className="mt-3 text-xs text-moss-600">You only see and bid on requests for this vehicle category.</p>
      </Card>
    )
  }

  return (
    <Card className="p-5 sm:p-6">
      <h2 className="text-xl font-extrabold tracking-tight">{first ? 'Register your vehicle to start bidding' : 'Edit your vehicle'}</h2>
      {first && <p className="mt-1 text-sm text-moss-700">Passengers book a vehicle class, so we show you requests that fit your vehicle.</p>}
      <form onSubmit={save} className="mt-5 space-y-4">
        <Field label="Vehicle class">
          <Select value={form.category} onChange={(e) => setForm((f) => ({ ...f, category: e.target.value, seats: '' }))}>
            {(categories || []).map((c) => <option key={c.key} value={c.key}>{c.label} ({c.examples})</option>)}
          </Select>
        </Field>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Number plate"><Input required minLength={3} value={form.plate} onChange={set('plate')} placeholder="DHAKA METRO GA 11-1234" /></Field>
          <Field label="Model (optional)"><Input value={form.model} onChange={set('model')} placeholder="Toyota Axio" /></Field>
        </div>
        <Field label="Passenger seats" hint={card ? `${card.label}: ${seatsText(card)} seats. Leave empty for ${card.seats_max}.` : ''}>
          <Input type="number" min={card?.seats_min || 1} max={card?.seats_max || 60} value={form.seats} onChange={set('seats')} />
        </Field>
        <Alert>{state.error}</Alert>
        <div className="flex gap-2">
          <Button type="submit" disabled={state.busy}>{state.busy ? 'Saving...' : 'Save vehicle'}</Button>
          {!first && <Button type="button" variant="ghost" onClick={() => setEditing(false)}>Cancel</Button>}
        </div>
      </form>
    </Card>
  )
}
