import { useState } from 'react'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const placeLabel = (v, fallback) => (typeof v === 'string' ? v : (v?.name || fallback))

export default function DriverRentals() {
  useTitle('Driver Rentals')
  const { tick, toast, refresh } = useRealtime()
  const { data: openData, loading, error } = useFetch('/api/rentals/open', tick)
  const { data: mineData } = useFetch('/api/rentals/mine', tick)
  const [busyId, setBusyId] = useState(null)

  const openList = Array.isArray(openData) ? openData : (openData?.items || [])
  const myList = Array.isArray(mineData) ? mineData : (mineData?.items || [])

  const claim = async (id) => {
    setBusyId(id)
    try {
      await api(`/api/rentals/${id}/claim`, { method: 'POST' })
      toast('Rental claimed! Contact the customer to finalize pickup time.', 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  return (
    <div className="mx-auto max-w-5xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Rent-a-Car Opportunities</h1>
        <p className="text-sm text-moss-600">Claim fixed-quote daily & multi-day charter bookings matching your vehicle class.</p>
      </div>

      {loading && !openData && <Spinner />}
      {error && <Alert>{error}</Alert>}

      <section className="space-y-3">
        <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">Open Rental Requests ({openList.length})</h2>
        {openList.length === 0 && !loading && (
          <Card className="p-6 text-center text-sm text-moss-600">No open Rent-a-Car bookings available right now.</Card>
        )}
        {openList.map((r) => (
          <Card key={r.id} className="flex flex-wrap items-center justify-between gap-4 p-5">
            <div>
              <div className="flex items-center gap-2">
                <Badge tone="moss">{r.category}</Badge>
                <StatusBadge status={r.status} />
              </div>
              <h3 className="mt-1.5 text-lg font-extrabold text-moss-950">
                {placeLabel(r.pickup, r.pickup_location || 'Pickup')} → {placeLabel(r.dropoff, r.dropoff_location || 'Destination')}
              </h3>
              <p className="text-xs text-moss-600">Start: {String(r.start_date || '').slice(0, 10)} · {r.days} day{r.days > 1 ? 's' : ''} {r.notes ? `· ${r.notes}` : ''}</p>
            </div>
            <div className="flex items-center gap-3">
              <div className="text-right">
                <p className="text-xl font-extrabold tabular-nums">{money(r.quoted_fare || 0)}</p>
                <p className="text-[11px] text-moss-600">Fixed body rent</p>
              </div>
              <Button disabled={busyId === r.id} onClick={() => claim(r.id)}>
                {busyId === r.id ? 'Claiming...' : 'Claim Rental'}
              </Button>
            </div>
          </Card>
        ))}
      </section>

      {myList.length > 0 && (
        <section className="space-y-3">
          <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">My Claimed Rentals ({myList.length})</h2>
          {myList.map((r) => (
            <Card key={r.id} className="flex flex-wrap items-center justify-between gap-3 bg-moss-50 p-4">
              <div>
                <p className="font-bold text-moss-950">
                  {placeLabel(r.pickup, r.pickup_location || 'Pickup')} → {placeLabel(r.dropoff, r.dropoff_location || 'Destination')}
                </p>
                <p className="text-xs text-moss-600">{String(r.start_date || '').slice(0, 10)} · {r.days} day(s) · {r.category}</p>
              </div>
              <div className="flex items-center gap-2">
                <StatusBadge status={r.status} />
                <strong className="tabular-nums">{money(r.quoted_fare || 0)}</strong>
              </div>
            </Card>
          ))}
        </section>
      )}
    </div>
  )
}
