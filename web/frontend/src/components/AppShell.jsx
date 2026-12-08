import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom'
import Brand from './Brand'
import { useAuth } from '../lib/AuthContext'
import { LangToggle, useI18n } from '../lib/i18n'
import { useRealtime } from '../lib/RealtimeContext'

const RIDER_NAV = [
  { to: '/rider/book', labelKey: 'rider.book', icon: 'M12 21s-6-5.2-6-10a6 6 0 1112 0c0 4.8-6 10-6 10zM12 11a2 2 0 100-4 2 2 0 000 4z', mobile: true },
  { to: '/rider/active', labelKey: 'rider.active', icon: 'M5 13l2-5h10l2 5M3 13h18v5H3v-5zm3 5v2m12-2v2', mobile: true },
  { to: '/rider/rent', labelKey: 'rider.rent', icon: 'M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z', mobile: true },
  { to: '/rider/history', labelKey: 'rider.history', icon: 'M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z', mobile: true },
  { to: '/rider/places', labelKey: 'rider.places', icon: 'M3 12l9-9 9 9M5 10v10h14V10', mobile: false },
  { to: '/rider/payments', labelKey: 'rider.payments', icon: 'M3 7h18v10H3V7zm0 3h18', mobile: false },
]

const DRIVER_NAV = [
  { to: '/driver', end: true, labelKey: 'driver.home', icon: 'M3 12l9-9 9 9M5 10v10h14V10', mobile: true },
  { to: '/driver/pool', labelKey: 'driver.pool', icon: 'M4 6h16M4 12h16M4 18h10', mobile: true },
  { to: '/driver/ride', labelKey: 'driver.ride', icon: 'M5 13l2-5h10l2 5M3 13h18v5H3v-5zm3 5v2m12-2v2', mobile: true },
  { to: '/driver/earnings', labelKey: 'driver.earnings', icon: 'M3 7h18v10H3V7zm12 5h2', mobile: true },
  { to: '/driver/rentals', labelKey: 'driver.rentals', icon: 'M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z', mobile: false },
  { to: '/driver/corridors', labelKey: 'driver.corridors', icon: 'M9 20l-5.4-2.7A1 1 0 013 16.4V5.6a1 1 0 011.4-.9L9 7m0 13l6-3m-6 3V7m6 10l4.6 2.3a1 1 0 001.4-.9V7.6a1 1 0 00-.6-.9L15 4m0 13V4m0 0L9 7', mobile: false },
  { to: '/driver/vehicle', labelKey: 'driver.vehicle', icon: 'M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z', mobile: false },
]

