// The story told by the hero animation: 15 vehicles of 6 kinds, and the riders who ask for them.
// Vehicles start in different towns. The riders written below are the ones with a story: they appear at set
// times, or when a vehicle gets close, or when a vehicle finishes a trip. After its story a vehicle looks for
// work again on its own: its `routine` lists where its next riders want to go (see searchAgain in sim/simulate.js).
// Whether a vehicle takes a rider is NOT scripted: the rule in sim/simulate.js decides (wasted kilometres within
// the vehicle's limit). `prefer` only says which vehicle the rider is shown to; `expect` documents the intended
// outcome and is verified by scripts/check-simulation.mjs.
export const DURATION = 150 // seconds of animation before it starts again

// category = the rate-card class that decides which riders it can take (sedan, microbus, suv, coaster)
// model    = how it looks (noah and hiace are both "microbus" on the rate card)
// role: story = the Cox's Bazar car, extend = takes a rider beyond the first rider's stop, work = takes riders and looks again,
//       return = heading home (accepts a bigger detour because it needs the fare)
export const CARS = [
  { id: 'c1', category: 'suv', role: 'story', start: 'dhaka', routineAfter: 'r6', routine: ['chattogram', 'rangamati', 'chattogram', 'dhaka'] },
  { id: 'c2', category: 'sedan', role: 'extend', start: 'dhaka', routineAfter: 'e3', routine: ['chattogram', 'coxsbazar', 'teknaf', 'chattogram', 'feni', 'cumilla', 'dhaka'] },
  { id: 'c3', category: 'sedan', role: 'extend', start: 'dhaka', routineAfter: 'f3', routine: ['rangpur', 'dinajpur', 'panchagarh', 'thakurgaon', 'dinajpur', 'rangpur', 'bogura', 'rajshahi', 'natore', 'jamunabridge'] },
  { id: 'c4', category: 'microbus', role: 'extend', start: 'dhaka', routineAfter: 'g3', routine: ['srimangal', 'bhairab', 'dhaka', 'gazipur', 'mymensingh', 'tangail', 'jamunabridge'] },
  { id: 'c5', category: 'sedan', role: 'extend', start: 'dhaka', routineAfter: 'h3', routine: ['patuakhali', 'kuakata', 'barishal', 'khulna', 'mongla', 'bagerhat', 'jashore', 'benapole', 'khulna'] },
  { id: 'c6', category: 'microbus', role: 'return', start: 'dhaka', home: 'khulna', routineAfter: 'i2', routine: ['mongla', 'bagerhat', 'benapole', 'jashore', 'khulna', 'barishal', 'kuakata'] },
  { id: 'c7', category: 'sedan', role: 'return', start: 'rajshahi', home: 'rangpur', routineAfter: 'j2', routine: ['dinajpur', 'thakurgaon', 'panchagarh'] },
  { id: 'c8', category: 'suv', role: 'return', start: 'cumilla', home: 'dhaka', routineAfter: 'k2', routine: ['chattogram', 'mymensingh', 'coxsbazar'] },
  { id: 'c9', category: 'coaster', role: 'return', start: 'sylhet', home: 'dhaka', wait: 3.2, routineAfter: 'l5', routine: ['benapole', 'coxsbazar', 'chattogram'] },
  { id: 'c10', category: 'microbus', role: 'work', start: 'narsingdi', routineAfter: 'n2', routine: ['gazipur', 'dhaka', 'narsingdi', 'bhairab', 'sylhet', 'srimangal', 'habiganj', 'bhairab', 'dhaka', 'cumilla'] },

  // five more: 3 Noah and 2 HiAce buses. 2 start in Chattogram, 1 in Sylhet, 2 in Dhaka
  { id: 'c11', category: 'microbus', model: 'noah', role: 'work', start: 'chattogram', routineAfter: 's6', routine: ['rangamati', 'kaptai', 'hathazari', 'chattogram', 'feni', 'cumilla', 'chattogram', 'coxsbazar'] },
  { id: 'c12', category: 'microbus', model: 'hiace', role: 'return', start: 'chattogram', home: 'dhaka', routineAfter: 't2', routine: ['kuakata', 'sylhet', 'benapole'] },
  { id: 'c13', category: 'microbus', model: 'noah', role: 'extend', start: 'sylhet', routineAfter: 'u3', routine: ['dhaka', 'narsingdi', 'brahmanbaria', 'cumilla', 'chattogram', 'feni', 'dhaka', 'gazipur', 'mymensingh', 'kishoreganj'] },
  { id: 'c14', category: 'microbus', model: 'noah', role: 'work', start: 'dhaka', routineAfter: 'v3', routine: ['bogura', 'rangpur', 'dinajpur', 'rajshahi'] },
  { id: 'c15', category: 'microbus', model: 'hiace', role: 'work', start: 'dhaka', routineAfter: 'w4', routine: ['chattogram', 'kaptai', 'rangamati', 'chattogram', 'coxsbazar', 'teknaf', 'chattogram', 'feni', 'cumilla', 'dhaka'] },
]

