import { useState } from 'react'
import { Alert, Badge, Button, Card, Input, Spinner, StatusBadge } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function AdminDisputes() {
  useTitle('Admin · Disputes')
  const { tick, toast, refresh } = useRealtime()
  const { data, loading, error } = useFetch('/api/admin/disputes', tick)
  const [notes, setNotes] = useState({})
  const [busyId, setBusyId] = useState(null)

  const list = Array.isArray(data) ? data : (data?.items || [])

  const resolve = async (id, status) => {
    setBusyId(id)
    try {
      await api(`/api/admin/disputes/${id}/resolve`, {
        method: 'POST',
        body: { status, resolution_note: notes[id] || '' },
      })
      toast(`Dispute #${id} marked ${status}`, 'ok')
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
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Trip Disputes & Issue Reports</h1>
        <p className="text-sm text-moss-600">Review rider and driver fare/safety disputes and record resolution notes.</p>
      </div>

      {loading && !data && <Spinner />}
      {error && <Alert>{error}</Alert>}

      {!loading && list.length === 0 ? (
        <Card className="p-8 text-center text-sm text-moss-600">No disputes filed yet.</Card>
      ) : (
        <div className="space-y-3">
          {list.map((d) => (
            <Card key={d.id} className="p-5 space-y-3">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-extrabold">Dispute #{d.id}</span>
                    <Badge tone="sand">{d.category}</Badge>
                    <StatusBadge status={d.status} />
                  </div>
                  <p className="mt-1 text-xs text-moss-600">Booking #{d.booking_id} · Reporter #{d.reporter_id}</p>
                </div>
              </div>
              <p className="rounded-xl bg-moss-50 p-3 text-sm text-moss-900">{d.description}</p>
              {d.resolution_note && (
                <p className="text-xs font-semibold text-moss-700">Resolution: {d.resolution_note}</p>
              )}
              {d.status !== 'resolved' && d.status !== 'dismissed' && (
                <div className="flex flex-wrap items-center gap-2 pt-1">
                  <Input
                    value={notes[d.id] || ''}
                    onChange={(e) => setNotes({ ...notes, [d.id]: e.target.value })}
                    placeholder="Resolution note (e.g., Refunded ৳150 to Rider Wallet)"
                    className="flex-1"
                  />
                  <Button className="px-4 py-2 text-xs" disabled={busyId === d.id} onClick={() => resolve(d.id, 'resolved')}>
                    Resolve
                  </Button>
                  <Button variant="outline" className="px-3.5 py-2 text-xs" disabled={busyId === d.id} onClick={() => resolve(d.id, 'dismissed')}>
                    Dismiss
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
