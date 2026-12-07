import { useEffect, useState } from 'react'
import { useParams } from 'react-router-dom'
import RouteMap from '../components/RouteMap'
import { Alert, Badge, Card, Spinner, StatusBadge } from '../components/ui'
import { api } from '../lib/api'
import useTitle from '../lib/useTitle'

export default function PublicLiveTrack() {
  const { shareToken } = useParams()
  useTitle('Live Trip Tracking')
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [updatedAt, setUpdatedAt] = useState(null)

  useEffect(() => {
    let active = true
    const load = () => {
      api(`/api/track/${encodeURIComponent(shareToken)}`, { auth: false })
        .then((res) => {
          if (!active) return
          setData(res)
          setError('')
          setUpdatedAt(new Date())
        })
        .catch((err) => {
          if (!active) return
          setError(err.message)
        })
        .finally(() => {
          if (active) setLoading(false)
        })
    }
    load()
    const timer = setInterval(load, 12000)
    return () => { active = false; clearInterval(timer) }
  }, [shareToken])

  if (loading) return <div className="mx-auto max-w-5xl px-5 py-12"><Spinner label="Loading live trip..." /></div>

  if (error || !data) {
    return (
      <div className="mx-auto max-w-xl px-5 py-16">
        <Card className="p-6 text-center">
          <h1 className="text-xl font-extrabold text-moss-950">Live tracking link unavailable</h1>
          <p className="mt-2 text-sm text-moss-700">{error || 'This shared trip link may have expired or completed.'}</p>
        </Card>
      </div>
    )
  }

  const markers = []
  if (data.pickup?.lat && data.pickup?.lng) {
    markers.push({ id: 'pickup', pos: [data.pickup.lat, data.pickup.lng], kind: 'pickup', label: `Pickup: ${data.pickup.name || 'Start'}` })
  }
  if (data.dropoff?.lat && data.dropoff?.lng) {
    markers.push({ id: 'dropoff', pos: [data.dropoff.lat, data.dropoff.lng], kind: 'dropoff', label: `Drop-off: ${data.dropoff.name || 'Destination'}` })
  }
  const loc = data.driver_location || data.location
  if (loc?.lat && loc?.lng) {
    markers.push({ id: 'car', pos: [loc.lat, loc.lng], kind: 'car', label: `Driver (${data.vehicle?.plate || 'Live'})`, active: true })
  }

  const lines = []
  if (Array.isArray(data.route_polyline) && data.route_polyline.length > 1) {
    lines.push({ id: 'route', positions: data.route_polyline, active: true })
  } else if (data.pickup?.lat && data.dropoff?.lat) {
    lines.push({ id: 'route', positions: [[data.pickup.lat, data.pickup.lng], [data.dropoff.lat, data.dropoff.lng]], dashed: true })
  }

  return (
    <div className="mx-auto max-w-6xl space-y-5 px-5 py-8">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex items-center gap-2">
            <Badge tone="moss">Live Shared Trip</Badge>
            <StatusBadge status={data.status || 'in_progress'} />
          </div>
          <h1 className="mt-2 text-2xl font-extrabold tracking-tight text-moss-950">
            {data.pickup?.name || 'Pickup'} → {data.dropoff?.name || 'Drop-off'}
          </h1>
          <p className="text-xs text-moss-600">
            Read-only family & friends tracking view{updatedAt ? ` · Updated ${updatedAt.toLocaleTimeString()}` : ''}
          </p>
        </div>
        <a
          href="tel:999"
          className="rounded-full border border-clay-500/40 bg-clay-100 px-4 py-2 text-xs font-bold text-clay-500 hover:bg-clay-500 hover:text-white"
        >
          Emergency 999
        </a>
      </div>

      <RouteMap markers={markers} lines={lines} height={440} />

      <div className="grid gap-4 sm:grid-cols-3">
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Passenger</p>
          <p className="mt-1 text-base font-bold text-moss-950">{data.passenger_first_name || data.passenger?.first_name || 'HiWayS Rider'}</p>
          {data.eta_minutes != null && <p className="mt-1 text-xs text-moss-600 tabular-nums">Estimated arrival: ~{Math.round(data.eta_minutes)} min</p>}
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Driver</p>
          <p className="mt-1 text-base font-bold text-moss-950">
            {data.driver?.first_name || data.driver_name || 'Assigned Driver'}{' '}
            {data.driver?.verified && <Badge tone="moss">Verified</Badge>}
          </p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Vehicle</p>
          <p className="mt-1 text-base font-bold text-moss-950">{data.vehicle?.model || data.vehicle?.category || 'HiWayS Vehicle'}</p>
          {data.vehicle?.plate && <p className="mt-0.5 text-xs font-semibold text-moss-700">{data.vehicle.plate}</p>}
        </Card>
      </div>

      {!loc && <Alert kind="ok">Waiting for the next GPS ping from the vehicle. This page refreshes automatically every 12 seconds.</Alert>}
    </div>
  )
}
