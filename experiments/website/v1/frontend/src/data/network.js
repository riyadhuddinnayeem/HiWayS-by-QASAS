// The road network of the hero animation: cities, highways, bridges and a few off-road villages.
// Cars drive on exactly these lines and the same lines are drawn as the road layer of the map.
// Coordinates are approximate and only meant for a light, good-looking animation.
import { project } from './bangladesh.js'

// id: [display name, longitude, latitude, options]
const CITY_ROWS = {
  dhaka: ['Dhaka', 90.4125, 23.8103, { big: true, label: 'left' }],
  gazipur: ['Gazipur', 90.42, 24.0],
  narsingdi: ['Narsingdi', 90.72, 23.92, { label: 'right' }],
  mymensingh: ['Mymensingh', 90.4, 24.75],
  tangail: ['Tangail', 89.92, 24.25],
  jamunabridge: ['Jamuna Bridge', 89.8, 24.4, { bridge: true }],
  bogura: ['Bogura', 89.37, 24.85],
  rangpur: ['Rangpur', 89.25, 25.74, { big: true }],
  natore: ['Natore', 89.0, 24.42],
  rajshahi: ['Rajshahi', 88.6, 24.37, { big: true }],
  padmabridge: ['Padma Bridge', 90.26, 23.46, { bridge: true, label: 'left' }],
  bhanga: ['Bhanga', 89.99, 23.38],
  faridpur: ['Faridpur', 89.84, 23.61],
  jashore: ['Jashore', 89.21, 23.17],
  khulna: ['Khulna', 89.55, 22.82, { big: true }],
  barishal: ['Barishal', 90.37, 22.7, { big: true }],
  bhairab: ['Bhairab', 91.0, 24.05],
  habiganj: ['Habiganj', 91.42, 24.38],
  srimangal: ['Sreemangal', 91.73, 24.31, { label: 'left' }],
  sylhet: ['Sylhet', 91.87, 24.9, { big: true }],
  brahmanbaria: ['Brahmanbaria', 91.11, 23.96, { label: 'left' }],
  daudkandi: ['Daudkandi', 90.72, 23.55, { label: 'left' }],
  cumilla: ['Cumilla', 91.18, 23.46, { big: true, label: 'right' }],
  feni: ['Feni', 91.4, 23.02, { label: 'right' }],
  mirsarai: ['Mirsarai', 91.58, 22.77, { label: 'left' }],
  chattogram: ['Chattogram', 91.83, 22.34, { big: true, label: 'left' }],
  dohazari: ['Dohazari', 92.07, 22.17, { label: 'right' }],
  satkania: ['Satkania', 92.05, 22.08, { label: 'left' }],
  chakaria: ['Chakaria', 92.08, 21.77, { label: 'right' }],
  coxsbazar: ['Cox’s Bazar', 91.98, 21.43, { big: true, label: 'left' }],
  bandarban: ['Bandarban', 92.22, 22.2, { big: true, label: 'right' }],
  teknaf: ['Teknaf', 92.3, 20.86, { label: 'left' }],
  hathazari: ['Hathazari', 91.8, 22.5, { label: 'left' }],
  ramgarh: ['Ramgarh', 91.74, 22.97, { label: 'left' }],
  khagrachari: ['Khagrachari', 91.98, 23.12, { big: true, label: 'right' }],
  dighinala: ['Dighinala', 92.04, 23.26, { label: 'right' }],
  baghaihat: ['Baghaihat', 92.2, 23.33, { label: 'left' }],
  sajek: ['Sajek', 92.29, 23.38, { big: true, label: 'left' }],
  kishoreganj: ['Kishoreganj', 90.78, 24.43, { label: 'right' }],
  // five more important routes
  dinajpur: ['Dinajpur', 88.64, 25.63, { label: 'right' }],
  thakurgaon: ['Thakurgaon', 88.46, 26.03, { label: 'right' }],
  panchagarh: ['Panchagarh', 88.55, 26.34, { big: true, label: 'right' }],
  bagerhat: ['Bagerhat', 89.79, 22.66, { label: 'right' }],
  mongla: ['Mongla port', 89.6, 22.47, { big: true, label: 'left' }],
  benapole: ['Benapole', 88.88, 23.04, { big: true, label: 'left' }],
  patuakhali: ['Patuakhali', 90.33, 22.36, { label: 'right' }],
  kuakata: ['Kuakata', 90.12, 21.82, { big: true, label: 'left' }],
  kaptai: ['Kaptai', 92.22, 22.5, { label: 'right' }],
  rangamati: ['Rangamati', 92.18, 22.65, { big: true, label: 'right' }],
}

