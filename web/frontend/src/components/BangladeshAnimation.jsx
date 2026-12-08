import { useEffect, useMemo, useRef, useState } from 'react'
import { GEO_CREDIT } from '../data/bangladeshGeo.js'
import { VIEW } from '../data/bangladesh.js'
import { NODE } from '../data/network.js'
import { CARS, DURATION, REQUESTS } from '../data/scenario.js'
import { VEHICLES } from '../data/vehicles.js'
import { DT, STATE, simulate } from '../sim/simulate.js'
import BdMap from './BdMap'
import Vehicle from './Vehicle'

// ---------------------------------------------------------------------------
// The hero animation: ten HiWayS vehicles (4 sedans, 3 microbuses, 2 Prados and a Coaster minibus) work the
// roads of Bangladesh. Riders ask for rides, each vehicle takes a rider only if it is on its route (cars heading
// home empty accept a bigger detour because they need the fare), and when a trip ends the vehicle looks for the
// next one. The story is simulated once (sim/simulate.js) and this file only plays the recording back.
// ---------------------------------------------------------------------------

const SIM = simulate({ cars: CARS, requests: REQUESTS, duration: DURATION })
const CAR_META = Object.fromEntries(CARS.map((c) => [c.id, c]))
const LOOP = DURATION
const money = (n) => `৳${Math.round(n).toLocaleString('en-US')}`
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v))
const lookOf = (c) => c.model ?? c.category
const carName = (id) => `${VEHICLES[lookOf(CAR_META[id])].label} ${id.slice(1)}`

// counters for the strip under the map
const times = (type) => SIM.events.filter((e) => e.type === type).map((e) => e.t).sort((a, b) => a - b)
const DROPS = times('drop')
const ACCEPTS = times('accept')
const DECLINES = times('decline')
const countUpTo = (arr, t) => {
  let n = 0
  while (n < arr.length && arr[n] <= t) n++
  return n
}

function carAt(car, t) {
  const i = Math.min(SIM.steps - 2, Math.max(0, Math.floor(t / DT)))
  const u = clamp((t - i * DT) / DT)
  const f = car.frames
  const a = i * 5
  const b = a + 5
  let da = ((f[b + 2] - f[a + 2] + 540) % 360) - 180
  return {
    x: f[a] + (f[b] - f[a]) * u,
    y: f[a + 1] + (f[b + 1] - f[a + 1]) * u,
    angle: f[a + 2] + da * u,
    load: f[a + 3],
    state: f[a + 4],
    step: i,
  }
}

// the part of the car's plan that is still ahead of it
function routeAhead(car, step) {
  const plan = car.plans[car.planOf[step]]
  if (!plan || plan.total < 0.5) return ''
  const s = car.sOf[step]
  if (s >= plan.total - 0.2) return ''
  let k = 1
  while (k < plan.kmCum.length - 1 && plan.kmCum[k] <= s) k++
  const seg = plan.kmCum[k] - plan.kmCum[k - 1] || 1
  const u = clamp((s - plan.kmCum[k - 1]) / seg)
  const [x0, y0] = plan.pts[k - 1]
  const [x1, y1] = plan.pts[k]
  let d = `M${(x0 + (x1 - x0) * u).toFixed(1)} ${(y0 + (y1 - y0) * u).toFixed(1)}`
  for (let j = k; j < plan.pts.length; j++) d += `L${plan.pts[j][0].toFixed(1)} ${plan.pts[j][1].toFixed(1)}`
  return d
}

// ---------------------------------------------------------------------------- chips (little speech labels)

const TONES = {
  offer: { bg: 'var(--color-moss-50)', border: 'var(--color-moss-400)', fg: 'var(--color-moss-900)' },
  accept: { bg: 'var(--color-moss-700)', border: 'var(--color-moss-700)', fg: '#fff' },
  home: { bg: 'var(--color-sand-100)', border: 'var(--color-sand-500)', fg: 'var(--color-sand-700)' },
  decline: { bg: 'var(--color-clay-100)', border: 'var(--color-clay-500)', fg: 'var(--color-clay-500)' },
  done: { bg: 'var(--color-moss-950)', border: 'var(--color-moss-950)', fg: '#fff' },
}

