import { VEHICLES } from '../data/vehicles.js'

// Top-down vehicle pictures, nose pointing up, centred on (0, 0). Four classes, each with its own size and look:
// the sedan is the smallest, then the microbus, the Prado and the long Coaster minibus.
const WHITE = '#fff'

function Sedan({ L, W }) {
  return (
    <g>
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="3.4" fill="var(--color-moss-900)" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-3.2" y="-5.6" width="6.4" height="3.6" rx="1.1" fill="var(--color-moss-200)" />
      <rect x="-3.2" y="2.6" width="6.4" height="2.4" rx="1" fill="var(--color-moss-300)" opacity="0.85" />
    </g>
  )
}

function Microbus({ L, W }) {
  return (
    <g>
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="2.6" fill="var(--color-moss-700)" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-3.9" y="-9.8" width="7.8" height="4.2" rx="1.2" fill="var(--color-moss-200)" />
      <rect x="-3.6" y="-3.6" width="7.2" height="10.2" rx="1.4" fill="var(--color-moss-300)" opacity="0.9" />
      <rect x={-W / 2 + 0.4} y="-4" width="1.1" height="10" rx="0.5" fill="var(--color-sand-300)" />
      <rect x={W / 2 - 1.5} y="-4" width="1.1" height="10" rx="0.5" fill="var(--color-sand-300)" />
    </g>
  )
}

// Noah: a rounded minivan with a sliding door line and a sunroof
function Noah({ L, W }) {
  return (
    <g>
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="4.4" fill="#4d6b4f" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-3.6" y="-8.6" width="7.2" height="3.8" rx="1.4" fill="var(--color-moss-200)" />
      <rect x="-2.8" y="-3" width="5.6" height="7.4" rx="2" fill="var(--color-moss-100)" opacity="0.9" />
      <rect x="-3.4" y="6" width="6.8" height="2.2" rx="1" fill="var(--color-moss-200)" opacity="0.8" />
      <line x1={-W / 2 + 0.7} y1="-2" x2={-W / 2 + 0.7} y2="6" stroke="var(--color-moss-100)" strokeWidth="0.7" />
      <line x1={W / 2 - 0.7} y1="-2" x2={W / 2 - 0.7} y2="6" stroke="var(--color-moss-100)" strokeWidth="0.7" />
    </g>
  )
}

// HiAce: a long square-cornered van with a high flat roof and a row of side windows
function HiAce({ L, W }) {
  const rows = [-6.4, -2.2, 2, 6.2]
  return (
    <g>
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="1.9" fill="#2f4a33" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-4.3" y={-L / 2 + 1.1} width="8.6" height="4" rx="0.9" fill="var(--color-moss-200)" />
      <rect x="-3.7" y="-6.4" width="7.4" height="15.4" rx="1.1" fill="var(--color-moss-100)" opacity="0.85" />
      {rows.map((y) => (
        <g key={y}>
          <rect x={-W / 2 + 0.4} y={y} width="1.1" height="2.6" rx="0.4" fill="var(--color-moss-200)" />
          <rect x={W / 2 - 1.5} y={y} width="1.1" height="2.6" rx="0.4" fill="var(--color-moss-200)" />
        </g>
      ))}
      <rect x="-2" y={L / 2 - 3.4} width="4" height="1.8" rx="0.6" fill="var(--color-sand-300)" />
    </g>
  )
}

function Prado({ L, W }) {
  return (
    <g>
      <circle cx="0" cy={L / 2 + 0.6} r="2.7" fill="var(--color-moss-950)" stroke={WHITE} strokeWidth="1" />
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="3.8" fill="var(--color-moss-950)" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-4.2" y="-8.6" width="8.4" height="4" rx="1.4" fill="var(--color-moss-200)" />
      <rect x="-3.7" y="-3" width="7.4" height="9.6" rx="1.6" fill="var(--color-moss-800)" />
      <line x1="-3.8" y1="-2.6" x2="-3.8" y2="6.4" stroke="var(--color-sand-300)" strokeWidth="0.8" />
      <line x1="3.8" y1="-2.6" x2="3.8" y2="6.4" stroke="var(--color-sand-300)" strokeWidth="0.8" />
      <rect x="-3.6" y="8" width="7.2" height="2.2" rx="1" fill="var(--color-moss-300)" opacity="0.8" />
    </g>
  )
}

function Coaster({ L, W }) {
  const windows = [-9.2, -4.8, -0.4, 4, 8.4]
  return (
    <g>
      <rect x={-W / 2} y={-L / 2} width={W} height={L} rx="2.8" fill="var(--color-sand-700)" stroke={WHITE} strokeWidth="1.2" />
      <rect x="-4.6" y={-L / 2 + 1.4} width="9.2" height="3.8" rx="1.2" fill="var(--color-moss-100)" />
      <rect x="-2.6" y="-9.8" width="5.2" height="24.2" rx="1.4" fill="var(--color-sand-300)" opacity="0.75" />
      {windows.map((y) => (
        <g key={y}>
          <rect x={-W / 2 + 0.5} y={y} width="1.6" height="3" rx="0.6" fill="var(--color-moss-100)" />
          <rect x={W / 2 - 2.1} y={y} width="1.6" height="3" rx="0.6" fill="var(--color-moss-100)" />
        </g>
      ))}
    </g>
  )
}

const SHAPES = { sedan: Sedan, microbus: Microbus, noah: Noah, hiace: HiAce, suv: Prado, coaster: Coaster }

/** A vehicle picture. `x`, `y` and `angle` (degrees, 0 = up) place it; leave them out to draw it at the origin. */
export default function Vehicle({ category, x = 0, y = 0, angle = 0, scale = 1, opacity = 1 }) {
  const v = VEHICLES[category]
  const Shape = SHAPES[category]
  return (
    <g transform={`translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${angle.toFixed(1)}) scale(${scale})`} opacity={opacity}>
      <Shape L={v.length} W={v.width} />
    </g>
  )
}
