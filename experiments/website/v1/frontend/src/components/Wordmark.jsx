import { useLayoutEffect, useRef } from 'react'

// Hero wordmark. "HiWay" is text in dull green; the final "S" is a black road-shaped S that never moves, as tall
// as the H, with a road as thick as the H's first bar. Every cycle the upper end of the S grows a road: it makes
// a full round loop (like a roundabout), runs straight to the left above the word, and comes down onto the top of the
// H's first bar, flush with it. Location pins mark the foot of the H and the tail of the S. At the crossing the straight run is a bridge over the road that drops
// into the S: the dashes of the lower road go underneath, and the car passes under it. A car starts at the foot of the H, drives
// up the bar, along the road and into the S, stops for two seconds at each of four points on the way (one near the H,
// one in the middle of the straight run, one on top of the loop, one in the middle of the S), and ends at
// the pin on the S's tail. Then the road withdraws into the S. (A hero-only effect; it is not part of the logo.)
//
// The word is always laid out at one fixed size (DESIGN px) and the whole thing is scaled down with a CSS transform to
// the size the page wants. Text drawn at small sizes is positioned a little differently by the browser (hinting, rounding),
// which showed as a 2 px step between the road and the H; with one layout size, the road, the S and the H stay exactly
// in proportion at every screen size.

const DESIGN = 200 // the font size the wordmark is laid out at (px); the page scales it
const CYCLE = 34 // seconds for the whole loop (the CSS keyframes in index.css are written for this)
const CAR_FROM = 4.8 // when the car leaves the foot of the H
const DRIVE = 15 // seconds the car spends moving (the rest is its two 2-second stops)
const STOP = 2 // seconds at each point on the road

// the S as one centre line in a 60 x 100 box (cubic Bezier segments); it starts at its upper end and ends at its tail
const S_START = [52, 7]
const S_CURVES = [
  [[46, 7], [38, 6], [30, 6]],
  [[18, 6], [10, 14], [10, 26]],
  [[10, 38], [22, 44], [30, 48]], // ends in the middle of the S: the last stop
  [[40, 53], [52, 58], [52, 72]],
  [[52, 86], [42, 94], [30, 94]],
  [[22, 94], [12, 92], [6, 90]],
]
const S_END = [6, 90]
const S_MID = [30, 48]

// What the H looks like in the font, as fractions of the font size: found by drawing it on a canvas
function measureH(el) {
  const cs = getComputedStyle(el)
  const fallback = { cap: 0.7, stem: 0.17, left: 0.05 }
  try {
    const N = 320
    const cv = document.createElement('canvas')
    cv.width = N
    cv.height = N
    const g = cv.getContext('2d', { willReadFrequently: true })
    g.font = `${cs.fontWeight} 200px ${cs.fontFamily}`
    g.fillStyle = '#000'
    g.fillText('H', 40, 260)
    const { data } = g.getImageData(0, 0, N, N)
    const ink = (x, y) => data[(y * N + x) * 4 + 3] > 128
    let top = -1
    let bottom = -1
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) if (ink(x, y)) { if (top < 0) top = y; bottom = y }
    if (top < 0) return fallback
    const yRow = Math.round(bottom - (bottom - top) * 0.15) // the legs, below the crossbar
    let x0 = -1
    let x1 = -1
    for (let x = 0; x < N; x++) if (ink(x, yRow)) { x0 = x; while (x < N && ink(x, yRow)) x++; x1 = x; break }
    if (x0 < 0) return fallback
    return { cap: (260 - top) / 200, stem: (x1 - x0) / 200, left: (x0 - 40) / 200 }
  } catch {
    return fallback
  }
}

const pathLength = (d) => {
  const p = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  p.setAttribute('d', d)
  return p.getTotalLength()
}
const f = (v) => v.toFixed(1)

// a location pin whose tip is at its left/top position (set by the component above)
const Pin = ({ cls, small }) => (
  <svg className={`wm-pin ${cls} ${small ? 'wm-pin-small' : ''}`} viewBox="0 0 20 28" aria-hidden="true">
    <path d="M10 27C10 27 2 17.5 2 10a8 8 0 1 1 16 0C18 17.5 10 27 10 27Z" strokeWidth="1.4" />
    <circle cx="10" cy="10" r="3.2" fill="#fff" />
  </svg>
)

