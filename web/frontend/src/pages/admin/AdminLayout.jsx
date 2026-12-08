import { NavLink, Outlet } from 'react-router-dom'
import { Badge } from '../../components/ui'
import { useAuth } from '../../lib/AuthContext'
import useTitle from '../../lib/useTitle'

const items = [
  { to: '/admin', label: 'Overview', perm: 'view_reports', end: true, icon: 'M3 12l9-9 9 9M5 10v10h14V10' },
  { to: '/admin/live', label: 'Live Rides & SOS', perm: 'manage_rides', fallbackPerm: 'view_reports', icon: 'M12 21s-6-5.2-6-10a6 6 0 1112 0c0 4.8-6 10-6 10z' },
  { to: '/admin/verifications', label: 'Verifications', perm: 'manage_users', icon: 'M9 12l2 2 4-4M7 3h10a2 2 0 012 2v14a2 2 0 01-2 2H7a2 2 0 01-2-2V5a2 2 0 012-2z' },
  { to: '/admin/rentals', label: 'Rent-a-Car', perm: 'manage_rides', fallbackPerm: 'view_reports', icon: 'M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z' },
  { to: '/admin/pricing', label: 'Pricing & Eid', perm: 'manage_pricing', fallbackPerm: 'manage_admins', icon: 'M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8V6m0 10v2' },
  { to: '/admin/finance', label: 'Finance & Payouts', perm: 'manage_finance', fallbackPerm: 'view_reports', icon: 'M3 7h18v10H3V7zm0 3h18' },
  { to: '/admin/disputes', label: 'Disputes', perm: 'manage_disputes', fallbackPerm: 'manage_messages', icon: 'M12 9v4m0 4h.01M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z' },
  { to: '/admin/users', label: 'Users', perm: 'manage_users', icon: 'M16 11a4 4 0 10-8 0 4 4 0 008 0zM4 21c1-4 4-6 8-6s7 2 8 6' },
  { to: '/admin/ratings', label: 'Ratings', perm: 'moderate_ratings', icon: 'M12 3l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.2 1.2-6.5L2.5 9.9l6.6-.9z' },
  { to: '/admin/messages', label: 'Messages', perm: 'manage_messages', icon: 'M4 5h16v12H8l-4 4V5z' },
  { to: '/admin/admins', label: 'Admins & Roles', perm: 'manage_admins', icon: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6l8-3z' },
]

const cls = ({ isActive }) =>
  `flex items-center gap-3 whitespace-nowrap rounded-xl px-3.5 py-2.5 text-sm font-semibold transition-colors ${isActive ? 'bg-moss-900 text-white' : 'text-moss-700 hover:bg-moss-100'}`

export default function AdminLayout() {
  useTitle('Admin')
  const { user, hasPermission } = useAuth()
  const visible = items.filter((i) => hasPermission(i.perm) || (i.fallbackPerm && hasPermission(i.fallbackPerm)))
  return (
    <div className="mx-auto grid max-w-7xl grid-cols-[minmax(0,1fr)] gap-6 px-5 py-8 lg:grid-cols-[250px_minmax(0,1fr)] lg:gap-10">
      <aside className="min-w-0 lg:sticky lg:top-24 lg:self-start">
        <div className="mb-4 hidden rounded-2xl bg-moss-900 p-5 text-white lg:block">
          <p className="text-xs font-bold uppercase tracking-widest text-moss-300">Admin Operations</p>
          <p className="mt-1 font-bold">{user.full_name}</p>
          <p className="text-xs text-moss-300">@{user.username}</p>
        </div>
        <nav aria-label="Admin" className="flex gap-1 overflow-x-auto pb-1 lg:flex-col lg:overflow-visible">
          {visible.map((i) => (
            <NavLink key={i.to} to={i.to} end={i.end} className={cls}>
              <svg viewBox="0 0 24 24" className="h-[18px] w-[18px] shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d={i.icon} /></svg>
              {i.label}
            </NavLink>
          ))}
        </nav>
        {!visible.length && <Badge tone="clay">No permissions assigned</Badge>}
      </aside>
      <section className="min-w-0">
        {visible.length ? <Outlet /> : <p className="text-moss-700">Your admin account has no permissions yet. Ask another admin to grant access.</p>}
      </section>
    </div>
  )
}
