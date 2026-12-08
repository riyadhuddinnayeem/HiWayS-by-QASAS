// A small deterministic simulation of cars, riders and the accept / decline rules.
// It runs once, produces a recording, and the animation just plays the recording back.
// No React in here, so it can be checked from the command line (scripts/check-simulation.mjs).
import { NODE, DIST, NEXT, hop, pointOnHop, pathNodes } from '../data/network.js'
import { VEHICLES, fareFor } from '../data/vehicles.js'

export const DT = 0.1 // seconds per step
const DWELL = 1.4 // seconds a car stops to pick up or drop off
const DECIDE_AFTER = 1.0 // seconds between a request appearing and the answer
const IDLE_REACH_KM = 120 // a waiting car drives this far to reach a pickup
const MAX_EXTENSION_KM = 170 // how far beyond its last stop a busy car will carry someone

const STATE = { idle: 0, trip: 1, pickup: 2, home: 3 }
export { STATE }

/**
 * Rule used by every car: how many WASTED kilometres would taking this rider add to the route?
 *   - a rider on the way costs ~0
 *   - a rider who wants to go beyond the car's last stop costs ~0 (that is just a longer trip, and it is paid)
 *   - a rider off the highway costs the whole trip out and back
 *   - a car with no riders and no plans (waiting) counts the empty drive to the pickup
 * A car accepts when the wasted km are within its limit:
 *   - cars working normally: a small detour (default 14 km)
 *   - cars heading home empty: a bigger one (default 55 km), because they need the fare
 *   - a waiting car: it will drive up to 120 km to reach a pickup
 */
function nodeOf(car) {
  return car.edge ? car.edge.to : car.node
}

function routeLength(start, stops) {
  let at = start
  let km = 0
  for (const s of stops) {
    km += DIST[at][s.node]
    at = s.node
  }
  return km
}

function feasible(car, seq) {
  let load = car.load
  for (const s of seq) {
    if (s.type === 'pick') load += s.seats
    else if (s.type === 'drop') load -= s.seats
    if (load > car.capacity) return false
  }
  return true
}

function evaluate(car, req) {
  const start = nodeOf(car)
  const base = routeLength(start, car.stops)
  const direct = DIST[req.pick][req.drop]
  const homeLast = car.stops.length > 0 && car.stops[car.stops.length - 1].type === 'home'
  const limitIdx = homeLast ? car.stops.length - 1 : car.stops.length // the way home stays the last stop
  const lastReal = car.stops.filter((s) => s.type !== 'home').at(-1)

  let best = null
  for (let i = 0; i <= limitIdx; i++) {
    for (let j = i; j <= limitIdx; j++) {
      const seq = car.stops.slice()
      seq.splice(i, 0, { type: 'pick', node: req.pick, req: req.id, seats: req.seats })
      seq.splice(j + 1, 0, { type: 'drop', node: req.drop, req: req.id, seats: req.seats })
      if (!feasible(car, seq)) continue
      if (j === limitIdx && lastReal && DIST[lastReal.node][req.drop] > MAX_EXTENSION_KM) continue
      const length = routeLength(start, seq)
      let detour
      let ext = 0
      if (car.stops.length === 0) detour = DIST[start][req.pick] // waiting car: the empty drive to the pickup
      else {
        // a drop beyond the last real stop is productive distance, not a detour
        ext = j === limitIdx && lastReal && !homeLast ? DIST[lastReal.node][req.drop] : 0
        detour = Math.max(0, length - base - ext)
      }
      if (!best || detour < best.detour - 1e-6 || (Math.abs(detour - best.detour) < 1e-6 && length < best.length)) best = { detour, length, seq, ext }
    }
  }
  return best
}

const isIdle = (car) => car.stops.length === 0 && !car.edge && car.dwell <= 0

