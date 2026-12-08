import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { useI18n } from '../lib/i18n'

const item = 'block w-full px-4 py-2.5 text-left text-sm font-medium text-moss-900 hover:bg-moss-50'

export default function AccountMenu({ onNavigate }) {
  const { user, logout } = useAuth()
  const { t } = useI18n()
  const [open, setOpen] = useState(false)
  const ref = useRef(null)
  const navigate = useNavigate()

  useEffect(() => {
    const close = (e) => { if (ref.current && !ref.current.contains(e.target)) setOpen(false) }
    const esc = (e) => { if (e.key === 'Escape') setOpen(false) }
    document.addEventListener('mousedown', close)
    document.addEventListener('keydown', esc)
    return () => { document.removeEventListener('mousedown', close); document.removeEventListener('keydown', esc) }
  }, [])

  const go = () => { setOpen(false); onNavigate?.() }
  const initials = user ? user.full_name.split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase() : null

  return (
    <div className="relative" ref={ref}>
      <button
        onClick={() => setOpen((o) => !o)}
        aria-haspopup="menu"
        aria-expanded={open}
        className="flex items-center gap-2 rounded-full border border-moss-200 bg-white py-1.5 pl-1.5 pr-3.5 text-sm font-semibold text-moss-900 hover:bg-moss-50"
      >
        <span className="flex h-7 w-7 items-center justify-center rounded-full bg-moss-800 text-xs font-bold text-white">
          {initials || (
            <svg viewBox="0 0 24 24" className="h-4 w-4" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><circle cx="12" cy="8" r="4" /><path d="M4 21c1-4 4-6 8-6s7 2 8 6" /></svg>
          )}
        </span>
        {user ? user.full_name.split(' ')[0] : t('nav.account')}
        <svg viewBox="0 0 20 20" className="h-3.5 w-3.5 text-moss-500" fill="currentColor"><path d="M5 7l5 6 5-6z" /></svg>
      </button>

      {open && (
        <div role="menu" className="card-shadow absolute right-0 z-50 mt-2 w-56 overflow-hidden rounded-2xl border border-moss-100 bg-white py-1.5">
          {user ? (
            <>
              <div className="border-b border-moss-100 px-4 pb-2.5 pt-1.5">
                <p className="truncate text-sm font-bold text-moss-950">{user.full_name}</p>
                <p className="truncate text-xs text-moss-600">@{user.username}</p>
              </div>
              {user.is_rider && <Link role="menuitem" to="/rider/book" onClick={go} className={item}>Rider workspace</Link>}
              {user.is_driver && <Link role="menuitem" to="/driver" onClick={go} className={item}>Driver workspace</Link>}
              <Link role="menuitem" to="/notifications" onClick={go} className={item}>{t('nav.notifications')}</Link>
              <Link role="menuitem" to="/account" onClick={go} className={item}>{t('nav.account')}</Link>
              {user.is_admin && <Link role="menuitem" to="/admin" onClick={go} className={item}>{t('nav.admin')}</Link>}
              <div className="my-1 border-t border-moss-100" />
              <button role="menuitem" className={`${item} text-clay-500`} onClick={() => { logout(); go(); navigate('/') }}>{t('nav.logout')}</button>
            </>
          ) : (
            <>
              <Link role="menuitem" to="/login" onClick={go} className={item}>{t('nav.login')}</Link>
              <Link role="menuitem" to="/signup" onClick={go} className={item}>{t('nav.signup')}</Link>
              <div className="my-1 border-t border-moss-100" />
              <Link role="menuitem" to="/login?as=admin" onClick={go} className={item}>Admin login</Link>
            </>
          )}
        </div>
      )}
    </div>
  )
}
