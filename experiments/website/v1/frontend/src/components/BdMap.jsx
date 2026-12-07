import { memo } from 'react'
import { GEO } from '../data/bangladeshGeo.js'
import { BRIDGES, NODE, NODE_IDS, ROADS, SPURS } from '../data/network.js'
import { project } from '../data/bangladesh.js'

// The map itself: sea, neighbours, divisions, districts, rivers, rail, roads, bridges and city names.
// It never changes, so it is drawn once (memo) and the animation only redraws what moves on top of it.
const TONES = ['var(--color-moss-100)', 'var(--color-moss-200)', '#eaf0e5', '#dbe6d4']
const line = (pts) => 'M' + pts.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L')
const ROAD_PATHS = ROADS.map((e) => line(e.pts)).join('')
const SPUR_PATHS = SPURS.map((e) => line(e.pts)).join('')

function BdMap() {
  return (
    <g>
      <defs>
        <filter id="bd-land-shadow" x="-5%" y="-5%" width="110%" height="110%">
          <feDropShadow dx="0" dy="4" stdDeviation="5" floodColor="#243125" floodOpacity="0.16" />
        </filter>
      </defs>
      <rect x="-20" y="-20" width="500" height="680" fill="var(--color-sea)" />
      {GEO.neighbours.map((d, i) => <path key={i} d={d} fill="var(--color-neighbour)" stroke="var(--color-moss-200)" strokeWidth="0.6" />)}

      <path d={GEO.outline} fill="var(--color-moss-100)" filter="url(#bd-land-shadow)" />
      {GEO.divisions.map((d) => <path key={d.name} d={d.path} fill={TONES[d.tone]} />)}
      {/* districts: thin borders; divisions: stronger borders */}
      {GEO.districts.map((d) => <path key={d.name} d={d.path} fill="none" stroke="#fff" strokeWidth="0.45" strokeOpacity="0.95" strokeLinejoin="round" />)}
      {GEO.divisions.map((d) => <path key={d.name} d={d.path} fill="none" stroke="var(--color-moss-400)" strokeWidth="1.1" strokeLinejoin="round" />)}
      <path d={GEO.outline} fill="none" stroke="var(--color-moss-600)" strokeWidth="1.5" strokeLinejoin="round" />

      {/* rivers */}
      {GEO.rivers.map((r, i) => <path key={i} d={r.path} fill="none" stroke="var(--color-water-400)" strokeWidth={Math.max(0.9, r.w * 0.55)} strokeLinecap="round" strokeLinejoin="round" opacity="0.95" />)}

      {/* railway */}
      <path d={GEO.rail} fill="none" stroke="var(--color-moss-700)" strokeWidth="0.6" opacity="0.8" />
      <path d={GEO.rail} fill="none" stroke="var(--color-moss-700)" strokeWidth="2.4" strokeDasharray="0.7 3.6" opacity="0.75" />

      {/* roads (the cars drive on these) and the side roads to villages */}
      <path d={SPUR_PATHS} fill="none" stroke="var(--color-moss-500)" strokeWidth="1" strokeDasharray="2 3" strokeLinecap="round" opacity="0.8" />
      <path d={ROAD_PATHS} fill="none" stroke="var(--color-moss-500)" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" opacity="0.55" />
      <path d={ROAD_PATHS} fill="none" stroke="#fbfdf9" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" />

      {/* bridges */}
      {BRIDGES.map((b) => {
        const [x, y] = project([b.lon, b.lat])
        return (
          <g key={b.name}>
            <rect x={x - 4.2} y={y - 2.2} width="8.4" height="4.4" rx="1.4" fill="#fff" stroke={b.rail ? 'var(--color-moss-700)' : 'var(--color-water-400)'} strokeWidth="1.1" transform={`rotate(-35 ${x} ${y})`} />
            {b.major && (
              <text x={x - 7} y={y + (b.name.startsWith('Padma') ? 11 : -6)} textAnchor="end" fontSize="6.4" fontWeight="600" fill="#4f7480" stroke="#fff" strokeWidth="2" paintOrder="stroke">{b.name}</text>
            )}
          </g>
        )
      })}

      {/* division names */}
      {GEO.divisions.map((d) => (
        <text key={d.name} x={d.label[0]} y={d.label[1]} textAnchor="middle" fontSize="8" fontWeight="800" letterSpacing="1.6" fill="var(--color-moss-700)" opacity="0.38">{d.name.toUpperCase()}</text>
      ))}

      {/* villages and cities */}
      {NODE_IDS.map((id) => {
        const n = NODE[id]
        if (n.bridge) return null
        const [x, y] = n.px
        if (n.village) return <circle key={id} cx={x} cy={y} r="1.6" fill="var(--color-moss-500)" opacity="0.7" />
        const left = n.label === 'left'
        return (
          <g key={id}>
            <circle cx={x} cy={y} r={n.big ? 3.3 : 2.2} fill={n.big ? 'var(--color-moss-800)' : 'var(--color-moss-600)'} stroke="#fff" strokeWidth="1" />
            <text x={x + (left ? -6 : 6)} y={y + 2.6} textAnchor={left ? 'end' : 'start'} fontSize={n.big ? 8.4 : 6.8} fontWeight={n.big ? 700 : 600}
              fill="var(--color-moss-900)" stroke="#fff" strokeWidth="2.4" paintOrder="stroke" opacity={n.big ? 1 : 0.85}>{n.name}</text>
          </g>
        )
      })}
    </g>
  )
}

export default memo(BdMap)