function describe(r) {
  const car = r.car ? CAR_META[r.car] : null
  const km = r.detour !== null && r.detour !== undefined ? Math.round(r.detour) : 0
  if (r.state === 'declined') {
    return r.decline === 'none'
      ? { title: 'No vehicle free for it', sub: `Needs a ${VEHICLES[r.category].label.toLowerCase()} with ${r.seats} seats`, tone: 'decline' }
      : { title: `${carName(r.car)}: too far`, sub: `Off its route: +${km} km (limit ${Math.round(r.limit)} km)`, tone: 'decline' }
  }
  if (car?.role === 'return' && km > 14) return { title: `${carName(r.car)} accepts`, sub: `Heading home: a +${km} km detour is worth the fare`, tone: 'home' }
  if (r.ext > 1) return { title: `${carName(r.car)} accepts`, sub: 'Goes further: the first rider gets off first', tone: 'accept' }
  return { title: `${carName(r.car)} accepts`, sub: km <= 1 ? 'On its route, no detour' : `On its way: +${km} km`, tone: 'accept' }
}

function chipSize(c) {
  return { w: Math.max(c.title.length * 5.5, c.sub.length * 4.55) + 16, h: 29 }
}

function layout(chips) {
  const placed = []
  const gap = 9
  const slots = [[0, -1], [1, 0], [-1, 0], [0, 1], [1, -1], [-1, -1], [1, 1], [-1, 1]]
  const hit = (a, b) => a.x < b.x + b.w + 3 && a.x + a.w + 3 > b.x && a.y < b.y + b.h + 3 && a.y + a.h + 3 > b.y
  return chips.map((c) => {
    const { w, h } = chipSize(c)
    let best = null
    for (const [dx, dy] of slots) {
      const x = clamp(c.at[0] + (dx < 0 ? -w - gap : dx > 0 ? gap : -w / 2), 3, VIEW.width - w - 3)
      const y = clamp(c.at[1] + (dy < 0 ? -h - gap : dy > 0 ? gap : -h / 2), 3, VIEW.height - h - 3)
      const rect = { x, y, w, h }
      if (!placed.some((p) => hit(rect, p))) { best = rect; break }
    }
    best = best || { x: clamp(c.at[0] - w / 2, 3, VIEW.width - w - 3), y: clamp(c.at[1] - h - gap, 3, VIEW.height - h - 3), w, h }
    placed.push(best)
    return { ...c, ...best }
  })
}

function Chip({ c }) {
  const tone = TONES[c.tone]
  return (
    <g opacity={c.opacity} style={{ pointerEvents: 'none' }}>
      <rect x={c.x} y={c.y} width={c.w} height={c.h} rx="8" fill={tone.bg} stroke={tone.border} strokeWidth="1" />
      <text x={c.x + 8} y={c.y + 12} fontSize="8.4" fontWeight="700" fill={tone.fg}>{c.title}</text>
      <text x={c.x + 8} y={c.y + 23} fontSize="6.9" fontWeight="500" fill={tone.fg} opacity="0.82">{c.sub}</text>
    </g>
  )
}

function buildChips(t) {
  const list = []
  for (const r of SIM.requests) {
    if (r.ta === null || t < r.ta) continue
    const veh = VEHICLES[r.category]
    const route = `${NODE[r.pick].name} → ${NODE[r.drop].name}`
    const fade = (a, b) => Math.min(1, (t - a) / 0.25, (b - t) / 0.3)
    if (t < r.td) list.push({ key: `${r.id}-a`, at: r.pickPx, start: r.ta, opacity: fade(r.ta, r.td + 0.3), tone: 'offer', title: route, sub: `${veh.label} · ${r.seats} seat${r.seats > 1 ? 's' : ''} · ${money(r.fare)}` })
    else if (t < r.td + 3) list.push({ key: `${r.id}-d`, at: r.pickPx, start: r.td, opacity: fade(r.td, r.td + 3), ...describe(r) })
    if (r.tdrop !== null && t >= r.tdrop && t < r.tdrop + 1.8) list.push({ key: `${r.id}-x`, at: r.dropPx, start: r.tdrop, opacity: fade(r.tdrop, r.tdrop + 1.8), tone: 'done', title: `Arrived ${NODE[r.drop].name}`, sub: `${money(r.fare)} · ${carName(r.car)}` })
  }
  return layout(list.sort((a, b) => a.start - b.start).slice(-7))
}

// ---------------------------------------------------------------------------- pins for riders

