import { useId, useRef, useState } from 'react'

const STAR = 'M12 2.6l2.9 6 6.6.9-4.8 4.6 1.2 6.5L12 17.4l-5.9 3.2 1.2-6.5L2.5 9.5l6.6-.9z'
export const STAR_WORDS = ['', 'Poor', 'Fair', 'Good', 'Very good', 'Excellent']

/** One star, filled from 0 to 1 (a part of a star shows decimals such as 4.3). */
export function Star({ fill = 1, size = 16 }) {
  const id = useId()
  const f = Math.max(0, Math.min(1, fill))
  return (
    <svg viewBox="0 0 24 24" width={size} height={size} aria-hidden="true" className="shrink-0">
      <defs><clipPath id={id}><rect x="0" y="0" width={24 * f} height="24" /></clipPath></defs>
      <path d={STAR} fill="var(--color-moss-100)" stroke="var(--color-sand-500)" strokeWidth="1.2" strokeLinejoin="round" />
      {f > 0 && <path d={STAR} fill="var(--color-sand-500)" stroke="var(--color-sand-500)" strokeWidth="1.2" strokeLinejoin="round" clipPath={`url(#${id})`} />}
    </svg>
  )
}

/** Five stars showing a value such as 4.3 (read only). */
export function Stars({ value = 0, size = 16 }) {
  return (
    <span role="img" aria-label={`${value} out of 5 stars`} className="inline-flex items-center gap-0.5">
      {[1, 2, 3, 4, 5].map((n) => <Star key={n} fill={value - (n - 1)} size={size} />)}
    </span>
  )
}

/** The small form that sits beside a name: a star, the average and how many ratings. "New" when nobody has rated yet. */
export function RatingBadge({ rating, className = '' }) {
  if (!rating || !rating.count) return <span className={`text-xs font-medium text-moss-500 ${className}`} title="No ratings yet">New</span>
  return (
    <span className={`inline-flex items-center gap-1 text-xs font-semibold text-moss-800 ${className}`} title={`${rating.avg} out of 5 from ${rating.count} rating${rating.count > 1 ? 's' : ''}`}>
      <Star size={13} />
      <span aria-label={`${rating.avg} out of 5 from ${rating.count} ratings`}>{rating.avg.toFixed(1)}<span className="font-medium text-moss-600"> ({rating.count})</span></span>
    </span>
  )
}

/** "You rated 4 stars" for a trip already rated by the person looking. */
export function GivenRating({ stars }) {
  return (
    <span className="inline-flex items-center gap-1.5 text-xs font-semibold text-moss-700">
      <Stars value={stars} size={13} /> You rated {stars} star{stars > 1 ? 's' : ''}
    </span>
  )
}

/** Pick 1 to 5 stars with the mouse, touch or keyboard (arrow keys, Home, End, 1-5). */
export function StarInput({ value, onChange, disabled = false, label = 'Your rating' }) {
  const [hover, setHover] = useState(0)
  const refs = useRef([])
  const shown = hover || value
  const move = (n) => {
    const next = Math.max(1, Math.min(5, n))
    onChange(next)
    refs.current[next - 1]?.focus()
  }
  const onKey = (e) => {
    const keys = { ArrowRight: value + 1, ArrowUp: value + 1, ArrowLeft: (value || 2) - 1, ArrowDown: (value || 2) - 1, Home: 1, End: 5 }
    if (e.key in keys) { e.preventDefault(); move(keys[e.key]) }
    else if (/^[1-5]$/.test(e.key)) { e.preventDefault(); move(Number(e.key)) }
  }
  return (
    <div>
      <div role="radiogroup" aria-label={label} className="flex items-center gap-1" onMouseLeave={() => setHover(0)} onKeyDown={onKey}>
        {[1, 2, 3, 4, 5].map((n) => (
          <button
            key={n}
            ref={(el) => { refs.current[n - 1] = el }}
            type="button"
            role="radio"
            aria-checked={value === n}
            aria-label={`${n} star${n > 1 ? 's' : ''}: ${STAR_WORDS[n]}`}
            tabIndex={value === n || (!value && n === 1) ? 0 : -1}
            disabled={disabled}
            onClick={() => onChange(n)}
            onMouseEnter={() => setHover(n)}
            className="rounded-md p-0.5 transition-transform hover:scale-110 focus-visible:outline-2 disabled:opacity-50"
          >
            <Star fill={n <= shown ? 1 : 0} size={32} />
          </button>
        ))}
        <span className="ml-2 min-w-20 text-sm font-semibold text-moss-800" aria-live="polite">{STAR_WORDS[shown]}</span>
      </div>
    </div>
  )
}
