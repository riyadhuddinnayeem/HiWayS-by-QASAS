const STEPS = [
  { key: 'booked', label: 'Confirmed' },
  { key: 'enroute', label: 'En Route' },
  { key: 'onboard', label: 'Onboard' },
  { key: 'arrived', label: 'Arrived' },
]

/**
 * Calm, brand-aligned highway journey stepper with an animated mini car gliding
 * along the progress track + an arrival celebration banner when reaching pickup/drop-off.
 */
export default function TripJourneyBanner({
  stage = 'booked', // 'booked' | 'enroute' | 'onboard' | 'arrived'
  progressPct = null, // optional 0..100 override during live driving/simulation
  subtitle = '',
  arrivalBanner = '',
}) {
  const idx = Math.max(0, STEPS.findIndex((s) => s.key === stage))
  const pct = progressPct !== null ? Math.max(6, Math.min(96, progressPct)) : [8, 36, 68, 96][idx]

  return (
    <div className="hiways-animate-in space-y-3">
      {arrivalBanner && (
        <div className="flex items-center gap-3 rounded-2xl border border-moss-300 bg-moss-900 px-4 py-3 text-white shadow-sm">
          <span className="relative flex h-3 w-3 shrink-0">
            <span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-sand-300 opacity-75" />
            <span className="relative inline-flex h-3 w-3 rounded-full bg-sand-300" />
          </span>
          <p className="text-sm font-bold tracking-tight">{arrivalBanner}</p>
        </div>
      )}

      <div className="rounded-2xl border border-moss-200/80 bg-white px-4 py-3.5 card-shadow">
        <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
          <span className="font-extrabold uppercase tracking-wider text-moss-700">
            Live Highway Progress
          </span>
          {subtitle && <span className="font-semibold text-moss-600 tabular-nums">{subtitle}</span>}
        </div>

        {/* Highway track with gliding car */}
        <div className="relative mt-4 h-7">
          <div className="absolute inset-x-0 top-1/2 h-2.5 -translate-y-1/2 overflow-hidden rounded-full bg-moss-100">
            <div
              className="h-full rounded-full bg-moss-800 hiways-road-track transition-all duration-500 ease-out"
              style={{ width: `${pct}%` }}
            />
          </div>
          <div
            className="absolute top-1/2 -translate-x-1/2 -translate-y-1/2 transition-all duration-500 ease-out"
            style={{ left: `${pct}%` }}
            aria-hidden="true"
          >
            <div className="flex h-7 w-7 items-center justify-center rounded-full border-2 border-white bg-moss-950 text-sand-300 shadow-md">
              <svg viewBox="0 0 24 24" className="h-4 w-4" fill="currentColor">
                <path d="M5 11l1.5-4.5h11L19 11m-1.5 5a1.5 1.5 0 01-1.5-1.5 1.5 1.5 0 011.5-1.5 1.5 1.5 0 011.5 1.5 1.5 1.5 0 01-1.5 1.5m-11 0A1.5 1.5 0 015 14.5 1.5 1.5 0 016.5 13 1.5 1.5 0 018 14.5 1.5 1.5 0 016.5 16M18.92 6c-.2-.58-.76-1-1.42-1h-11c-.66 0-1.22.42-1.42 1L3 12v8a1 1 0 001 1h1a1 1 0 001-1v-1h12v1a1 1 0 001 1h1a1 1 0 001-1v-8l-2.08-6z" />
              </svg>
            </div>
          </div>
        </div>

        <div className="mt-2 grid grid-cols-4 gap-1 text-[11px] font-semibold">
          {STEPS.map((s, i) => (
            <span
              key={s.key}
              className={`${i === 0 ? 'text-left' : i === 3 ? 'text-right' : 'text-center'} ${
                i <= idx ? 'text-moss-950 font-bold' : 'text-moss-400'
              }`}
            >
              {s.label}
            </span>
          ))}
        </div>
      </div>
    </div>
  )
}
