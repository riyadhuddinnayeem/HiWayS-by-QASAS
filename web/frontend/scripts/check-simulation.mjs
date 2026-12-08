// Runs the hero-animation simulation without a browser, prints what happens, and checks the rules.
//   node scripts/check-simulation.mjs            (summary + checks)
//   node scripts/check-simulation.mjs --log      (also every request and event)
import { CARS, DURATION, REQUESTS } from '../src/data/scenario.js'
import { VEHICLES } from '../src/data/vehicles.js'
import { NODE } from '../src/data/network.js'
import { DT, simulate } from '../src/sim/simulate.js'

const sim = simulate({ cars: CARS, requests: REQUESTS, duration: DURATION })
const reqs = Object.fromEntries(sim.requests.map((r) => [r.id, r]))
const cars = Object.fromEntries(sim.cars.map((c) => [c.id, c]))
const name = (n) => NODE[n].name
const f = (x) => (x === null || x === undefined ? '  -  ' : x.toFixed(1).padStart(5))

if (process.argv.includes('--log')) {
  console.log('\nREQUESTS (time shown / answered / picked up / dropped)')
  for (const r of sim.requests) {
    const who = r.car ?? '--'
    console.log(
      `${r.id.padEnd(3)} ${r.category.padEnd(8)} ${name(r.pick).padEnd(14)} -> ${name(r.drop).padEnd(12)} seats ${String(r.seats).padStart(2)}  ` +
        `${r.state.padEnd(9)} ${who.padEnd(3)} detour ${f(r.detour)}/${f(r.limit)}  t: ${f(r.ta)} ${f(r.td)} ${f(r.tp)} ${f(r.tdrop)}   [${r.note}]`,
    )
  }
}

// ---- checks
const failures = []
const check = (ok, message) => { console.log(`${ok ? '  ok  ' : ' FAIL '} ${message}`); if (!ok) failures.push(message) }

console.log(`\nSimulation: ${CARS.length} cars, ${REQUESTS.length} requests, ${DURATION} s (${sim.steps} steps of ${DT} s)\n`)

// 1. every request ends the way the scenario intends
for (const r of sim.requests) {
  const want = r.expect === 'accept' ? 'assigned' : 'declined'
  check(r.state === want, `${r.id} (${r.note}): ${name(r.pick)} -> ${name(r.drop)} is ${r.state}${r.state === 'declined' ? ` (+${r.detour?.toFixed(0)} km > ${r.limit} km)` : ''}, expected ${want}`)
}

// 2. accepted riders really get picked up and dropped before the animation ends
for (const r of sim.requests.filter((x) => x.state === 'assigned')) {
  // a trip that starts in the last seconds cannot finish before the animation restarts
  const late = r.tp !== null && r.tp > DURATION - 40
  check(r.tp !== null && (r.tdrop !== null || late), `${r.id}: picked up at ${f(r.tp).trim()} s and dropped at ${f(r.tdrop).trim()} s${late && r.tdrop === null ? ' (still on its way when the loop restarts)' : ''}`)
}

// 3. a car never carries more people than it has seats
for (const c of sim.cars) {
  let max = 0
  for (let i = 0; i < sim.steps; i++) max = Math.max(max, c.frames[i * 5 + 3])
  check(max <= c.capacity, `${c.id} (${VEHICLES[c.look].label}): most people on board ${max} of ${c.capacity} seats`)
}

// 4. cars heading home accept a bigger detour than working cars, but not an unlimited one
const lenient = sim.requests.filter((r) => cars[r.car]?.role === 'return' && r.state === 'assigned' && r.detour > 14)
check(lenient.length >= 4, `cars heading home took ${lenient.length} riders that are off their route by more than the normal 14 km (${lenient.map((r) => r.id + ' +' + r.detour.toFixed(0)).join(', ')})`)
check(sim.requests.every((r) => r.state !== 'assigned' || r.detour <= r.limit), 'no rider was accepted beyond the car’s own limit')
const strict = sim.requests.filter((r) => cars[r.car]?.role !== 'return' && r.state === 'declined')
check(strict.length >= 3 && strict.every((r) => r.detour > 14), `working cars declined ${strict.length} off-road riders (${strict.map((r) => r.id + ' +' + r.detour.toFixed(0) + ' km').join(', ')})`)

// 5. the Cox's Bazar story
const t = (id) => reqs[id]
check(t('r6').ta > t('r1').tdrop, "the new rider at Cox's Bazar appears only after the first rider got off")
check(t('r6').car === 'c1' && t('r6').tp > t('r1').tdrop, "the same Prado then takes the new rider to Bandarban")