// Highways. `via` are bend points between the two cities. `bridge` marks a river crossing (drawn on the map).
const ROAD_ROWS = [
  ['dhaka', 'gazipur', [[90.4, 23.9]]],
  ['gazipur', 'mymensingh', [[90.4, 24.3], [90.41, 24.5]]],
  ['gazipur', 'tangail', [[90.18, 24.12]]],
  ['mymensingh', 'tangail', [[90.15, 24.5]]],
  ['tangail', 'jamunabridge', [[89.84, 24.34]]],
  ['jamunabridge', 'bogura', [[89.6, 24.6]]],
  ['bogura', 'rangpur', [[89.3, 25.3]]],
  ['jamunabridge', 'natore', [[89.4, 24.4]]],
  ['natore', 'rajshahi', [[88.8, 24.38]]],
  ['dhaka', 'narsingdi', [[90.55, 23.86]]],
  ['narsingdi', 'bhairab', [[90.88, 24.01]]],
  ['bhairab', 'habiganj', [[91.2, 24.2]]],
  ['habiganj', 'srimangal', [[91.6, 24.34]]],
  ['srimangal', 'sylhet', [[91.8, 24.6]]],
  ['bhairab', 'brahmanbaria', []],
  ['brahmanbaria', 'cumilla', [[91.15, 23.7]]],
  ['dhaka', 'daudkandi', [[90.55, 23.7], [90.66, 23.62], [90.7, 23.58]]],
  ['daudkandi', 'cumilla', [[90.95, 23.5]]],
  ['cumilla', 'feni', [[91.28, 23.22]]],
  ['feni', 'mirsarai', [[91.5, 22.88]]],
  ['mirsarai', 'chattogram', [[91.68, 22.55]]],
  ['chattogram', 'dohazari', [[91.96, 22.22]]],
  ['dohazari', 'satkania', []],
  ['satkania', 'chakaria', [[92.05, 21.92]]],
  ['chakaria', 'coxsbazar', [[92.02, 21.6]]],
  ['coxsbazar', 'teknaf', [[92.02, 21.28], [92.07, 21.1], [92.18, 21.0]]],
  ['dohazari', 'bandarban', [[92.15, 22.19]]],
  // Sajek valley: from Feni or Chattogram through Ramgarh to Khagrachari, then up into the hills
  ['chattogram', 'hathazari', [[91.82, 22.42]]],
  ['hathazari', 'ramgarh', [[91.77, 22.72]]],
  ['feni', 'ramgarh', [[91.55, 22.99]]],
  ['ramgarh', 'khagrachari', [[91.85, 23.05]]],
  ['khagrachari', 'dighinala', [[92.02, 23.2]]],
  ['dighinala', 'baghaihat', [[92.12, 23.29]]],
  ['baghaihat', 'sajek', []],
  // Narsingdi to Mymensingh through Kishoreganj
  ['narsingdi', 'kishoreganj', [[90.74, 24.18]]],
  ['bhairab', 'kishoreganj', [[90.88, 24.24]]],
  ['kishoreganj', 'mymensingh', [[90.62, 24.6]]],
  // 1. northern corridor: Rangpur - Dinajpur - Thakurgaon - Panchagarh
  ['rangpur', 'dinajpur', [[89.0, 25.7]]],
  ['dinajpur', 'thakurgaon', [[88.55, 25.85]]],
  ['thakurgaon', 'panchagarh', [[88.5, 26.2]]],
  // 2. Sundarbans gateway and port: Khulna - Bagerhat - Mongla
  ['khulna', 'bagerhat', [[89.68, 22.74]]],
  ['bagerhat', 'mongla', [[89.7, 22.55]]],
  // 3. India border trade route: Jashore - Benapole
  ['jashore', 'benapole', [[89.05, 23.1]]],
  // 4. south coast: Barishal - Patuakhali - Kuakata
  ['barishal', 'patuakhali', [[90.35, 22.52]]],
  ['patuakhali', 'kuakata', [[90.22, 22.1]]],
  // 5. hill tracts: Chattogram - Kaptai - Rangamati
  ['chattogram', 'kaptai', [[91.92, 22.45], [92.05, 22.48]]],
  ['kaptai', 'rangamati', [[92.2, 22.58]]],
  ['dhaka', 'padmabridge', [[90.4, 23.65], [90.3, 23.52]]],
  ['padmabridge', 'bhanga', [[90.12, 23.42]]],
  ['bhanga', 'faridpur', [[89.9, 23.5]]],
  ['bhanga', 'jashore', [[89.6, 23.3]]],
  ['jashore', 'khulna', [[89.35, 22.98]]],
  ['bhanga', 'barishal', [[90.2, 23.05]]],
]

// Villages off the highway. A request there means leaving the road and coming back, which costs the
// car twice the distance. This is what makes some requests "too far from the route".
// id: [display name, longitude, latitude, the highway city it hangs off]
const VILLAGE_ROWS = {
  mainamati: ['Mainamati hills', 91.04, 23.4, 'cumilla'],
  banshkhali: ['Banshkhali', 91.9, 22.0, 'satkania'],
  ramu: ['Ramu', 92.14, 21.55, 'coxsbazar'],
  sonargaon: ['Sonargaon', 90.5, 23.6, 'daudkandi'],
  teaestate: ['Tea estate', 91.55, 24.18, 'srimangal'],
  jaflong: ['Jaflong', 92.03, 25.17, 'sylhet'],
  shariatpur: ['Shariatpur', 90.42, 23.27, 'padmabridge'],
  shibganj: ['Shibganj', 89.53, 25.0, 'bogura'],
  sreepur: ['Sreepur', 90.52, 24.2, 'gazipur'],
  mahalchhari: ['Mahalchhari', 92.12, 22.95, 'khagrachari'],
  sonagazi: ['Sonagazi', 91.38, 22.84, 'feni'],
}