function RiderPin({ r, t, carPos }) {
  if (r.ta === null || t < r.ta) return null
  const accepted = r.state === 'assigned'
  const end = accepted ? (r.tp ?? Infinity) : r.td + 3.4
  if (t >= end) return null
  const deciding = t < r.td
  const fade = accepted ? clamp((end - t) / 0.4) : clamp((end - t) / 0.8)
  const [x, y] = r.pickPx
  const color = deciding ? 'var(--color-sand-500)' : accepted ? 'var(--color-moss-600)' : 'var(--color-clay-500)'
  const phase = ((t - r.ta) % 1.3) / 1.3
  // a signal travels from the rider to the vehicle that answers
  const signal = r.td !== null && t >= r.td && t < r.td + 1.1 && carPos
  const u = signal ? clamp((t - r.td) / 0.9) : 0
  return (
    <g opacity={fade}>
      {deciding && (
        <>
          <circle cx={x} cy={y} r={5 + phase * 22} fill="none" stroke="var(--color-sand-500)" strokeWidth="1.4" opacity={(1 - phase) * 0.8} />
          <circle cx={x} cy={y} r={5 + ((phase + 0.5) % 1) * 22} fill="none" stroke="var(--color-sand-500)" strokeWidth="1" opacity={(1 - ((phase + 0.5) % 1)) * 0.5} />
        </>
      )}
      {signal && (
        <>
          <line x1={x} y1={y} x2={x + (carPos.x - x) * u} y2={y + (carPos.y - y) * u} stroke={accepted ? 'var(--color-moss-700)' : 'var(--color-clay-500)'} strokeWidth="1.3" strokeDasharray="3 3" />
          <circle cx={x + (carPos.x - x) * u} cy={y + (carPos.y - y) * u} r="2.4" fill={accepted ? 'var(--color-moss-700)' : 'var(--color-clay-500)'} />
        </>
      )}
      <circle cx={x} cy={y} r="5.6" fill={color} stroke="#fff" strokeWidth="1.8" />
      {!deciding && !accepted ? (
        <path d={`M${x - 2} ${y - 2}L${x + 2} ${y + 2}M${x + 2} ${y - 2}L${x - 2} ${y + 2}`} stroke="#fff" strokeWidth="1.5" strokeLinecap="round" />
      ) : (
        <text x={x} y={y + 2.6} textAnchor="middle" fontSize="7" fontWeight="800" fill="#fff">{r.seats > 1 ? r.seats : ''}</text>
      )}
    </g>
  )
}

// ---------------------------------------------------------------------------- the animation

