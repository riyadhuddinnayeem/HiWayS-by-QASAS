import { useState } from 'react'
import { GivenRating } from '../../components/Stars'
import RatingPrompts from '../../components/RatingPrompts'
import { Alert, Badge, Button, Card, Field, Input, Select, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { nearestPlaceName } from '../../lib/geo'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

function ReceiptModal({ booking, onClose }) {
  const d = booking.fare_detail || {}
  const soloAgreed = d.agreed_fare ?? booking.agreed_fare ?? 0
  const finalFare = booking.final_fare ?? soloAgreed
  const savings = Math.max(0, soloAgreed - finalFare)

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-moss-950/50 p-4" role="dialog" aria-modal="true" aria-label="Digital Fare Receipt">
      <div className="card-shadow w-full max-w-lg rounded-2xl bg-white p-6">
        <div className="flex items-start justify-between border-b border-moss-100 pb-4">
          <div>
            <p className="text-xs font-bold uppercase tracking-widest text-moss-600">HiWayS Digital Receipt</p>
            <h2 className="mt-1 text-xl font-extrabold text-moss-950">Booking #{booking.id}</h2>
          </div>
          <button type="button" onClick={onClose} className="rounded-full p-1 text-moss-500 hover:bg-moss-100">✕</button>
        </div>

        <dl className="mt-4 space-y-2 text-sm">
          <div className="flex justify-between"><dt className="text-moss-600">Route</dt><dd className="font-semibold text-right">{nearestPlaceName(booking.pickup)} → {nearestPlaceName(booking.dropoff)}</dd></div>
          <div className="flex justify-between"><dt className="text-moss-600">Driver</dt><dd className="font-semibold">{booking.driver?.first_name || 'Verified Driver'}</dd></div>
          <div className="flex justify-between"><dt className="text-moss-600">Payment</dt><dd className="font-semibold uppercase">{booking.payment_method || 'CASH'} ({booking.payment_status || 'paid'})</dd></div>
          <div className="my-2 border-t border-moss-100 pt-2 flex justify-between">
            <dt className="text-moss-600">Solo Agreed Fare (Cap)</dt>
            <dd className="font-semibold tabular-nums">{money(soloAgreed)}</dd>
          </div>
          {savings > 0 && (
            <div className="flex justify-between text-emerald-700">
              <dt className="font-semibold">Win-Win Shared Pool Savings</dt>
              <dd className="font-bold tabular-nums">-{money(savings)}</dd>
            </div>
          )}
          {booking.rider_wallet_credit > 0 && (
            <div className="flex justify-between text-emerald-700">
              <dt className="font-semibold">Credited to HiWayS Wallet</dt>
              <dd className="font-bold tabular-nums">+{money(booking.rider_wallet_credit)}</dd>
            </div>
          )}
          {d.overshoot && (
            <div className="flex justify-between text-sand-700">
              <dt>Overshoot ({d.overshoot.extra_km} km)</dt>
              <dd className="font-semibold tabular-nums">+{money(d.overshoot.total)}</dd>
            </div>
          )}
          <div className="flex justify-between border-t border-moss-200 pt-2 text-base">
            <dt className="font-extrabold text-moss-950">Final Fare Paid</dt>
            <dd className="font-extrabold text-moss-950 tabular-nums">{money(finalFare)}</dd>
          </div>
        </dl>

        <div className="mt-6 flex justify-end gap-2 print:hidden">
          <Button variant="outline" className="px-4 py-2 text-xs" onClick={() => window.print()}>Print / Save PDF</Button>
          <Button className="px-4 py-2 text-xs" onClick={onClose}>Done</Button>
        </div>
      </div>
    </div>
  )
}

function DisputeModal({ booking, onClose, onSubmitted }) {
  const [category, setCategory] = useState('fare')
  const [description, setDescription] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  const submit = async (e) => {
    e.preventDefault()
    setBusy(true); setError('')
    try {
      await api('/api/disputes', {
        method: 'POST',
        body: { booking_id: booking.id, category, description: description.trim() },
      })
      onSubmitted()
      onClose()
    } catch (err) {
      setError(err.message)
      setBusy(false)
    }
  }

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-moss-950/50 p-4" role="dialog" aria-modal="true" aria-label="Report Trip Issue">
      <div className="card-shadow w-full max-w-md rounded-2xl bg-white p-6">
        <h2 className="text-lg font-extrabold text-moss-950">Report an Issue (Booking #{booking.id})</h2>
        <form onSubmit={submit} className="mt-4 space-y-4">
          <Field label="Issue category">
            <Select value={category} onChange={(e) => setCategory(e.target.value)}>
              <option value="fare">Fare / Overcharge dispute</option>
              <option value="safety">Safety / Driving conduct</option>
              <option value="lost_item">Lost item</option>
              <option value="cancellation">Unfair cancellation</option>
              <option value="other">Other</option>
            </Select>
          </Field>
          <Field label="Describe what happened">
            <textarea
              required
              minLength={10}
              rows={4}
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder="Provide details so HiWayS Support can resolve this quickly..."
              className="w-full rounded-xl border border-moss-200 bg-white p-3 text-sm focus:border-moss-600 focus:outline-none"
            />
          </Field>
          <Alert>{error}</Alert>
          <div className="flex justify-end gap-2">
            <Button type="button" variant="outline" onClick={onClose}>Cancel</Button>
            <Button type="submit" disabled={busy}>{busy ? 'Submitting...' : 'Submit Report'}</Button>
          </div>
        </form>
      </div>
    </div>
  )
}

