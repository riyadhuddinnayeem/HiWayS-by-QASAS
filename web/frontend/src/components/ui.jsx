import { Link } from 'react-router-dom'

const base = 'inline-flex items-center justify-center gap-2 rounded-full px-5 py-2.5 text-sm font-semibold transition-all duration-150 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-50 disabled:active:scale-100'
const variants = {
  primary: 'bg-moss-900 text-white hover:bg-moss-700',
  secondary: 'bg-moss-100 text-moss-900 hover:bg-moss-200',
  outline: 'border border-moss-300 bg-white text-moss-900 hover:bg-moss-50',
  danger: 'bg-clay-100 text-clay-500 hover:bg-clay-500 hover:text-white',
  ghost: 'text-moss-800 hover:bg-moss-100',
}

export function Button({ variant = 'primary', className = '', to, ...props }) {
  const cls = `${base} ${variants[variant]} ${className}`
  return to ? <Link to={to} className={cls} {...props} /> : <button className={cls} {...props} />
}

export function Field({ label, hint, error, children }) {
  return (
    <label className="block">
      <span className="mb-1.5 block text-sm font-semibold text-moss-900">{label}</span>
      {children}
      {hint && !error && <span className="mt-1 block text-xs text-moss-600">{hint}</span>}
      {error && <span className="mt-1 block text-xs font-medium text-clay-500">{error}</span>}
    </label>
  )
}

export const inputCls =
  'w-full rounded-xl border border-moss-200 bg-white px-3.5 py-2.5 text-sm text-moss-950 placeholder:text-moss-400 focus:border-moss-600 focus:outline-none focus:ring-2 focus:ring-moss-300/60 disabled:bg-moss-50'

export function Input({ className = '', ...props }) {
  return <input className={`${inputCls} ${className}`} {...props} />
}

export function Select({ className = '', ...props }) {
  return <select className={`${inputCls} ${className}`} {...props} />
}

export function Card({ className = '', children }) {
  return <div className={`card-shadow rounded-2xl border border-moss-100 bg-white transition-colors duration-150 ${className}`}>{children}</div>
}

export function Alert({ kind = 'error', children }) {
  if (!children) return null
  const tone = kind === 'error' ? 'border-clay-500/30 bg-clay-100 text-clay-500' : 'border-moss-300 bg-moss-100 text-moss-800'
  return <div role={kind === 'error' ? 'alert' : 'status'} className={`rounded-xl border px-4 py-3 text-sm font-medium ${tone}`}>{children}</div>
}

export function Badge({ tone = 'moss', children }) {
  const tones = {
    moss: 'bg-moss-100 text-moss-800',
    sand: 'bg-sand-100 text-sand-700',
    dark: 'bg-moss-900 text-white',
    clay: 'bg-clay-100 text-clay-500',
    gray: 'bg-gray-100 text-gray-500',
  }
  return <span className={`inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-semibold ${tones[tone]}`}>{children}</span>
}

export function Spinner({ label = 'Loading' }) {
  return (
    <div className="flex items-center gap-3 py-10 text-sm text-moss-600" role="status">
      <span className="h-5 w-5 animate-spin rounded-full border-2 border-moss-200 border-t-moss-700" />
      {label}
    </div>
  )
}

export function PageHeader({ eyebrow, title, children }) {
  return (
    <header className="mx-auto max-w-3xl px-5 pb-10 pt-14 text-center sm:pt-20">
      {eyebrow && <p className="mb-3 text-xs font-bold uppercase tracking-[0.18em] text-moss-600">{eyebrow}</p>}
      <h1 className="text-4xl font-extrabold tracking-tight text-moss-950 sm:text-5xl">{title}</h1>
      {children && <p className="mt-4 text-lg leading-relaxed text-moss-700">{children}</p>}
    </header>
  )
}

export const money = (n) => `৳${Number(n).toLocaleString('en-US')}`

const STATUS_TONES = {
  open: 'sand', pending: 'sand', confirmed: 'moss', onboard: 'dark', in_progress: 'dark',
  matched: 'moss', accepted: 'moss', completed: 'moss',
  cancelled: 'gray', expired: 'gray', withdrawn: 'gray', superseded: 'gray', rejected: 'clay',
}
export function StatusBadge({ status }) {
  return <Badge tone={STATUS_TONES[status] || 'gray'}>{String(status).replace('_', ' ')}</Badge>
}

export function timeLeft(iso) {
  const ms = new Date(iso).getTime() - Date.now()
  if (ms <= 0) return 'expired'
  const m = Math.round(ms / 60000)
  return m >= 90 ? `${Math.round(m / 60)} h left` : `${m} min left`
}
