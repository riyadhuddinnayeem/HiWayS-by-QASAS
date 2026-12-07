import { useState } from 'react'
import { Alert, Badge, Button, Card } from './ui'
import { StarInput } from './Stars'
import { api } from '../lib/api'
import { useRealtime } from '../lib/RealtimeContext'
import useFetch from '../lib/useFetch'

const MAX = 500

function RateForm({ item }) {
  const { toast, refresh } = useRealtime()
  const [stars, setStars] = useState(0)
  const [comment, setComment] = useState('')
  const [state, setState] = useState({ busy: false, error: '' })
  const name = item.person.first_name || (item.rate === 'driver' ? 'your driver' : 'the passenger')
  const left = Math.max(0, Math.round((new Date(item.deadline).getTime() - Date.now()) / 86400000))

  const submit = async (e) => {
    e.preventDefault()
    if (!stars) return
    setState({ busy: true, error: '' })
    try {
      await api(`/api/bookings/${item.booking_id}/rating`, { method: 'POST', body: { stars, comment: comment.trim() || null } })
      toast('Thank you. Your rating was saved.', 'ok')
      refresh()
    } catch (err) {
      setState({ busy: false, error: err.message })
      if (err.status === 409) refresh() // already rated or the period is over: the list will drop it
    }
  }

  return (
    <Card className="border-sand-300 p-5">
      <form onSubmit={submit} id={`rate-${item.booking_id}`} aria-label={`Rate ${name}`}>
        <div className="flex flex-wrap items-start justify-between gap-2">
          <div>
            <p className="text-base font-extrabold tracking-tight">{item.rate === 'driver' ? `How was your ride with ${name}?` : `How was ${name} as a passenger?`}</p>
            <p className="text-sm text-moss-700">{item.pickup_name || 'Pickup'} to {item.drop_name || 'Drop-off'}</p>
          </div>
          <Badge tone="sand">{left <= 1 ? 'Last day to rate' : `${left} days left to rate`}</Badge>
        </div>
        <div className="mt-3"><StarInput value={stars} onChange={setStars} disabled={state.busy} label={`Rating for ${name}`} /></div>
        <label className="mt-3 block">
          <span className="mb-1 block text-xs font-semibold text-moss-700">A short comment (optional, only {name} will see it)</span>
          <textarea
            value={comment}
            onChange={(e) => setComment(e.target.value.slice(0, MAX))}
            rows={2}
            maxLength={MAX}
            disabled={state.busy}
            className="w-full rounded-xl border border-moss-200 bg-white px-3.5 py-2.5 text-sm text-moss-950 placeholder:text-moss-400 focus:border-moss-600 focus:outline-none focus:ring-2 focus:ring-moss-300/60"
            placeholder={item.rate === 'driver' ? 'For example: on time, careful driving, clean car' : 'For example: ready on time, polite'}
          />
          <span className="block text-right text-xs text-moss-500">{comment.length}/{MAX}</span>
        </label>
        {state.error && <div className="mt-2"><Alert>{state.error}</Alert></div>}
        <div className="mt-3 flex items-center justify-between gap-3">
          <p className="text-xs text-moss-600">A rating cannot be changed afterwards.</p>
          <Button type="submit" className="px-5 py-2" disabled={!stars || state.busy}>{state.busy ? 'Saving...' : 'Send rating'}</Button>
        </div>
      </form>
    </Card>
  )
}

/** Finished trips that this person has not rated yet (as a rider and as a driver). Shows nothing when there are none. */
export default function RatingPrompts() {
  const { tick } = useRealtime()
  const { data } = useFetch('/api/ratings/pending', tick)
  if (!data?.length) return null
  return (
    <section aria-label="Rate your recent trips" className="mb-8 space-y-3">
      <h2 className="text-xl font-extrabold tracking-tight">Rate your recent {data.length > 1 ? 'trips' : 'trip'}</h2>
      <div className="grid gap-3 lg:grid-cols-2">
        {data.map((item) => <RateForm key={item.booking_id} item={item} />)}
      </div>
    </section>
  )
}