const r = (id, category, pick, drop, rest) => ({ id, category, pick, drop, ...rest })

export const REQUESTS = [
  // ---- c1: Prado. Dhaka to Cox's Bazar, then a new rider at Cox's Bazar to Bandarban
  r('r1', 'suv', 'dhaka', 'coxsbazar', { t: 0.6, seats: 2, prefer: 'c1', expect: 'accept', note: 'start' }),
  r('r2', 'suv', 'cumilla', 'chattogram', { when: { car: 'c1', within: 55 }, prefer: 'c1', expect: 'accept', note: 'on the road' }),
  r('r3', 'suv', 'mainamati', 'chattogram', { when: { car: 'c1', within: 38 }, after: 'r2', prefer: 'c1', expect: 'decline', note: 'off the road' }),
  r('r4', 'suv', 'feni', 'chakaria', { when: { car: 'c1', within: 40 }, seats: 2, prefer: 'c1', expect: 'accept', note: 'on the road' }),
  r('r5', 'suv', 'banshkhali', 'coxsbazar', { when: { car: 'c1', within: 42 }, prefer: 'c1', expect: 'decline', note: 'off the road' }),
  r('r6', 'suv', 'coxsbazar', 'bandarban', { when: { car: 'c1', idleAt: 'coxsbazar' }, seats: 2, prefer: 'c1', expect: 'accept', note: 'new rider at the end' }),
  r('r7', 'suv', 'ramu', 'bandarban', { when: { car: 'c1', within: 24 }, after: 'r6', prefer: 'c1', expect: 'decline', note: 'off the road' }),
  r('r8', 'suv', 'chakaria', 'bandarban', { when: { car: 'c1', within: 30 }, after: 'r6', prefer: 'c1', expect: 'accept', note: 'on the road' }),

  // ---- c2..c5 (and c13): the first rider gets off at his stop, a rider who wants to go further continues
  r('e1', 'sedan', 'dhaka', 'cumilla', { t: 1.0, prefer: 'c2', expect: 'accept', note: 'first rider' }),
  r('e2', 'sedan', 'daudkandi', 'feni', { when: { car: 'c2', within: 30 }, after: 'e1', prefer: 'c2', expect: 'accept', note: 'goes further' }),
  r('e3', 'sedan', 'cumilla', 'feni', { when: { car: 'c2', within: 22 }, after: 'e2', prefer: 'c2', expect: 'accept', note: 'on the road' }),

  r('f1', 'sedan', 'dhaka', 'tangail', { t: 1.5, prefer: 'c3', expect: 'accept', note: 'first rider' }),
  r('f2', 'sedan', 'gazipur', 'bogura', { when: { car: 'c3', within: 24 }, after: 'f1', prefer: 'c3', expect: 'accept', note: 'goes further' }),
  r('f3', 'sedan', 'jamunabridge', 'bogura', { when: { car: 'c3', within: 26 }, after: 'f2', prefer: 'c3', expect: 'accept', note: 'on the road' }),

  r('g1', 'microbus', 'dhaka', 'bhairab', { t: 2.0, seats: 4, prefer: 'c4', expect: 'accept', note: 'first riders' }),
  r('g2', 'microbus', 'narsingdi', 'sylhet', { when: { car: 'c4', within: 22 }, after: 'g1', seats: 5, prefer: 'c4', expect: 'accept', note: 'goes further' }),
  r('g3', 'microbus', 'habiganj', 'sylhet', { when: { car: 'c4', within: 28 }, after: 'g2', seats: 2, prefer: 'c4', expect: 'accept', note: 'on the road' }),

  r('h1', 'sedan', 'dhaka', 'bhanga', { t: 2.5, prefer: 'c5', expect: 'accept', note: 'first rider' }),
  r('h2', 'sedan', 'padmabridge', 'barishal', { when: { car: 'c5', within: 22 }, after: 'h1', prefer: 'c5', expect: 'accept', note: 'goes further' }),
  r('h3', 'sedan', 'bhanga', 'barishal', { when: { car: 'c5', within: 26 }, after: 'h2', prefer: 'c5', expect: 'accept', note: 'on the road' }),

  r('u1', 'microbus', 'sylhet', 'habiganj', { t: 1.6, seats: 3, prefer: 'c13', expect: 'accept', note: 'first riders' }),
  r('u2', 'microbus', 'srimangal', 'bhairab', { when: { car: 'c13', within: 22 }, after: 'u1', seats: 3, prefer: 'c13', expect: 'accept', note: 'goes further' }),
  r('u3', 'microbus', 'habiganj', 'bhairab', { when: { car: 'c13', within: 22 }, after: 'u2', seats: 2, prefer: 'c13', expect: 'accept', note: 'on the road' }),

  // ---- c10: the bus that stands in Narsingdi takes riders to Mymensingh
  r('n1', 'microbus', 'narsingdi', 'mymensingh', { t: 1.0, seats: 4, prefer: 'c10', expect: 'accept', note: 'Narsingdi to Mymensingh' }),
  r('n2', 'microbus', 'kishoreganj', 'mymensingh', { when: { car: 'c10', within: 26 }, after: 'n1', seats: 2, prefer: 'c10', expect: 'accept', note: 'on the road' }),

  // ---- the Sajek route: a Noah from Chattogram and a HiAce tour bus from Dhaka
  r('s1', 'microbus', 'chattogram', 'sajek', { t: 1.2, seats: 5, prefer: 'c11', expect: 'accept', note: 'to Sajek' }),
  r('s2', 'microbus', 'hathazari', 'khagrachari', { when: { car: 'c11', within: 14 }, after: 's1', seats: 2, prefer: 'c11', expect: 'accept', note: 'on the road' }),
  r('s4', 'microbus', 'khagrachari', 'sajek', { when: { car: 'c11', within: 38 }, after: 's2', seats: 1, prefer: 'c11', expect: 'accept', note: 'on the road' }),
  r('s3', 'microbus', 'mahalchhari', 'sajek', { when: { car: 'c11', within: 30 }, after: 's4', prefer: 'c11', expect: 'decline', note: 'off the road' }),
  r('s5', 'microbus', 'sajek', 'chattogram', { when: { car: 'c11', idleAt: 'sajek' }, seats: 3, prefer: 'c11', expect: 'accept', note: 'new rider at Sajek, going back' }),
  r('s6', 'microbus', 'dighinala', 'chattogram', { when: { car: 'c11', within: 30 }, after: 's5', seats: 2, prefer: 'c11', expect: 'accept', note: 'on the way back from Sajek' }),

  r('w1', 'microbus', 'dhaka', 'sajek', { t: 3.4, seats: 8, prefer: 'c15', expect: 'accept', note: 'tour group to Sajek' }),
  r('w2', 'microbus', 'cumilla', 'khagrachari', { when: { car: 'c15', within: 40 }, after: 'w1', seats: 2, prefer: 'c15', expect: 'accept', note: 'on the road' }),
  r('w3', 'microbus', 'mainamati', 'khagrachari', { when: { car: 'c15', within: 36 }, after: 'w2', prefer: 'c15', expect: 'decline', note: 'off the road' }),
  r('w4', 'microbus', 'ramgarh', 'sajek', { when: { car: 'c15', within: 30 }, after: 'w3', seats: 1, prefer: 'c15', expect: 'accept', note: 'on the road' }),

  // ---- c14: a Noah from Dhaka towards Rajshahi, with a rider who wants to go further than the first
  r('v1', 'microbus', 'dhaka', 'natore', { t: 3.0, seats: 3, prefer: 'c14', expect: 'accept', note: 'first riders' }),
  r('v2', 'microbus', 'tangail', 'rajshahi', { when: { car: 'c14', within: 26 }, after: 'v1', seats: 2, prefer: 'c14', expect: 'accept', note: 'goes further' }),
  r('v3', 'microbus', 'jamunabridge', 'rajshahi', { when: { car: 'c14', within: 22 }, after: 'v2', seats: 1, prefer: 'c14', expect: 'accept', note: 'on the road' }),

  // ---- c6..c9, c12: heading home. They take riders on the way, even ones a bit off the road
  r('i1', 'microbus', 'padmabridge', 'jashore', { when: { car: 'c6', within: 40 }, seats: 3, prefer: 'c6', expect: 'accept', note: 'on the way home' }),
  r('i2', 'microbus', 'shariatpur', 'khulna', { when: { car: 'c6', within: 36 }, after: 'i1', seats: 2, prefer: 'c6', expect: 'accept', note: 'a bit off the road: needs the fare' }),

  r('j1', 'sedan', 'natore', 'bogura', { when: { car: 'c7', within: 30 }, prefer: 'c7', expect: 'accept', note: 'on the way home' }),
  r('j2', 'sedan', 'shibganj', 'rangpur', { when: { car: 'c7', within: 38 }, after: 'j1', seats: 2, prefer: 'c7', expect: 'accept', note: 'a bit off the road: needs the fare' }),

  r('k1', 'suv', 'daudkandi', 'dhaka', { when: { car: 'c8', within: 34 }, seats: 2, prefer: 'c8', expect: 'accept', note: 'on the way home' }),
  r('k2', 'suv', 'sonargaon', 'dhaka', { when: { car: 'c8', within: 40 }, after: 'k1', prefer: 'c8', expect: 'accept', note: 'a bit off the road: needs the fare' }),

  r('l1', 'coaster', 'jaflong', 'sylhet', { t: 1.2, prefer: 'c9', expect: 'decline', note: 'too far even for a car heading home' }),
  r('l2', 'coaster', 'srimangal', 'dhaka', { when: { car: 'c9', within: 30 }, seats: 14, prefer: 'c9', expect: 'accept', note: 'tour group on the way home' }),
  r('l3', 'coaster', 'bhairab', 'dhaka', { when: { car: 'c9', within: 24 }, after: 'l2', seats: 6, prefer: 'c9', expect: 'accept', note: 'on the way home' }),
  r('l5', 'coaster', 'teaestate', 'dhaka', { when: { car: 'c9', within: 26 }, after: 'l2', seats: 4, prefer: 'c9', expect: 'accept', note: 'a bit off the road: needs the fare' }),

  r('t1', 'microbus', 'mirsarai', 'dhaka', { when: { car: 'c12', within: 30 }, seats: 4, prefer: 'c12', expect: 'accept', note: 'on the way home' }),
  r('t2', 'microbus', 'sonagazi', 'dhaka', { when: { car: 'c12', within: 40 }, after: 't1', seats: 3, prefer: 'c12', expect: 'accept', note: 'a bit off the road: needs the fare' }),
]
