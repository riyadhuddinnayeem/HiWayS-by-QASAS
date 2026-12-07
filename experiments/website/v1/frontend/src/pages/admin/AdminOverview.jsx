import { Alert, Card, Spinner } from '../../components/ui'
import useFetch from '../../lib/useFetch'

const Stat = ({ label, value, sub }) => (
  <Card className="p-5">
    <p className="text-xs font-bold uppercase tracking-wider text-moss-600">{label}</p>
    <p className="mt-2 text-4xl font-extrabold tracking-tight">{value}</p>
    {sub && <p className="mt-1 text-xs text-moss-600">{sub}</p>}
  </Card>
)

export default function AdminOverview() {
  const { data, error, loading } = useFetch('/api/admin/stats')
  if (loading) return <Spinner />
  if (error) return <Alert>{error}</Alert>

  const days = data.signups_last_7_days
  const max = Math.max(1, ...days.map((d) => d.count))
  const total = data.riders + data.drivers - data.both_roles || 1

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-extrabold tracking-tight">Overview</h1>
        <p className="mt-1 text-moss-700">How HiWayS is growing.</p>
      </div>

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Stat label="Total users" value={data.users_total} sub={`${data.active_users} active`} />
        <Stat label="Riders" value={data.riders} />
        <Stat label="Drivers" value={data.drivers} sub={`${data.both_roles} do both · ${data.verifications_pending || 0} pending review`} />
        <Stat label="Unread messages" value={data.messages_unread} sub={`${data.messages_total} total`} />
      </div>

      <div className="grid gap-4 lg:grid-cols-[1.6fr_1fr]">
        <Card className="p-6">
          <h2 className="font-bold">New sign-ups, last 7 days</h2>
          <div className="mt-6 flex h-44 items-end gap-3" role="img" aria-label="Bar chart of new sign-ups per day">
            {days.map((d) => (
              <div key={d.date} className="flex flex-1 flex-col items-center gap-2">
                <span className="text-xs font-bold text-moss-800">{d.count}</span>
                <div className="w-full rounded-t-lg bg-moss-600" style={{ height: `${Math.max(4, (d.count / max) * 120)}px`, opacity: d.count ? 1 : 0.25 }} />
                <span className="text-[11px] font-medium text-moss-600">{new Date(d.date + 'T00:00:00').toLocaleDateString('en-US', { weekday: 'short' })}</span>
              </div>
            ))}
          </div>
        </Card>

        <Card className="p-6">
          <h2 className="font-bold">Roles</h2>
          <div className="mt-6 space-y-5">
            {[['Riders only', data.riders - data.both_roles, 'bg-moss-600'], ['Drivers only', data.drivers - data.both_roles, 'bg-sand-500'], ['Both', data.both_roles, 'bg-moss-900']].map(([label, n, color]) => (
              <div key={label}>
                <div className="mb-1.5 flex justify-between text-sm"><span className="font-medium">{label}</span><span className="font-bold">{n}</span></div>
                <div className="h-2.5 overflow-hidden rounded-full bg-moss-100"><div className={`h-full rounded-full ${color}`} style={{ width: `${(n / total) * 100}%` }} /></div>
              </div>
            ))}
            <p className="border-t border-moss-100 pt-4 text-sm text-moss-700">{data.admins} admin{data.admins === 1 ? '' : 's'} on the team</p>
          </div>
        </Card>
      </div>
    </div>
  )
}
