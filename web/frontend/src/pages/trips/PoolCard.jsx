import { useState } from 'react'
import { Badge, Button, Card, Input, money, timeLeft } from '../../components/ui'
import { RatingBadge } from '../../components/Stars'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import { formatWhen } from '../../lib/time'

const round5 = (n) => Math.round(n / 5) * 5

export default function PoolCard({ r, selected, onSelect, onChanged }) {
  const { toast } = useRealtime()
  const [countering, setCountering] = useState(false)
  const [amount, setAmount] = useState(String(round5(Math.max(r.suggested_fare, r.offered_fare + 50))))
  const [busy, setBusy] = useState('')
  const [error, setError] = useState('')

  const run = async (what, fn, ok) => {
    setBusy(what); setError('')
    try { await fn(); if (ok) toast(ok, 'ok'); setCountering(false); onChanged() } catch (e) { setError(e.message) } finally { setBusy('') }
  }
  const accept = () => run('accept', () => api(`/api/requests/${r.id}/accept`, { method: 'POST' }), 'Booking confirmed. Pick the passenger up from your ride panel.')
  const counter = () => run('counter', () => api(`/api/requests/${r.id}/bids`, { method: 'POST', body: { amount: Number(amount) } }), 'Counter-bid sent. The passenger will decide.')
  const withdraw = () => run('withdraw', () => api(`/api/bids/${r.my_bid.id}/withdraw`, { method: 'POST' }))

  const others = r.bids_count - (r.my_bid ? 1 : 0)
  const vsFair = r.offered_fare - r.suggested_fare
  const fairNote = vsFair === 0 ? 'at the fair fare' : `${money(Math.abs(vsFair))} ${vsFair > 0 ? 'above' : 'below'} the fair fare`
  const valid = Number(amount) > 0 && Number(amount) % 5 === 0 && Number(amount) !== r.offered_fare

  return (
    <Card className={`p-5 transition-shadow ${selected ? 'ring-2 ring-moss-600' : ''}`}>
      <button className="block w-full text-left" onClick={() => onSelect(r.id)} aria-label="Show on map">
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-lg font-extrabold tracking-tight">{r.pickup.name || 'Pickup'} to {r.dropoff.name || 'Drop-off'}</p>
            <p className="text-sm text-moss-700">
              {r.distance_km} km · {r.seats} passenger{r.seats > 1 ? 's' : ''} · {r.passenger.first_name} <RatingBadge rating={r.passenger.rating} />
              {r.distance_to_pickup_km !== undefined && ` · ${r.distance_to_pickup_km} km from you`}
            </p>
            <p className="mt-1"><Badge tone={r.pickup_time ? 'dark' : 'moss'}>Pickup: {formatWhen(r.pickup_time)}</Badge></p>
            <p className="mt-1 text-xs text-moss-600">{r.pickup_time ? 'Open until just after pickup' : timeLeft(r.expires_at)}{others > 0 && ` · ${others} other bid${others > 1 ? 's' : ''}`}</p>
          </div>
          <div className="text-right">
            <p className="text-2xl font-extrabold tracking-tight">{money(r.offered_fare)}</p>
            <p className="text-xs text-moss-600">{fairNote}</p>
          </div>
        </div>
      </button>

      {r.my_bid && (
        <div className="mt-4 flex flex-wrap items-center justify-between gap-2 rounded-xl bg-sand-100 px-4 py-2.5 text-sm">
          <span className="font-semibold text-sand-700">Your counter: {money(r.my_bid.amount)} <Badge tone="sand">waiting for the passenger</Badge></span>
          <button className="text-xs font-semibold text-clay-500 hover:underline" disabled={!!busy} onClick={withdraw}>Withdraw</button>
        </div>
      )}

      {countering ? (
        <div className="mt-4 flex flex-wrap items-center gap-2">
          <Input type="number" step="5" min="5" value={amount} onChange={(e) => setAmount(e.target.value)} className="max-w-36 text-center font-bold" aria-label="Counter amount" />
          <Button className="px-4 py-2" disabled={!!busy || !valid} onClick={counter}>{busy === 'counter' ? '...' : 'Send counter'}</Button>
          <Button variant="ghost" className="px-3 py-2" onClick={() => setCountering(false)}>Cancel</Button>
        </div>
      ) : (
        <div className="mt-4 flex flex-wrap gap-2">
          <Button className="px-5 py-2" disabled={!!busy} onClick={accept}>{busy === 'accept' ? 'Confirming...' : `Accept ${money(r.offered_fare)}`}</Button>
          <Button variant="outline" className="px-5 py-2" disabled={!!busy} onClick={() => setCountering(true)}>{r.my_bid ? 'New counter' : 'Counter'}</Button>
        </div>
      )}
      {error && <p className="mt-3 text-xs font-medium text-clay-500">{error}</p>}
    </Card>
  )
}