// Bridges drawn on the map (decoration; the ones with `on` are crossed by the roads above)
export const BRIDGES = [
  { name: 'Padma Bridge', lon: 90.26, lat: 23.46, major: true },
  { name: 'Jamuna Bridge', lon: 89.8, lat: 24.4, major: true },
  { name: 'Meghna Bridge', lon: 90.66, lat: 23.62, major: true },
  { name: 'Hardinge Bridge', lon: 89.03, lat: 24.07, rail: true },
]

// ------------------------------------------------------------------ build the graph

const R = 6371.0088
const rad = (d) => (d * Math.PI) / 180
function haversine(a, b) {
  const dp = rad(b[1] - a[1])
  const dl = rad(b[0] - a[0])
  const h = Math.sin(dp / 2) ** 2 + Math.cos(rad(a[1])) * Math.cos(rad(b[1])) * Math.sin(dl / 2) ** 2
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(h)))
}

export const NODE = {}
for (const [id, [name, lon, lat, o = {}]] of Object.entries(CITY_ROWS)) {
  NODE[id] = { id, name, lon, lat, px: project([lon, lat]), village: false, ...o }
}
for (const [id, [name, lon, lat, from]] of Object.entries(VILLAGE_ROWS)) {
  NODE[id] = { id, name, lon, lat, px: project([lon, lat]), village: true, from }
}
export const NODE_IDS = Object.keys(NODE)

function makeEdge(a, b, via = []) {
  const lonlat = [[NODE[a].lon, NODE[a].lat], ...via, [NODE[b].lon, NODE[b].lat]]
  let km = 0
  const kmCum = [0]
  for (let i = 1; i < lonlat.length; i++) {
    km += haversine(lonlat[i - 1], lonlat[i])
    kmCum.push(km)
  }
  const pts = lonlat.map(project)
  return { a, b, km, kmCum, pts }
}

export const ROADS = ROAD_ROWS.map(([a, b, via]) => ({ ...makeEdge(a, b, via), kind: 'road' }))
export const SPURS = Object.entries(VILLAGE_ROWS).map(([id, row]) => ({ ...makeEdge(row[3], id), kind: 'spur' }))
export const EDGES = [...ROADS, ...SPURS]

const adj = {}
for (const id of NODE_IDS) adj[id] = []
for (const e of EDGES) {
  adj[e.a].push({ to: e.b, edge: e, forward: true })
  adj[e.b].push({ to: e.a, edge: e, forward: false })
}

// All-pairs shortest road distances (Floyd-Warshall; about 40 nodes) and the next hop towards any node
export const DIST = {}
export const NEXT = {}
for (const a of NODE_IDS) {
  DIST[a] = {}
  NEXT[a] = {}
  for (const b of NODE_IDS) DIST[a][b] = a === b ? 0 : Infinity
}
for (const e of EDGES) {
  DIST[e.a][e.b] = DIST[e.b][e.a] = e.km
  NEXT[e.a][e.b] = e.b
  NEXT[e.b][e.a] = e.a
}
for (const k of NODE_IDS) {
  for (const i of NODE_IDS) {
    for (const j of NODE_IDS) {
      const d = DIST[i][k] + DIST[k][j]
      if (d < DIST[i][j]) {
        DIST[i][j] = d
        NEXT[i][j] = NEXT[i][k]
      }
    }
  }
}

/** The edge from node `a` to its neighbour `b`, oriented in the direction of travel. */
export function hop(a, b) {
  const h = adj[a].find((x) => x.to === b)
  const e = h.edge
  if (h.forward) return { pts: e.pts, kmCum: e.kmCum, km: e.km, kind: e.kind }
  const n = e.pts.length
  return {
    pts: [...e.pts].reverse(),
    kmCum: e.kmCum.map((c) => e.km - c).reverse(),
    km: e.km,
    kind: e.kind,
  }
}

/** Position and heading (degrees, 0 = up) after travelling `km` along an oriented edge. */
export function pointOnHop(h, km) {
  const s = Math.max(0, Math.min(h.km, km))
  let i = 1
  while (i < h.kmCum.length - 1 && h.kmCum[i] < s) i++
  const seg = h.kmCum[i] - h.kmCum[i - 1] || 1
  const u = Math.max(0, Math.min(1, (s - h.kmCum[i - 1]) / seg))
  const [x0, y0] = h.pts[i - 1]
  const [x1, y1] = h.pts[i]
  return { x: x0 + (x1 - x0) * u, y: y0 + (y1 - y0) * u, angle: (Math.atan2(x1 - x0, -(y1 - y0)) * 180) / Math.PI }
}

/** Node ids from `a` to `b` along the shortest road (both included). */
export function pathNodes(a, b) {
  const out = [a]
  let cur = a
  let guard = 0
  while (cur !== b && guard++ < 100) {
    cur = NEXT[cur][b]
    out.push(cur)
  }
  return out
}
