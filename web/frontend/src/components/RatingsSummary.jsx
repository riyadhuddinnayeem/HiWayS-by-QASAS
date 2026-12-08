import { Alert, Badge, Card, Spinner } from './ui'
import { Stars } from './Stars'
import { useRealtime } from '../lib/RealtimeContext'
import useFetch from '../lib/useFetch'

function Side({ title, s }) {
  const max = Math.max(1, ...Object.values(s.distribution))
  return (
    <div className="rounded-2xl border border-moss-200 p-4">
      <p className="text-xs font-bold uppercase tracking-wider text-moss-600">{title}</p>
      {s.count === 0 ? (
        <p className="mt-2 text-sm text-moss-700">No ratings yet.</p>
      ) : (
        <>
          <div className="mt-1 flex items-center gap-3">
            <span className="text-3xl font-extrabold tracking-tight">{s.avg.toFixed(1)}</span>
            <div><Stars value={s.avg} size={18} /><p className="text-xs text-moss-600">{s.count} rating{s.count > 1 ? 's' : ''}</p></div>
          </div>
          <ul className="mt-3 space-y-1" aria-label={`${title} rating counts`}>
            {[5, 4, 3, 2, 1].map((n) => (
              <li key={n} className="flex items-center gap-2 text-xs text-moss-700">
                <span className="w-3 text-right font-semibold">{n}</span>
                <span className="h-2 flex-1 overflow-hidden rounded-full bg-moss-100"><span className="block h-full rounded-full bg-sand-500" style={{ width: `${(s.distribution[n] / max) * 100}%` }} /></span>
                <span className="w-5 text-right">{s.distribution[n]}</span>
              </li>
            ))}
          </ul>
        </>
      )}
    </div>
  )
}

/** My ratings: the average and spread as a driver and as a passenger, and the latest comments people left for me. */
export default function RatingsSummary() {
  const { tick } = useRealtime()
  const { data, error, loading } = useFetch('/api/ratings/me?limit=5', tick)
  if (loading && !data) return <Card className="p-6"><Spinner label="Loading your ratings" /></Card>
  if (error && !data) return <Alert>{error}</Alert>
  return (
    <Card className="p-6">
      <h2 className="text-lg font-bold">Your ratings</h2>
      <p className="mt-1 text-sm text-moss-700">After each trip you and the other person can rate each other. Other people see only your average, never your comments.</p>
      <div className="mt-5 grid gap-4 sm:grid-cols-2">
        <Side title="As a passenger" s={data.as_passenger} />
        <Side title="As a driver" s={data.as_driver} />
      </div>
      {data.received.length > 0 && (
        <>
          <h3 className="mt-6 text-sm font-bold uppercase tracking-wider text-moss-600">Latest from other people</h3>
          <ul className="mt-2 space-y-2">
            {data.received.map((r) => (
              <li key={r.id} className="rounded-xl bg-moss-50 p-3.5 text-sm">
                <div className="flex flex-wrap items-center gap-2">
                  <Stars value={r.stars} size={14} />
                  <strong>{r.from.first_name || 'Someone'}</strong>
                  <Badge tone={r.as === 'driver' ? 'sand' : 'moss'}>as your {r.as === 'driver' ? 'passenger' : 'driver'}</Badge>
                  <time className="ml-auto text-xs text-moss-600" dateTime={r.created_at}>{new Date(r.created_at).toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}</time>
                </div>
                {r.comment && <p className="mt-1.5 whitespace-pre-line text-moss-800">{r.comment}</p>}
              </li>
            ))}
          </ul>
          {data.total > data.received.length && <p className="mt-2 text-xs text-moss-600">Showing the latest {data.received.length} of {data.total} ratings.</p>}
        </>
      )}
    </Card>
  )
}
