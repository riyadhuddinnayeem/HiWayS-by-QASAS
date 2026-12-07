import { useState } from 'react'
import PlaceField from '../../components/PlaceField'
import { Alert, Button, Card, Field, Select } from '../../components/ui'
import { api } from '../../lib/api'

export default function CorridorsCard({ corridors, onChanged }) {
  const [adding, setAdding] = useState(false)
  const [name, setName] = useState('')
  const [origin, setOrigin] = useState(null)
  const [destination, setDestination] = useState(null)
  const [via, setVia] = useState([])
  const [width, setWidth] = useState(15)
  const [state, setState] = useState({ busy: false, error: '' })

  const reset = () => { setAdding(false); setName(''); setOrigin(null); setDestination(null); setVia([]); setWidth(15); setState({ busy: false, error: '' }) }

  const save = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '' })
    try {
      await api('/api/drivers/me/corridors', {
        method: 'POST',
        body: { name, width_km: Number(width), origin, destination, via: via.map(({ name: nm, lat, lng }) => ({ name: nm, lat, lng })) },
      })
      reset(); onChanged()
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  const remove = async (c) => {
    if (!window.confirm(`Delete the corridor "${c.name}"?`)) return
    try { await api(`/api/drivers/me/corridors/${c.id}`, { method: 'DELETE' }); onChanged() } catch { /* shown on next load */ }
  }

  return (
    <Card className="p-5">
      <div className="flex items-start justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold">Route corridors</h2>
          <p className="mt-1 text-sm text-moss-700">Save the routes you drive. Choose one in the pool to see only requests along it.</p>
        </div>
        {!adding && <Button variant="outline" className="px-4 py-1.5 text-xs" onClick={() => setAdding(true)}>Add</Button>}
      </div>

      {corridors?.length ? (
        <ul className="mt-4 space-y-2">
          {corridors.map((c) => (
            <li key={c.id} className="flex items-center justify-between gap-3 rounded-xl bg-moss-50 px-4 py-3 text-sm">
              <div>
                <p className="font-bold">{c.name}</p>
                <p className="text-xs text-moss-600">{[c.origin.name, ...c.via.map(() => '...'), c.destination.name].filter(Boolean).join(' to ')} · within {c.width_km} km</p>
              </div>
              <button className="text-xs font-semibold text-clay-500 hover:underline" onClick={() => remove(c)}>Delete</button>
            </li>
          ))}
        </ul>
      ) : !adding && <p className="mt-4 rounded-xl bg-moss-50 px-4 py-3 text-sm text-moss-700">No corridors yet.</p>}

      {adding && (
        <form onSubmit={save} className="mt-5 space-y-4 border-t border-moss-100 pt-5">
          <Field label="Name"><input required minLength={2} value={name} onChange={(e) => setName(e.target.value)} placeholder="Dhaka to Cox's Bazar" className="w-full rounded-xl border border-moss-200 bg-white px-3.5 py-2.5 text-sm" /></Field>
          <PlaceField label="From" value={origin} onChange={setOrigin} />
          <PlaceField label="To" value={destination} onChange={setDestination} />
          <div>
            <PlaceField key={via.length} label="Places on the way (optional)" value={null} placeholder="Search a place and press Enter to add it"
              onChange={(p) => p && setVia([...via, p])} />
            <p className="mt-1 text-xs text-moss-600">Highways bend. Add the places you pass, in order, to keep the corridor on the real road.</p>
            {via.length > 0 && (
              <div className="mt-2 flex flex-wrap gap-2">
                {via.map((p, i) => (
                  <button key={`${p.name}-${i}`} type="button" onClick={() => setVia(via.filter((_, j) => j !== i))} className="rounded-full bg-moss-100 px-3 py-1 text-xs font-semibold text-moss-800 hover:bg-moss-200" aria-label={`Remove ${p.name}`}>{i + 1}. {p.name} x</button>
                ))}
              </div>
            )}
          </div>
          <Field label="How far from the route do you accept pickups?">
            <Select value={width} onChange={(e) => setWidth(e.target.value)}>{[10, 15, 25, 40].map((w) => <option key={w} value={w}>{w} km</option>)}</Select>
          </Field>
          <Alert>{state.error}</Alert>
          <div className="flex gap-2">
            <Button type="submit" disabled={state.busy || !origin || !destination}>{state.busy ? 'Saving...' : 'Save corridor'}</Button>
            <Button type="button" variant="ghost" onClick={reset}>Cancel</Button>
          </div>
        </form>
      )}
    </Card>
  )
}
