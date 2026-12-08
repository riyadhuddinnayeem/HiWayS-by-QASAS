import { useState } from 'react'
import RouteMap from '../../components/RouteMap'
import { Alert, Badge, Button, Card, Spinner, StatusBadge } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function AdminLiveRides() {
  useTitle('Admin · Live Rides & SOS')
  const { tick, toast, refresh } = useRealtime()
  const { data: liveData, loading: rLoad, error: rErr } = useFetch('/api/admin/live', tick)
  const [busyId, setBusyId] = useState(null)

  const rides = liveData?.rides || liveData?.active_rides || (Array.isArray(liveData) ? liveData : [])
  const sosList = liveData?.open_sos || liveData?.sos_alerts || liveData?.sos || []
  const openSos = sosList.filter((s) => s.status !== 'resolved')

  const updateSos = async (id, status) => {
    setBusyId(id)
    try {
      await api(`/api/admin/sos/${id}/status`, { method: 'POST', body: { status } })
      toast(`SOS #${id} marked ${status}`, 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  const markers = [
    ...rides.filter((r) => r.location?.lat).map((r) => ({
      id: `ride-${r.id}`,
      pos: [r.location.lat, r.location.lng],
      kind: 'car',
      label: `Ride #${r.id} (${r.status})`,
    })),
    ...openSos.filter((s) => s.lat && s.lng).map((s) => ({
      id: `sos-${s.id}`,
      pos: [s.lat, s.lng],
      kind: 'dropoff',
      label: `SOS #${s.id}: ${s.note || 'Emergency'}`,
      active: true,
    })),
  ]

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Live Rides & SOS Operations</h1>
          <p className="text-sm text-moss-600">Real-time highway map of active rides and incoming emergency SOS alerts.</p>
        </div>
        <Badge tone={openSos.length ? 'clay' : 'moss'}>{openSos.length} Open SOS</Badge>
      </div>

      {/* SOS Queue */}
      {openSos.length > 0 && (
        <section className="space-y-3">
          <h2 className="text-xs font-bold uppercase tracking-wider text-clay-500">Active SOS Alert Queue</h2>
          {openSos.map((s) => (
            <Card key={s.id} className="border-clay-500/40 bg-clay-100/40 p-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <div className="flex items-center gap-2">
                    <Badge tone="clay">SOS #{s.id}</Badge>
                    <StatusBadge status={s.status} />
                    {s.ride_id && <span className="text-xs font-bold text-moss-800">Ride #{s.ride_id}</span>}
                  </div>
                  <p className="mt-1.5 text-sm font-bold text-moss-950">{s.note || 'Emergency SOS triggered'}</p>
                  <p className="text-xs text-moss-700">
                    Coords: {s.lat ? `${Number(s.lat).toFixed(4)}, ${Number(s.lng).toFixed(4)}` : 'Not provided'} · {s.created_at ? new Date(s.created_at).toLocaleString() : ''}
                  </p>
                </div>
                <div className="flex gap-2">
                  {(s.status === 'active' || s.status === 'open') && (
                    <Button variant="outline" className="px-3.5 py-1.5 text-xs" disabled={busyId === s.id} onClick={() => updateSos(s.id, 'acknowledged')}>
                      Acknowledge
                    </Button>
                  )}
                  <Button className="px-3.5 py-1.5 text-xs" disabled={busyId === s.id} onClick={() => updateSos(s.id, 'resolved')}>
                    Resolve
                  </Button>
                </div>
              </div>
            </Card>
          ))}
        </section>
      )}

      <RouteMap markers={markers} height={340} />

      {rLoad && !liveData && <Spinner />}
      {rErr && <Alert>{rErr}</Alert>}

      <section className="space-y-3">
        <h2 className="text-xs font-bold uppercase tracking-wider text-moss-600">Active & Open Rides ({rides.length})</h2>
        {rides.length === 0 && !rLoad ? (
          <Card className="p-6 text-center text-sm text-moss-600">No active rides currently on the road.</Card>
        ) : (
          <Card className="overflow-x-auto">
            <table className="w-full min-w-[600px] text-left text-sm">
              <thead className="border-b border-moss-100 bg-moss-50 text-xs uppercase tracking-wider text-moss-600">
                <tr>
                  <th className="px-4 py-3">Ride</th>
                  <th className="px-4 py-3">Driver</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3">Seats</th>
                  <th className="px-4 py-3 text-right">Odometer</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-moss-100">
                {rides.map((r) => (
                  <tr key={r.id}>
                    <td className="px-4 py-3 font-bold">#{r.id}</td>
                    <td className="px-4 py-3">{r.driver?.full_name || r.driver?.first_name || `Driver #${r.driver_id}`}</td>
                    <td className="px-4 py-3"><StatusBadge status={r.status} /></td>
                    <td className="px-4 py-3 tabular-nums">{r.seats_taken} / {r.seats_capacity}</td>
                    <td className="px-4 py-3 text-right tabular-nums">{r.odometer_km || 0} km</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </Card>
        )}
      </section>
    </div>
  )
}
