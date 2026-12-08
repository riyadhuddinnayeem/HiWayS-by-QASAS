import { useState } from 'react'
import { NavLink } from 'react-router-dom'
import AccountMenu from './AccountMenu'
import Brand from './Brand'
import { LangToggle, useI18n } from '../lib/i18n'

const links = [
  { to: '/services', key: 'nav.services' },
  { to: '/about', key: 'nav.about' },
  { to: '/contact', key: 'nav.contact' },
  { to: '/rent-a-car', key: 'nav.rent' },
  { to: '/download', key: 'nav.download' },
]

const linkCls = ({ isActive }) =>
  `rounded-full px-3.5 py-2 text-sm font-semibold transition-colors ${isActive ? 'bg-moss-100 text-moss-950' : 'text-moss-700 hover:bg-moss-100 hover:text-moss-950'}`

export default function Navbar() {
  const [open, setOpen] = useState(false)
  const { t } = useI18n()
  return (
    <header className="sticky top-0 z-40 border-b border-moss-100 bg-moss-50/90 backdrop-blur">
      <div className="mx-auto flex h-16 max-w-7xl items-center gap-6 px-5">
        <Brand />
        <nav className="ml-4 hidden items-center gap-1 md:flex" aria-label="Main">
          {links.map((l) => <NavLink key={l.to} to={l.to} className={linkCls}>{t(l.key)}</NavLink>)}
        </nav>
        <div className="ml-auto flex items-center gap-2">
          <LangToggle />
          <AccountMenu />
          <button
            className="flex h-10 w-10 items-center justify-center rounded-full border border-moss-200 bg-white md:hidden"
            aria-label={open ? 'Close menu' : 'Open menu'} aria-expanded={open}
            onClick={() => setOpen((o) => !o)}
          >
            <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
              {open ? <path d="M6 6l12 12M18 6L6 18" /> : <path d="M4 7h16M4 12h16M4 17h16" />}
            </svg>
          </button>
        </div>
      </div>
      {open && (
        <nav className="border-t border-moss-100 bg-moss-50 px-5 py-3 md:hidden" aria-label="Mobile">
          <div className="flex flex-col gap-1">
            {links.map((l) => <NavLink key={l.to} to={l.to} onClick={() => setOpen(false)} className={linkCls}>{t(l.key)}</NavLink>)}
          </div>
        </nav>
      )}
    </header>
  )
}