function WsPill({ status, t }) {
  const map = {
    online: { dot: 'bg-emerald-500', cls: 'border-moss-200 bg-white text-moss-800', label: t('status.online') },
    connecting: { dot: 'bg-sand-500 animate-pulse', cls: 'border-sand-300 bg-sand-100 text-sand-700', label: t('status.connecting') },
    offline: { dot: 'bg-clay-500', cls: 'border-clay-500/30 bg-clay-100 text-clay-500', label: t('status.offline') },
  }
  const s = map[status] || map.offline
  return (
    <span className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-bold ${s.cls}`} title={`Realtime: ${status}`}>
      <span className={`h-2 w-2 rounded-full ${s.dot}`} />
      {s.label}
    </span>
  )
}

export default function AppShell({ mode }) {
  const { user, logout } = useAuth()
  const { status, unreadCount } = useRealtime()
  const { t } = useI18n()
  const location = useLocation()
  const navigate = useNavigate()

  const activeMode =
    mode ||
    (location.pathname.startsWith('/driver')
      ? 'driver'
      : location.pathname.startsWith('/rider')
        ? 'rider'
        : user?.is_driver && !user?.is_rider
          ? 'driver'
          : 'rider')
  const navItems = activeMode === 'driver' ? DRIVER_NAV : RIDER_NAV
  const mobileItems = [
    ...navItems.filter((n) => n.mobile),
    { to: '/account', labelKey: 'nav.account', icon: 'M16 11a4 4 0 10-8 0 4 4 0 008 0zM4 21c1-4 4-6 8-6s7 2 8 6' },
  ]

  const canSwitch = user?.is_rider && user?.is_driver
  const initials = (user?.full_name || 'U').split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase()

  const sideLinkCls = ({ isActive }) =>
    `flex items-center gap-3 rounded-xl px-3.5 py-2.5 text-sm font-semibold transition-colors ${isActive ? 'bg-moss-900 text-white' : 'text-moss-700 hover:bg-moss-100 hover:text-moss-950'}`

  const mobileLinkCls = ({ isActive }) =>
    `flex flex-1 flex-col items-center justify-center gap-0.5 py-2 text-[11px] font-semibold transition-colors ${isActive ? 'text-moss-950' : 'text-moss-500'}`

  return (
    <div className="flex min-h-screen bg-moss-50 text-moss-950">
      {/* Desktop Left Sidebar */}
      <aside className="sticky top-0 hidden h-screen w-64 shrink-0 flex-col border-r border-moss-200/80 bg-white lg:flex">
        <div className="flex h-16 items-center justify-between border-b border-moss-100 px-5">
          <Brand />
          <WsPill status={status} t={t} />
        </div>

        {/* Rider <-> Driver quick switcher */}
        <div className="px-4 pt-4">
          {canSwitch ? (
            <div className="grid grid-cols-2 rounded-xl bg-moss-100 p-1" role="tablist" aria-label="App mode">
              <button
                type="button"
                role="tab"
                aria-selected={activeMode === 'rider'}
                onClick={() => navigate('/rider/book')}
                className={`rounded-lg py-1.5 text-xs font-bold transition-colors ${activeMode === 'rider' ? 'bg-moss-900 text-white shadow-xs' : 'text-moss-700 hover:text-moss-950'}`}
              >
                {t('mode.rider')}
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={activeMode === 'driver'}
                onClick={() => navigate('/driver')}
                className={`rounded-lg py-1.5 text-xs font-bold transition-colors ${activeMode === 'driver' ? 'bg-moss-900 text-white shadow-xs' : 'text-moss-700 hover:text-moss-950'}`}
              >
                {t('mode.driver')}
              </button>
            </div>
          ) : (
            <div className="rounded-xl bg-moss-50 px-3 py-2 text-xs font-bold uppercase tracking-wider text-moss-600">
              {activeMode === 'driver' ? t('mode.driver') : t('mode.rider')} Workspace
            </div>
          )}
        </div>

        <nav className="flex-1 space-y-1 overflow-y-auto px-3 py-4" aria-label="Workspace navigation">
          {navItems.map((item) => (
            <NavLink key={item.to} to={item.to} end={item.end} className={sideLinkCls}>
              <svg viewBox="0 0 24 24" className="h-[18px] w-[18px] shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d={item.icon} />
              </svg>
              <span>{t(item.labelKey)}</span>
            </NavLink>
          ))}

          <div className="my-3 border-t border-moss-100" />

          <NavLink to="/notifications" className={sideLinkCls}>
            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px] shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M18 8A6 6 0 006 8c0 7-3 9-3 9h18s-3-2-3-9M13.73 21a2 2 0 01-3.46 0" />
            </svg>
            <span className="flex-1">{t('nav.notifications')}</span>
            {unreadCount > 0 && (
              <span className="rounded-full bg-clay-500 px-2 py-0.5 text-[10px] font-bold text-white tabular-nums">{unreadCount}</span>
            )}
          </NavLink>

          <NavLink to="/account" className={sideLinkCls}>
            <svg viewBox="0 0 24 24" className="h-[18px] w-[18px] shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M16 11a4 4 0 10-8 0 4 4 0 008 0zM4 21c1-4 4-6 8-6s7 2 8 6" />
            </svg>
            <span>{t('nav.account')}</span>
          </NavLink>

          {user?.is_admin && (
            <NavLink to="/admin" className={sideLinkCls}>
              <svg viewBox="0 0 24 24" className="h-[18px] w-[18px] shrink-0" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6l8-3z" />
              </svg>
              <span>{t('nav.admin')}</span>
            </NavLink>
          )}
        </nav>

        <div className="border-t border-moss-100 p-4">
          <div className="flex items-center gap-3">
            <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-moss-900 text-xs font-bold text-white">
              {initials}
            </span>
            <div className="min-w-0 flex-1">
              <p className="truncate text-sm font-bold text-moss-950">{user?.full_name}</p>
              <p className="truncate text-xs text-moss-600">@{user?.username}</p>
            </div>
            <LangToggle />
          </div>
          <div className="mt-3 flex items-center justify-between text-xs">
            <Link to="/" className="font-semibold text-moss-600 hover:text-moss-950">Home site</Link>
            <button
              type="button"
              onClick={() => { logout(); navigate('/') }}
              className="font-semibold text-clay-500 hover:underline"
            >
              {t('nav.logout')}
            </button>
          </div>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex min-w-0 flex-1 flex-col">
        {/* Mobile Top Bar */}
        <header className="sticky top-0 z-30 flex h-14 items-center justify-between gap-2 border-b border-moss-200/80 bg-white/95 px-4 backdrop-blur lg:hidden">
          <Brand />
          <div className="flex items-center gap-2">
            {canSwitch && (
              <button
                type="button"
                onClick={() => navigate(activeMode === 'driver' ? '/rider/book' : '/driver')}
                className="rounded-full bg-moss-100 px-3 py-1 text-xs font-bold text-moss-900"
              >
                {activeMode === 'driver' ? `→ ${t('mode.rider')}` : `→ ${t('mode.driver')}`}
              </button>
            )}
            <WsPill status={status} t={t} />
            <LangToggle />
            <Link
              to="/notifications"
              aria-label={t('nav.notifications')}
              className="relative flex h-8 w-8 items-center justify-center rounded-full border border-moss-200 bg-white text-moss-800"
            >
              <svg viewBox="0 0 24 24" className="h-4 w-4" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M18 8A6 6 0 006 8c0 7-3 9-3 9h18s-3-2-3-9M13.73 21a2 2 0 01-3.46 0" />
              </svg>
              {unreadCount > 0 && (
                <span className="absolute -right-0.5 -top-0.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-clay-500 px-1 text-[10px] font-bold text-white">
                  {unreadCount > 9 ? '9+' : unreadCount}
                </span>
              )}
            </Link>
          </div>
        </header>

        <main className="flex-1 pb-20 lg:pb-6">
          <Outlet />
        </main>

        {/* Mobile Bottom Navigation */}
        <nav
          aria-label="Mobile workspace navigation"
          className="fixed inset-x-0 bottom-0 z-40 flex border-t border-moss-200 bg-white/95 backdrop-blur lg:hidden"
        >
          {mobileItems.map((item) => (
            <NavLink key={item.to} to={item.to} end={item.end} className={mobileLinkCls}>
              <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d={item.icon} />
              </svg>
              <span className="truncate">{t(item.labelKey)}</span>
            </NavLink>
          ))}
        </nav>
      </div>
    </div>
  )
}