export function simulate({ cars: carDefs, requests: reqDefs, duration }) {
  const steps = Math.round(duration / DT) + 1
  const cars = carDefs.map((c, idx) => {
    const v = VEHICLES[c.model ?? c.category] // the look (Noah, HiAce...) decides seats and speed; the class decides which riders it can take
    return {
      ...c,
      look: c.model ?? c.category,
      idx,
      capacity: c.seats ?? v.seats,
      speed: c.speed ?? v.speed,
      detourLimit: c.detour ?? (c.role === 'return' ? 55 : 14),
      node: c.start,
      edge: null,
      stops: c.home ? [{ type: 'home', node: c.home }] : [],
      load: 0,
      dwell: c.wait ?? 0, // seconds the car waits before it first moves
      idleFor: 0,
      routineAt: 0,
      angle: 0,
      planS: 0,
      plans: [],
      frames: new Float32Array(steps * 5),
      planOf: new Uint16Array(steps),
      sOf: new Float32Array(steps),
    }
  })
  const byId = Object.fromEntries(cars.map((c) => [c.id, c]))

  const makeRequest = (r) => {
    const km = DIST[r.pick][r.drop]
    return {
      ...r,
      seats: r.seats ?? 1,
      km,
      fare: fareFor(r.category, km),
      pickPx: NODE[r.pick].px,
      dropPx: NODE[r.drop].px,
      state: 'waiting', // waiting -> deciding -> assigned | declined
      ta: null, td: null, tp: null, tdrop: null, car: null, detour: null, limit: null, decline: null,
    }
  }
  const reqs = reqDefs.map(makeRequest)
  const byReq = Object.fromEntries(reqs.map((r) => [r.id, r]))
  const events = []
  const resolved = new Set()

  // ---- plans: the polyline each car is currently following (used to draw its route)
  function makePlan(car) {
    const pts = []
    const kmCum = []
    let km = 0
    const add = (p, at) => { pts.push(p); kmCum.push(at) }
    let cur
    if (car.edge) {
      const e = car.edge
      const p0 = pointOnHop(e.h, e.s)
      add([p0.x, p0.y], 0)
      for (let k = 0; k < e.h.pts.length; k++) if (e.h.kmCum[k] > e.s + 1e-6) add(e.h.pts[k], e.h.kmCum[k] - e.s)
      km = e.h.km - e.s
      cur = e.to
    } else {
      add(NODE[car.node].px, 0)
      cur = car.node
    }
    for (const s of car.stops) {
      const ns = pathNodes(cur, s.node)
      for (let i = 1; i < ns.length; i++) {
        const h = hop(ns[i - 1], ns[i])
        for (let k = 1; k < h.pts.length; k++) add(h.pts[k], km + h.kmCum[k])
        km += h.km
      }
      cur = s.node
    }
    car.plans.push({ pts, kmCum, total: km })
    car.planS = 0
  }

  function setStops(car, stops) {
    car.stops = stops
    makePlan(car)
  }

  // ---- arriving at a node: pick up and drop off whoever has a stop here
  function arrive(car, t) {
    let did = false
    const stops = car.stops.slice()
    while (stops.length && stops[0].node === car.node) {
      const s = stops.shift()
      if (s.type === 'pick') {
        car.load += s.seats
        byReq[s.req].tp = t
        events.push({ t, type: 'pickup', car: car.id, req: s.req, node: car.node })
        did = true
      } else if (s.type === 'drop') {
        car.load -= s.seats
        byReq[s.req].tdrop = t
        events.push({ t, type: 'drop', car: car.id, req: s.req, node: car.node })
        did = true
      } else if (s.type === 'home') {
        events.push({ t, type: 'home', car: car.id, node: car.node })
        did = true
      }
    }
    if (did) car.dwell = DWELL
    // a car that is heading home goes on towards home after every trip
    if (!stops.length && car.role === 'return' && car.home && car.node !== car.home) stops.push({ type: 'home', node: car.home })
    if (did || stops.length !== car.stops.length) setStops(car, stops)
    if (!stops.length && did) events.push({ t, type: 'idle', car: car.id, node: car.node })
  }

  function move(car, dt, t) {
    let dist = car.speed * dt
    while (dist > 1e-9) {
      if (car.dwell > 0 || car.stops.length === 0) return
      if (!car.edge) {
        const target = car.stops[0].node
        if (car.node === target) { arrive(car, t); if (car.dwell > 0 || !car.stops.length) return; continue }
        const next = NEXT[car.node][target]
        car.edge = { from: car.node, to: next, h: hop(car.node, next), s: 0 }
      }
      const left = car.edge.h.km - car.edge.s
      if (dist < left) {
        car.edge.s += dist
        car.planS += dist
        dist = 0
      } else {
        dist -= left
        car.planS += left
        car.node = car.edge.to
        car.edge = null
        arrive(car, t)
        if (car.dwell > 0) return
      }
    }
  }

  // ---- requests
  function distanceTo(car, node) {
    const lead = car.edge ? car.edge.h.km - car.edge.s : 0
    return lead + DIST[nodeOf(car)][node]
  }

  function ready(r, t) {
    if (r.state !== 'waiting') return false
    if (r.after && !resolved.has(r.after)) return false
    if (r.afterDrop && byReq[r.afterDrop].tdrop === null) return false // e.g. only once the first rider has been dropped
    if (r.t !== undefined && t < r.t) return false
    if (r.when) {
      const c = byId[r.when.car]
      if (r.when.idleAt) return isIdle(c) && c.node === r.when.idleAt
      if (r.when.within !== undefined) return distanceTo(c, r.pick) <= r.when.within
    }
    return r.t !== undefined || !!r.when
  }

  function decide(r, t) {
    const pool = r.prefer ? [byId[r.prefer]] : cars
    const options = []
    for (const car of pool) {
      if (car.category !== r.category) continue
      const e = evaluate(car, r)
      if (!e) continue
      const limit = car.stops.length === 0 ? IDLE_REACH_KM : car.detourLimit
      options.push({ car, e, limit, ok: e.detour <= limit })
    }
    const okOnes = options.filter((o) => o.ok).sort((a, b) => a.e.detour - b.e.detour)
    r.td = t
    resolved.add(r.id)
    if (okOnes.length) {
      const o = okOnes[0]
      r.state = 'assigned'
      r.car = o.car.id
      r.detour = o.e.detour
      r.limit = o.limit
      r.ext = o.e.ext
      setStops(o.car, o.e.seq)
      events.push({ t, type: 'accept', car: o.car.id, req: r.id, detour: o.e.detour, limit: o.limit })
      if (!o.car.edge && o.car.dwell <= 0 && o.car.stops[0] && o.car.stops[0].node === o.car.node) arrive(o.car, t)
    } else {
      r.state = 'declined'
      const nearest = options.sort((a, b) => a.e.detour - b.e.detour)[0]
      if (nearest) {
        r.car = nearest.car.id
        r.detour = nearest.e.detour
        r.limit = nearest.limit
        r.decline = 'route'
      } else {
        r.decline = 'none' // nobody of that vehicle class could take it (full or none free)
      }
      events.push({ t, type: 'decline', car: r.car, req: r.id, detour: r.detour, limit: r.limit, reason: r.decline })
    }
  }

  // A car that has nothing to do looks for work again: a rider appears where it waits and wants to go to the
  // car's next routine destination. The car still applies the normal rule before it accepts.
  function searchAgain(car, t) {
    if (!car.routine || car.routineAt >= car.routine.length) return
    if (car.routineAfter && !resolved.has(car.routineAfter)) return
    if (!isIdle(car)) { car.idleFor = 0; return }
    car.idleFor += DT
    if (car.idleFor < 1.2) return
    if (reqs.some((r) => r.car === car.id && (r.state === 'deciding' || r.state === 'waiting') && r.prefer === car.id)) return
    let drop = car.routine[car.routineAt++]
    while (drop === car.node && car.routineAt < car.routine.length) drop = car.routine[car.routineAt++]
    if (drop === car.node) return
    const k = car.routineAt
    const seats = Math.min(car.capacity, 1 + (k % 3) * (car.capacity > 8 ? 3 : 1))
    const r = makeRequest({ id: `${car.id}-job${k}`, category: car.category, pick: car.node, drop, seats, prefer: car.id, expect: 'accept', note: 'search again' })
    r.car = car.id // reserved for this car while it is being answered
    reqs.push(r)
    byReq[r.id] = r
    r.state = 'deciding'
    r.ta = t
    car.idleFor = 0
    events.push({ t, type: 'request', req: r.id })
  }

  // ---- main loop
  for (let step = 0; step < steps; step++) {
    const t = step * DT
    for (const r of reqs) {
      if (r.state === 'waiting' && ready(r, t)) {
        r.state = 'deciding'
        r.ta = t
        events.push({ t, type: 'request', req: r.id })
      }
    }
    for (const r of reqs) if (r.state === 'deciding' && t >= r.ta + DECIDE_AFTER - 1e-9) decide(r, t)

    for (const car of cars) {
      if (car.dwell > 0) car.dwell = Math.max(0, car.dwell - DT)
      searchAgain(car, t)
      if (!car.edge && car.dwell <= 0 && car.stops.length && car.stops[0].node === car.node) arrive(car, t)
      move(car, DT, t)

      // record the frame
      let x, y
      if (car.edge) {
        const p = pointOnHop(car.edge.h, car.edge.s)
        x = p.x; y = p.y; car.angle = p.angle
      } else {
        ;[x, y] = NODE[car.node].px
      }
      const first = car.stops[0]
      const state = car.load > 0 ? STATE.trip : first?.type === 'pick' ? STATE.pickup : first?.type === 'home' ? STATE.home : STATE.idle
      const o = step * 5
      car.frames[o] = x
      car.frames[o + 1] = y
      car.frames[o + 2] = car.angle
      car.frames[o + 3] = car.load
      car.frames[o + 4] = state
      if (!car.plans.length) makePlan(car)
      car.planOf[step] = car.plans.length - 1
      car.sOf[step] = car.planS
    }
  }

  return {
    duration,
    steps,
    cars: cars.map((c) => ({
      id: c.id, idx: c.idx, category: c.category, look: c.look, role: c.role, home: c.home, start: c.start, capacity: c.capacity,
      frames: c.frames, planOf: c.planOf, sOf: c.sOf, plans: c.plans, name: c.name,
    })),
    requests: reqs.map((r) => ({
      id: r.id, category: r.category, pick: r.pick, drop: r.drop, seats: r.seats, km: r.km, fare: r.fare, pickPx: r.pickPx, dropPx: r.dropPx,
      state: r.state, ext: r.ext ?? 0, ta: r.ta, td: r.td, tp: r.tp, tdrop: r.tdrop, car: r.car, detour: r.detour, limit: r.limit, decline: r.decline, note: r.note, expect: r.expect,
    })),
    events,
  }
}