// 6. extension: the first rider gets off at his stop, the other continues past it
for (const [a, b, car] of [['e1', 'e2', 'c2'], ['f1', 'f2', 'c3'], ['g1', 'g2', 'c4'], ['h1', 'h2', 'c5'], ['u1', 'u2', 'c13'], ['v1', 'v2', 'c14']]) {
  check(t(b).tp < t(a).tdrop && t(b).tdrop > t(a).tdrop, `${car}: ${t(b).id} boards before ${t(a).id} gets off, and goes on after ${t(a).id} is dropped (${f(t(a).tdrop).trim()} s, then ${f(t(b).tdrop).trim()} s)`)
}

// 7. every car works more than once: after a trip it looks again and takes another rider
for (const c of sim.cars) {
  const taken = sim.requests.filter((r) => r.car === c.id && r.state === 'assigned').length
  check(taken >= 3, `${c.id} (${VEHICLES[c.look].label}, ${c.role}) took ${taken} riders`)
}

// 8. cars stay busy (not waiting for riders most of the time)
for (const c of sim.cars) {
  let busy = 0
  for (let i = 0; i < sim.steps; i++) if (c.frames[i * 5 + 4] !== 0) busy++
  const share = busy / sim.steps
  check(share >= 0.55, `${c.id} is on the move or carrying riders ${Math.round(share * 100)}% of the time`)
}

// 9. the Narsingdi bus takes riders to Mymensingh
check(t('n1').car === 'c10' && t('n1').state === 'assigned' && t('n1').drop === 'mymensingh' && cars.c10.start === 'narsingdi', 'the bus that starts in Narsingdi (c10) takes riders to Mymensingh')

// 10. the Sajek route is driven, and a rider off that road is not taken
const toSajek = sim.requests.filter((r) => r.drop === 'sajek' && r.state === 'assigned' && r.tdrop !== null)
check(toSajek.length >= 2, `${toSajek.length} trips reach Sajek (${toSajek.map((r) => `${r.id} by ${r.car}`).join(', ')})`)
check(t('s3').state === 'declined' && t('w3').state === 'declined', 'riders off the Sajek road are not taken')
check(t('s5').state === 'assigned' && t('s5').tp > t('s1').tdrop && t('s6').state === 'assigned', 'a new rider at Sajek (and one on the road back) is taken only after the first riders were dropped there')

// 11. the five new routes and Sajek are each driven to their far end
const ends = { panchagarh: 'Rangpur - Dinajpur - Thakurgaon - Panchagarh', mongla: 'Khulna - Bagerhat - Mongla', benapole: 'Jashore - Benapole', kuakata: 'Barishal - Patuakhali - Kuakata', rangamati: 'Chattogram - Kaptai - Rangamati' }
for (const [node, label] of Object.entries(ends)) {
  const trips = sim.requests.filter((r) => r.drop === node && r.state === 'assigned' && r.tdrop !== null)
  check(trips.length >= 1, `route ${label}: ${trips.length} trip(s) reach ${name(node)}`)
}

// 12. fleet mix from the brief: the first ten, plus 3 Noah and 2 HiAce (2 in Chattogram, 1 in Sylhet, 2 in Dhaka)
const mix = {}
for (const c of CARS) mix[c.model ?? c.category] = (mix[c.model ?? c.category] || 0) + 1
check(mix.sedan === 4 && mix.microbus === 3 && mix.noah === 3 && mix.hiace === 2 && mix.suv === 2 && mix.coaster === 1, `fleet of ${CARS.length}: ${Object.entries(mix).map(([k, v]) => `${v} ${VEHICLES[k].label}`).join(', ')}`)
const starts = {}
for (const c of CARS) starts[c.start] = (starts[c.start] || 0) + 1
check(starts.dhaka === 8 && starts.chattogram === 2 && starts.sylhet === 2 && starts.rajshahi === 1 && starts.cumilla === 1 && starts.narsingdi === 1, `start towns: ${Object.entries(starts).map(([k, v]) => `${v} ${name(k)}`).join(', ')}`)
const newOnes = CARS.filter((c) => c.model)
check(newOnes.filter((c) => c.start === 'chattogram').length === 2 && newOnes.filter((c) => c.start === 'sylhet').length === 1 && newOnes.filter((c) => c.start === 'dhaka').length === 2, 'the five new buses start: 2 Chattogram, 1 Sylhet, 2 Dhaka')
check(CARS.filter((c) => c.role === 'return' && c.home === 'dhaka').length >= 3, `${CARS.filter((c) => c.role === 'return' && c.home === 'dhaka').length} vehicles are heading home to Dhaka`)

console.log(failures.length ? `\n${failures.length} check(s) failed` : '\nAll checks passed')
process.exit(failures.length ? 1 : 0)