export default function BangladeshAnimation() {
  const [t, setT] = useState(0)
  const reduced = useRef(false)

  useEffect(() => {
    reduced.current = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    // ?animt=48 freezes the animation at that second (handy for looking at one moment)
    const frozen = parseFloat(new URLSearchParams(window.location.search).get('animt'))
    if (Number.isFinite(frozen)) { setT(clamp(frozen, 0, LOOP - 0.2)); return undefined }
    if (reduced.current) { setT(46); return undefined }
    let raf
    let last = 0
    const start = performance.now()
    const tick = (now) => {
      if (now - last > 33) { setT(((now - start) / 1000) % LOOP); last = now }
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [])

  const global = Math.min(clamp(t / 0.8), clamp((LOOP - t) / 1.4))
  const frame = useMemo(() => SIM.cars.map((c) => ({ c, p: carAt(c, t) })), [t])
  const carById = Object.fromEntries(frame.map(({ c, p }) => [c.id, p]))
  const chips = useMemo(() => buildChips(t), [t])

  const drops = countUpTo(DROPS, t)
  const accepted = countUpTo(ACCEPTS, t)
  const declined = countUpTo(DECLINES, t)

  return (
    <div className="relative">
      {/* Two stacked SVGs: the detailed map never changes, so the browser paints it once and keeps it as its own layer;
          only the small overlay with vehicles and labels is repainted on every frame. */}
      <div className="relative w-full select-none overflow-hidden rounded-3xl" style={{ aspectRatio: `${VIEW.width} / ${VIEW.height}` }}>
        <svg viewBox={`0 0 ${VIEW.width} ${VIEW.height}`} className="absolute inset-0 h-full w-full" aria-hidden="true">
          <BdMap />
        </svg>
        <svg viewBox={`0 0 ${VIEW.width} ${VIEW.height}`} className="absolute inset-0 h-full w-full" role="img"
          aria-label="Animation of ten HiWayS vehicles taking ride requests along the roads of Bangladesh. Each takes riders who are on its route and declines riders too far from it.">
        <g opacity={global}>
          {/* the road each vehicle is following */}
          {frame.map(({ c, p }) => {
            const d = routeAhead(c, p.step)
            if (!d || p.state === STATE.idle) return null
            const home = p.state === STATE.home
            return (
              <path key={c.id} d={d} fill="none" stroke={home ? 'var(--color-sand-500)' : 'var(--color-moss-800)'} strokeWidth={home ? 1.7 : 2.1}
                strokeDasharray={home ? '2 4' : '5 4'} strokeLinecap="round" strokeLinejoin="round" opacity="0.75" />
            )
          })}

          {SIM.requests.map((r) => <RiderPin key={r.id} r={r} t={t} carPos={r.car ? carById[r.car] : null} />)}

          {/* the vehicles */}
          {frame.map(({ c, p }) => {
            const v = VEHICLES[c.look]
            const idle = p.state === STATE.idle
            const ring = (t * 0.9 + c.idx * 0.37) % 1
            return (
              <g key={c.id}>
                {idle && <circle cx={p.x} cy={p.y} r={v.length / 2 + 2 + ring * 10} fill="none" stroke="var(--color-sand-500)" strokeWidth="1.3" opacity={(1 - ring) * 0.85} />}
                <Vehicle category={c.look} x={p.x} y={p.y} angle={p.angle} />
                <text x={p.x} y={p.y + v.length / 2 + 8.5} textAnchor="middle" fontSize="6.6" fontWeight="800" fill="var(--color-moss-900)" stroke="#fff" strokeWidth="2.2" paintOrder="stroke">{c.id.slice(1)}</text>
                {p.load > 0 && (
                  <g transform={`translate(${(p.x + v.width / 2 + 5).toFixed(1)} ${(p.y - v.length / 2 - 1).toFixed(1)})`}>
                    <circle r="6" fill="var(--color-moss-800)" stroke="#fff" strokeWidth="1.5" />
                    <text y="2.4" textAnchor="middle" fontSize="6.8" fontWeight="800" fill="#fff">{Math.round(p.load)}</text>
                  </g>
                )}
                {p.state === STATE.home && (
                  <g transform={`translate(${(p.x - v.width / 2 - 6).toFixed(1)} ${(p.y - v.length / 2 - 2).toFixed(1)})`}>
                    <path d="M-4 0L0 -4L4 0V4H-4Z" fill="var(--color-sand-500)" stroke="#fff" strokeWidth="1.1" strokeLinejoin="round" />
                  </g>
                )}
              </g>
            )
          })}

          {chips.map((c) => <Chip key={c.key} c={c} />)}
        </g>
      </svg>
      </div>

      {/* legend and live numbers */}
      <div className="mt-3 rounded-2xl border border-moss-100 bg-white px-4 py-3 card-shadow">
        <ul className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2" aria-label="Vehicles in the animation">
          {Object.entries(VEHICLES).map(([key, v]) => (
            <li key={key} className="flex items-center gap-2 text-[11px] font-semibold text-moss-800">
              <svg viewBox="-9 -19 18 38" width="14" height="30" aria-hidden="true"><Vehicle category={key} scale={key === 'coaster' ? 0.78 : 1} /></svg>
              <span>{v.label} <span className="font-medium text-moss-500">{v.seats} seats × {CARS.filter((c) => lookOf(c) === key).length}</span></span>
            </li>
          ))}
        </ul>
        <ul className="mt-2.5 flex flex-wrap items-center justify-center gap-x-4 gap-y-1.5 border-t border-moss-100 pt-2.5 text-[11px] font-medium text-moss-700">
          <li className="flex items-center gap-1.5"><span className="h-2.5 w-2.5 rounded-full bg-sand-500" />Rider asking</li>
          <li className="flex items-center gap-1.5"><span className="h-2.5 w-2.5 rounded-full bg-moss-600" />Accepted: on its route</li>
          <li className="flex items-center gap-1.5"><span className="h-2.5 w-2.5 rounded-full bg-clay-500" />Not taken: too far from its route</li>
          <li className="flex items-center gap-1.5"><svg viewBox="-5 -5 10 10" width="10" height="10" aria-hidden="true"><path d="M-4 0L0 -4L4 0V4H-4Z" fill="var(--color-sand-500)" /></svg>Heading home</li>
        </ul>
        <dl className="mt-2.5 grid grid-cols-3 gap-2 border-t border-moss-100 pt-2.5 text-center">
          {[['Trips completed', drops], ['Riders matched', accepted], ['Too far, not taken', declined]].map(([label, n]) => (
            <div key={label}>
              <dd className="text-lg font-extrabold leading-none tabular-nums text-moss-900">{n}</dd>
              <dt className="mt-1 text-[10px] font-semibold text-moss-600">{label}</dt>
            </div>
          ))}
        </dl>
      </div>
      <p className="mt-1.5 text-center text-[10px] text-moss-500">{GEO_CREDIT}</p>
    </div>
  )
}