export default function RiderHistory() {
  useTitle('Trip History')
  const { tick, toast, refresh } = useRealtime()
  const { data: bookings, loading, error } = useFetch('/api/bookings/mine', tick)
  const [filter, setFilter] = useState('all')
  const [page, setPage] = useState(1)
  const [receipt, setReceipt] = useState(null)
  const [dispute, setDispute] = useState(null)

  const pageSize = 8
  const past = (bookings || []).filter((b) => ['completed', 'cancelled'].includes(b.status))
  const filtered = filter === 'all' ? past : past.filter((b) => b.status === filter)
  const totalPages = Math.max(1, Math.ceil(filtered.length / pageSize))
  const visible = filtered.slice((page - 1) * pageSize, page * pageSize)

  return (
    <div className="mx-auto max-w-5xl space-y-6 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Trip History & Receipts</h1>
          <p className="text-sm text-moss-600">Review completed trips, Win-Win fare savings, printable receipts, and submit ratings.</p>
        </div>
        <div className="flex gap-1.5 rounded-xl bg-moss-100 p-1">
          {[['all', 'All'], ['completed', 'Completed'], ['cancelled', 'Cancelled']].map(([k, l]) => (
            <button
              key={k}
              type="button"
              onClick={() => { setFilter(k); setPage(1) }}
              className={`rounded-lg px-3 py-1.5 text-xs font-bold transition-colors ${filter === k ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700'}`}
            >
              {l}
            </button>
          ))}
        </div>
      </div>

      <RatingPrompts refreshKey={tick} onRated={refresh} />

      {loading && !bookings && <Spinner />}
      {error && <Alert>{error}</Alert>}

      {!loading && visible.length === 0 && (
        <Card className="p-8 text-center text-sm text-moss-600">
          No past trips match this filter yet.
        </Card>
      )}

      <div className="space-y-3">
        {visible.map((b) => {
          const solo = b.agreed_fare || 0
          const paid = b.final_fare ?? solo
          const saved = Math.max(0, solo - paid)
          return (
            <Card key={b.id} className="p-5">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <div className="flex flex-wrap items-center gap-2">
                    <StatusBadge status={b.status} />
                    {saved > 0 && <Badge tone="moss">Saved {money(saved)} via Shared Pool</Badge>}
                    {b.my_rating && <GivenRating stars={b.my_rating} />}
                  </div>
                  <h2 className="mt-2 text-lg font-extrabold text-moss-950">
                    {nearestPlaceName(b.pickup)} → {nearestPlaceName(b.dropoff)}
                  </h2>
                  <p className="text-xs text-moss-600">
                    Booking #{b.id} · Driver: {b.driver?.first_name || 'Assigned'} · {b.seats} seat{b.seats > 1 ? 's' : ''}
                  </p>
                </div>
                <div className="text-right">
                  <p className="text-xl font-extrabold tabular-nums">{money(paid)}</p>
                  {saved > 0 && <p className="text-xs text-moss-500 line-through tabular-nums">{money(solo)}</p>}
                </div>
              </div>
              {b.status === 'completed' && (
                <div className="mt-4 flex flex-wrap gap-2 border-t border-moss-100 pt-3">
                  <Button variant="outline" className="px-3.5 py-1.5 text-xs" onClick={() => setReceipt(b)}>
                    View Digital Receipt
                  </Button>
                  <Button variant="ghost" className="px-3.5 py-1.5 text-xs text-clay-500" onClick={() => setDispute(b)}>
                    Report Issue / Dispute
                  </Button>
                </div>
              )}
            </Card>
          )
        })}
      </div>

      {totalPages > 1 && (
        <div className="flex items-center justify-center gap-3 pt-2">
          <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={page <= 1} onClick={() => setPage((p) => p - 1)}>Previous</Button>
          <span className="text-xs font-semibold text-moss-700 tabular-nums">Page {page} of {totalPages}</span>
          <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={page >= totalPages} onClick={() => setPage((p) => p + 1)}>Next</Button>
        </div>
      )}

      {receipt && <ReceiptModal booking={receipt} onClose={() => setReceipt(null)} />}
      {dispute && <DisputeModal booking={dispute} onClose={() => setDispute(null)} onSubmitted={() => toast('Dispute submitted to HiWayS Support', 'ok')} />}
    </div>
  )
}
