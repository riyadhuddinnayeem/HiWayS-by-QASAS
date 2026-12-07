import { useState } from 'react'
import PlaceField from '../../components/PlaceField'
import { Alert, Badge, Button, Card, Field, Input, Spinner } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function RiderSavedPlaces() {
  useTitle('Saved Places')
  const { toast } = useRealtime()
  const [rk, setRk] = useState(0)
  const { data, loading, error } = useFetch('/api/places/saved', rk)

  const [label, setLabel] = useState('Home')
  const [place, setPlace] = useState(null)
  const [busy, setBusy] = useState(false)
  const [formErr, setFormErr] = useState('')

  const list = Array.isArray(data) ? data : (data?.items || [])

  const addPlace = async (e) => {
    e.preventDefault()
    if (!place) { setFormErr('Select a place first.'); return }
    setBusy(true); setFormErr('')
    try {
      await api('/api/places/saved', {
        method: 'POST',
        body: { label: label.trim() || 'Saved', name: place.name, lat: place.lat, lng: place.lng },
      })
      toast('Saved place added!', 'ok')
      setPlace(null)
      setRk((k) => k + 1)
    } catch (err) {
      setFormErr(err.message)
    } finally {
      setBusy(false)
    }
  }

  const remove = async (id) => {
    try {
      await api(`/api/places/saved/${id}`, { method: 'DELETE' })
      toast('Saved place removed', 'info')
      setRk((k) => k + 1)
    } catch (err) {
      toast(err.message, 'error')
    }
  }

  return (
    <div className="mx-auto max-w-4xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Saved Places</h1>
        <p className="text-sm text-moss-600">Save your Home, Work, or frequent highway pickup hubs for one-tap booking.</p>
      </div>

      <Card className="p-5 sm:p-6">
        <h2 className="text-base font-extrabold">Add a Saved Place</h2>
        <form onSubmit={addPlace} className="mt-4 space-y-4">
          <div className="grid gap-4 sm:grid-cols-[12rem_1fr]">
            <Field label="Label">
              <Input required value={label} onChange={(e) => setLabel(e.target.value)} placeholder="Home, Work, Village..." />
            </Field>
            <PlaceField label="Location" value={place} onChange={setPlace} />
          </div>
          <div className="flex flex-wrap gap-1.5">
            {['Home', 'Work', 'Dhaka Hub', 'Home Town'].map((preset) => (
              <button key={preset} type="button" onClick={() => setLabel(preset)} className="rounded-full bg-moss-100 px-3 py-1 text-xs font-semibold text-moss-800 hover:bg-moss-200">
                {preset}
              </button>
            ))}
          </div>
          <Alert>{formErr}</Alert>
          <Button type="submit" disabled={busy || !place}>{busy ? 'Saving...' : 'Save Place'}</Button>
        </form>
      </Card>

      {loading && !data && <Spinner />}
      {error && <Alert>{error}</Alert>}

      <div className="grid gap-3 sm:grid-cols-2">
        {list.map((p) => (
          <Card key={p.id} className="flex items-start justify-between gap-3 p-4">
            <div>
              <Badge tone="moss">{p.label}</Badge>
              <p className="mt-1.5 font-bold text-moss-950">{p.name}</p>
              <p className="text-xs text-moss-500 tabular-nums">{Number(p.lat).toFixed(4)}, {Number(p.lng).toFixed(4)}</p>
            </div>
            <button type="button" onClick={() => remove(p.id)} className="text-xs font-semibold text-clay-500 hover:underline">
              Remove
            </button>
          </Card>
        ))}
        {!loading && list.length === 0 && (
          <Card className="p-6 text-center text-sm text-moss-600 sm:col-span-2">
            No saved places yet. Add your frequent intercity points above.
          </Card>
        )}
      </div>
    </div>
  )
}