export default function Wordmark() {
  const frame = useRef(null)
  const root = useRef(null)
  const slot = useRef(null)
  const base = useRef(null)
  const car = useRef(null) // the car while it is on the lower road (drawn under the bridge)
  const carTop = useRef(null) // the same car while it is on the bridge road (drawn above it)
  const carAnim = useRef([])

  // Everything is placed from measurements of the real text, so the road lands exactly on the H.
  useLayoutEffect(() => {
    const el = root.current
    const fr = frame.current
    const s = slot.current
    const c = car.current
    const ct = carTop.current
    if (!el || !fr || !s || !c || !ct || !base.current) return undefined
    const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    // the size the page wants (the same rule as before: 11% of the width, between 3.9 rem and 7.6 rem), as a scale
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
    const applyScale = () => {
      const target = Math.min(7.6 * rem, Math.max(3.9 * rem, window.innerWidth * 0.11))
      const sc = target / DESIGN
      el.style.transform = `scale(${sc})`
      fr.style.width = `${(el.offsetWidth * sc).toFixed(1)}px`
      fr.style.height = `${(el.offsetHeight * sc).toFixed(1)}px`
    }
    const place = () => {
      const fs = parseFloat(getComputedStyle(el).fontSize) // always DESIGN
      const H = measureH(el)
      const sw = H.stem * fs // the road is as thick as the H's first bar
      const wordEl = base.current.offsetParent // the word: base.offsetTop is measured from it
      const baseY = base.current.offsetTop + wordEl.offsetTop // where the letters stand, from the top of the wordmark
      const capY = baseY - H.cap * fs // the top of the H
      const x0 = (H.left + H.stem / 2) * fs // the middle of the H's first bar

      // the S: as tall as the H (its outer edge, road thickness included), standing on the same line
      const sh = (H.cap * fs - sw) / 0.88 // the centre line fills 88% of the box height
      const swd = sh * 0.8
      el.style.setProperty('--wm-sw', `${sw.toFixed(1)}px`)
      el.style.setProperty('--wm-slot-h', `${sh.toFixed(1)}px`)
      el.style.setProperty('--wm-slot-w', `${swd.toFixed(1)}px`)
      const slotBottom = baseY - sw / 2 + 0.06 * sh
      el.style.setProperty('--wm-slot-mb', `${(el.offsetHeight - slotBottom).toFixed(1)}px`)

      // the S is drawn in pixels (its svg box is as big as its slot), so that its stroke can scale with everything else
      const [kx, ky] = [swd / 60, sh / 100]
      const toPx = ([x, y]) => [s.offsetLeft + x * kx, s.offsetTop + y * ky]
      const local = ([x, y]) => `${f(x * kx)} ${f(y * ky)}`
      const sd = `M${local(S_START)} ${S_CURVES.map((cv) => 'C' + cv.map(local).join(' ')).join(' ')}`
      const sSvg = s.querySelector('svg')
      sSvg.setAttribute('viewBox', `0 0 ${f(swd)} ${f(sh)}`)
      sSvg.querySelectorAll('path').forEach((n) => n.setAttribute('d', sd))
      const [sx, sy] = toPx(S_START)
      const R = fs * 0.25 // the round loop above the S, like the picture: a circle the road drives round
      const rc = fs * 0.22 // the rounded corner above the H
      const rho = fs * 0.14 // the rounded corner where the road drops into the S
      const lane = sw / 2 + fs * 0.04 + 2 * R // the straight run of the road: the loop sits above it
      const xv = sx + rho // where the road comes down to the S: it crosses the straight run on the way
      const cx = xv + R // the loop's centre line
      const runL = xv - (x0 + rc) // the straight run between the corner above the H and the loop
      const xA = x0 + rc + runL * 0.16 // first stop: on the straight run, near the H
      const xB = x0 + rc + runL * 0.58 // second stop: further along the straight run

      // the road from the top of the H to the S, then the S itself: pieces, so that their lengths can be measured
      const up = `M${f(x0)} ${f(capY)} L${f(x0)} ${f(lane + rc)} A${f(rc)} ${f(rc)} 0 0 1 ${f(x0 + rc)} ${f(lane)}`
      // along the straight run to the loop, three quarters of a circle (over the top, down its left side), then straight
      // down across the straight run and a quarter turn into the upper end of the S
      const road = `${up} L${f(cx)} ${f(lane)} A${f(R)} ${f(R)} 0 1 0 ${f(xv)} ${f(lane - R)} L${f(xv)} ${f(sy - rho)} A${f(rho)} ${f(rho)} 0 0 1 ${f(sx)} ${f(sy)}`
      const curves = (n) => S_CURVES.slice(0, n).map((cv) => 'C' + cv.map((p) => toPx(p).map(f).join(' ')).join(' ')).join(' ')
      const lead = `M${f(x0)} ${f(baseY)} L${f(x0)} ${f(capY)}` // the car's climb up the H
      const tail = (d) => d.slice(d.indexOf('L', 2)) // the same road without its own start
      const whole = `${lead} ${tail(road)} ${curves(6)}`
      const total = pathLength(whole)
      const toRun = (x) => pathLength(`${lead} ${tail(up)} L${f(x)} ${f(lane)}`)
      const toLoopTop = pathLength(`${lead} ${tail(up)} L${f(cx)} ${f(lane)} A${f(R)} ${f(R)} 0 0 0 ${f(cx)} ${f(lane - 2 * R)}`) // third stop: top of the loop
      const toSMid = pathLength(`${lead} ${tail(road)} ${curves(3)}`) // fourth stop: the middle of the S
      const stops = [toRun(xA), toRun(xB), toLoopTop, toSMid]

      // what is drawn runs a little into the H's bar (behind the letters, so the bar keeps its full height) and into the S,
      // so that there is no hairline between them
      const dip = Math.max(2, fs * 0.03)
      const drawn = `M${f(x0)} ${f(capY + dip)} ${road.slice(road.indexOf('L'))} L${f(sx - dip)} ${f(sy)}`
      el.querySelectorAll('.wm-ext, .wm-extdash').forEach((n) => n.setAttribute('d', drawn))
      el.querySelectorAll('.wm-over, .wm-over2').forEach((n) => n.setAttribute('viewBox', `0 0 ${el.offsetWidth} ${el.offsetHeight}`))
      applyScale()
      // the bridge: the square of the straight run where the road coming down to the S passes under it
      const set = (cls, attrs) => Object.entries(attrs).forEach(([k, v]) => el.querySelector(cls).setAttribute(k, typeof v === 'number' ? f(v) : v))
      const [bx0, bx1] = [xv - sw / 2, xv + sw / 2]
      set('.wm-br-top', { x: bx0 - 1, y: lane - sw / 2, width: sw + 2, height: sw })
      set('.wm-br-edge1', { x1: bx0, x2: bx1, y1: lane - sw / 2, y2: lane - sw / 2 })
      set('.wm-br-edge2', { x1: bx0, x2: bx1, y1: lane + sw / 2, y2: lane + sw / 2 })
      set('.wm-br-dash', { x1: bx0 - 1, x2: bx1 + 1, y1: lane, y2: lane })
      const shade = Math.max(4, sw * 0.5)
      set('.wm-br-sh1', { x: bx0, y: lane - sw / 2 - shade, width: sw, height: shade })
      set('.wm-br-sh2', { x: bx0, y: lane + sw / 2, width: sw, height: shade })
      const pin = (cls, [px, py]) => {
        const n = el.querySelector(cls)
        n.style.left = `${f(px)}px`
        n.style.top = `${f(py)}px`
      }
      pin('.wm-pin-h', [x0, baseY])
      pin('.wm-pin-s', toPx(S_END))
      pin('.wm-pin-m1', [xA, lane])
      pin('.wm-pin-m2', [xB, lane])
      pin('.wm-pin-m3', [cx, lane - 2 * R])
      pin('.wm-pin-m4', toPx(S_MID))

      // the car: climbs the first bar of the H, drives the road, stops two seconds at each of two points
      c.style.offsetPath = `path('${whole}')`
      ct.style.offsetPath = `path('${whole}')`
      if (reduce || !c.animate) return
      const keep = carAnim.current[0]?.currentTime ?? 0
      carAnim.current.forEach((a) => a.cancel())
      const v = total / DRIVE // pixels per second
      // [time, length along the road, opacity, easing]
      const keys = [[0, 0, 0], [CAR_FROM - 0.1, 0, 0], [CAR_FROM, 0, 1, 'ease-in-out']]
      let t = CAR_FROM
      let last = 0
      let swap = 0 // when the car changes layer: in the middle of its stop on top of the loop, where nothing overlaps
      stops.forEach((len, i) => {
        t += (len - last) / v
        keys.push([t, len, 1], [t + STOP, len, 1, 'ease-in-out']) // arrive, wait two seconds, go on
        if (i === 2) swap = t + STOP / 2
        t += STOP
        last = len
      })
      t += (total - last) / v
      keys.push([t, total, 1], [t + 1.4, total, 1], [t + 2.1, total, 0], [CYCLE, total, 0])
      keys.push([swap, stops[2], 1], [swap + 0.02, stops[2], 1])
      keys.sort((a, b) => a[0] - b[0])
      // on the way out the car is on the bridge road (above the bridge); after the loop it is on the road below
      const frames = (above) =>
        keys.map(([tt, len, op, easing]) => ({
          offset: Math.min(1, tt / CYCLE),
          offsetDistance: `${(len / total) * 100}%`,
          opacity: op * ((tt <= swap) === above ? 1 : 0),
          ...(easing ? { easing } : {}),
        }))
      const opts = { duration: CYCLE * 1000, iterations: Infinity }
      carAnim.current = [ct.animate(frames(true), opts), c.animate(frames(false), opts)]
      carAnim.current.forEach((a) => { a.currentTime = keep })
    }
    place()
    const ro = new ResizeObserver(place)
    ro.observe(el)
    window.addEventListener('resize', applyScale)
    document.fonts?.load('800 100px "Bricolage Grotesque"').then(place).catch(() => {})
    return () => {
      ro.disconnect()
      window.removeEventListener('resize', applyScale)
      carAnim.current.forEach((a) => a.cancel())
    }
  }, [])

  return (
    <div className="wm-frame" ref={frame}>
    <h1 className="wordmark" aria-label="HiWayS" ref={root}>
      <span className="wm-word" aria-hidden="true">HiWay<span className="wm-base" ref={base} /></span>
      <span className="wm-slot" ref={slot} aria-hidden="true">
        <svg className="wm-s" viewBox="0 0 60 100">
          <path className="wm-road" d="M0 0" />
          <path className="wm-dash" d="M0 0" />
        </svg>
      </span>
      {/* the road that grows from the S to the H */}
      <svg className="wm-over" aria-hidden="true">
        <path className="wm-ext" pathLength="1" d="M0 0" />
        <path className="wm-extdash" d="M0 0" />
      </svg>
      <Pin cls="wm-pin-h" />
      <Pin cls="wm-pin-s" />
      <Pin cls="wm-pin-m1" small />
      <Pin cls="wm-pin-m2" small />
      <Pin cls="wm-pin-m3" small />
      <Pin cls="wm-pin-m4" small />
      <svg className="wm-car" style={{ zIndex: 2 }} viewBox="-5 -9 10 18" aria-hidden="true" ref={car}>
        <rect x="-3.6" y="-8" width="7.2" height="16" rx="2.4" fill="#fff" stroke="var(--color-moss-700)" strokeWidth="0.9" />
        <rect x="-2.6" y="-4.6" width="5.2" height="3.4" rx="0.9" fill="var(--color-moss-600)" />
        <rect x="-2.6" y="2" width="5.2" height="2.4" rx="0.8" fill="var(--color-moss-600)" opacity="0.8" />
      </svg>
      {/* the bridge: the straight run passes over the road that comes down into the S */}
      <svg className="wm-over2" style={{ zIndex: 3 }} aria-hidden="true">
        <defs>
          <linearGradient id="wm-sh-a" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#000" stopOpacity="0" /><stop offset="1" stopColor="#000" stopOpacity="0.5" /></linearGradient>
          <linearGradient id="wm-sh-b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#000" stopOpacity="0.5" /><stop offset="1" stopColor="#000" stopOpacity="0" /></linearGradient>
        </defs>
        <g className="wm-bridge">
          <rect className="wm-br-sh1" fill="url(#wm-sh-a)" />
          <rect className="wm-br-sh2" fill="url(#wm-sh-b)" />
          <rect className="wm-br-top" />
          <line className="wm-br-edge1" />
          <line className="wm-br-edge2" />
          <line className="wm-br-dash" />
        </g>
      </svg>
      <svg className="wm-car" style={{ zIndex: 4 }} viewBox="-5 -9 10 18" aria-hidden="true" ref={carTop}>
        <rect x="-3.6" y="-8" width="7.2" height="16" rx="2.4" fill="#fff" stroke="var(--color-moss-700)" strokeWidth="0.9" />
        <rect x="-2.6" y="-4.6" width="5.2" height="3.4" rx="0.9" fill="var(--color-moss-600)" />
        <rect x="-2.6" y="2" width="5.2" height="2.4" rx="0.8" fill="var(--color-moss-600)" opacity="0.8" />
      </svg>
    </h1>
    </div>
  )
}
