import { useState } from 'react'
import { Alert, Badge, Button, Card, Input, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const ACTION_STATUSES = ['active', 'completed', 'cancelled']
const placeLabel = (v, fallback) => (typeof v === 'string' ? v : (v?.name || fallback))

export default function AdminRentals() {
  useTitle('Admin · Rentals')
  const { tick, toast, refresh } = useRealtime()
  const { data, loading, error } = useFetch('/api/admin/rentals', tick)
  const [busyId, setBusyId] = useState(null)
  const [driverIds, setDriverIds] = useState({})

  const list = Array.isArray(data) ? data : (data?.items || [])

  const updateStatus = async (id, status) => {
    setBusyId(id)
    try {
      await api(`/api/rentals/${id}/status`, { method: 'POST', body: { status } })
      toast(`Rental #${id} updated to ${status}`, 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  const assignDriver = async (id) => {
    const raw = driverIds[id]
    const driverId = parseInt(raw, 10)
    if (!Number.isInteger(driverId) || driverId <= 0) {
      toast('Enter a valid numeric Driver ID', 'warn')
      return
    }
    setBusyId(id)
    try {
      await api(`/api/admin/rentals/${id}/assign`, { method: 'POST', body: { driver_id: driverId } })
      toast(`Assigned driver #${driverId} to Rental #${id}`, 'ok')
      setDriverIds((prev) => ({ ...prev, [id]: '' }))
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Rent-a-Car Operations</h1>
        <p className="text-sm text-moss-600">Oversee fixed-quote rental bookings, assign drivers, and manage lifecycle status.</p>
      </div>

      {loading && !data && <Spinner />}
      {error && <Alert>{error}</Alert>}

      {!loading && list.length === 0 ? (
        <Card className="p-8 text-center text-sm text-moss-600">No rental bookings found.</Card>
      ) : (
        <div className="space-y-3">
          {list.map((r) => (
            <Card key={r.id} className="p-5 space-y-3">
              <div className="flex flex-wrap items-start justify-between gap-4">
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-extrabold">Rental #{r.id}</span>
                    <Badge tone="moss">{r.category}</Badge>
                    <StatusBadge status={r.status} />
                  </div>
                  <p className="mt-1.5 font-bold text-moss-950">
                    {placeLabel(r.pickup, r.pickup_location || 'Pickup')} → {placeLabel(r.dropoff, r.dropoff_location || 'Destination')}
                  </p>
                  <p className="text-xs text-moss-600">
                    Start: {String(r.start_date || '').slice(0, 10)} · {r.days} day(s) · Quote: {money(r.quoted_fare || 0)}
                    {r.driver_id ? ` · Driver #${r.driver_id}` : ''}
                  </p>
                </div>
                <div className="flex flex-wrap items-center gap-1.5">
                  {ACTION_STATUSES.map((st) => (
                    <Button
                      key={st}
                      variant={r.status === st ? 'primary' : 'outline'}
                      className="px-3 py-1 text-xs capitalize"
                      disabled={busyId === r.id || r.status === st}
                      onClick={() => updateStatus(r.id, st)}
                    >
                      {st}
                    </Button>
                  ))}
                </div>
              </div>
              {['pending', 'open', 'confirmed'].includes(r.status) && (
                <div className="flex flex-wrap items-center gap-2 border-t border-moss-100 pt-3">
                  <Input
                    type="number"
                    min="1"
                    placeholder="Driver User ID"
                    value={driverIds[r.id] || ''}
                    onChange={(e) => setDriverIds((prev) => ({ ...prev, [r.id]: e.target.value }))}
                    className="max-w-44 py-1.5 text-xs"
                  />
                  <Button variant="outline" className="px-3.5 py-1.5 text-xs" disabled={busyId === r.id} onClick={() => assignDriver(r.id)}>
                    Assign Driver
                  </Button>
                </div>
              )}
            </Card>
          ))}
        </div>
      )}
    </div>
  )
}
