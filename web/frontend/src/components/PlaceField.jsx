import { useEffect, useId, useRef, useState } from 'react'
import { BD_DIVISIONS } from '../data/bdHierarchy'
import { POPULAR, addRecent, getRecent, matchCities, searchPlaces } from '../lib/places'

const SEARCH_DELAY = 350
const MIN_CHARS = 3

/**
 * Upgraded Bangladesh Location Picker:
 * - Instant search (local cities + Nominatim/API search)
 * - Saved Places section (when passed via savedPlaces prop)
 * - Division -> District -> Upazila/Hub hierarchy browser tab
 * - Map Pin Drop toggle ("Map")
 */
export default function PlaceField({
  label,
  value,
  onChange,
  active,
  onActivate,
  savedPlaces = [],
  pinColor = 'bg-moss-600',
  placeholder = 'Search town, area, or landmark',
}) {
  const id = useId()
  const inputRef = useRef(null)
  const seq = useRef(0)
  const focused = useRef(false)
  const [text, setText] = useState(value?.name || '')
  const [open, setOpen] = useState(false)
  const [tab, setTab] = useState('search') // 'search' | 'bd'
  const [divName, setDivName] = useState('')
  const [distName, setDistName] = useState('')
  const [hi, setHi] = useState(-1)
  const [remote, setRemote] = useState({ items: [], loading: false, error: false })

  useEffect(() => { if (!focused.current) setText(value?.name || '') }, [value?.name])

  const q = text.trim()
  const browsing = q.length < MIN_CHARS || q === value?.name

  useEffect(() => {
    if (!open || tab !== 'search' || browsing) { setRemote({ items: [], loading: false, error: false }); return undefined }
    const mine = ++seq.current
    setRemote((r) => ({ ...r, loading: true, error: false }))
    const timer = setTimeout(async () => {
      try {
        const items = await searchPlaces(q)
        if (mine === seq.current) setRemote({ items, loading: false, error: false })
      } catch {
        if (mine === seq.current) setRemote({ items: [], loading: false, error: true })
      }
    }, SEARCH_DELAY)
    return () => clearTimeout(timer)
  }, [q, open, tab, browsing])

  useEffect(() => { setHi(-1) }, [q, remote.items, tab])

  const sections = []
  if (browsing) {
    if (savedPlaces?.length) {
      sections.push({
        title: 'Saved places',
        items: savedPlaces.map((s) => ({ name: s.name, detail: s.label || 'Saved', lat: s.lat, lng: s.lng })),
      })
    }
    const recent = open ? getRecent() : []
    if (recent.length) sections.push({ title: 'Recent', items: recent })
    sections.push({ title: 'Popular cities', items: POPULAR.filter((p) => !recent.some((r) => r.name === p.name)) })
  } else {
    const cities = matchCities(q)
    const places = remote.items.filter((p) => !cities.some((c) => c.name.toLowerCase() === p.name.toLowerCase()))
    if (cities.length) sections.push({ title: 'Cities', items: cities })
    if (places.length) sections.push({ title: 'Places', items: places })
  }
  const options = sections.flatMap((s) => s.items)

  const choose = (p) => {
    onChange({ name: p.name, detail: p.detail || '', lat: p.lat, lng: p.lng })
    addRecent(p)
    setText(p.name)
    setOpen(false)
    focused.current = false
    inputRef.current?.blur()
  }

  const onKeyDown = (e) => {
    if (tab !== 'search') {
      if (e.key === 'Escape') setOpen(false)
      return
    }
    if (e.key === 'ArrowDown') { e.preventDefault(); setOpen(true); setHi((i) => Math.min(options.length - 1, i + 1)) }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setHi((i) => Math.max(-1, i - 1)) }
    else if (e.key === 'Enter' && open && hi >= 0 && options[hi]) { e.preventDefault(); choose(options[hi]) }
    else if (e.key === 'Escape') { setOpen(false) }
  }

  const activeDiv = BD_DIVISIONS.find((d) => d.name === divName)
  const activeDist = activeDiv?.districts.find((d) => d.name === distName)

  let index = -1
  return (
    <div>
      {label && <label htmlFor={id} className="mb-1.5 block text-sm font-semibold text-moss-900">{label}</label>}
      <div className="flex gap-2">
        <div className="relative min-w-0 flex-1">
          <input
            id={id}
            ref={inputRef}
            role="combobox"
            aria-expanded={open}
            aria-controls={`${id}-list`}
            aria-autocomplete="list"
            aria-activedescendant={hi >= 0 ? `${id}-opt-${hi}` : undefined}
            autoComplete="off"
            value={text}
            placeholder={placeholder}
            onChange={(e) => { setText(e.target.value); setTab('search'); setOpen(true) }}
            onFocus={(e) => { focused.current = true; setOpen(true); e.target.select() }}
            onBlur={() => { focused.current = false; setOpen(false); setText(value?.name || '') }}
            onKeyDown={onKeyDown}
            className="w-full rounded-xl border border-moss-200 bg-white py-2.5 pl-3.5 pr-9 text-sm text-moss-950 placeholder:text-moss-400 focus:border-moss-600 focus:outline-none focus:ring-2 focus:ring-moss-300/60"
          />
          {value && (
            <button
              type="button"
              aria-label={`Clear ${label || 'place'}`}
              onMouseDown={(e) => e.preventDefault()}
              onClick={() => { onChange(null); setText(''); inputRef.current?.focus() }}
              className="absolute right-2 top-1/2 flex h-6 w-6 -translate-y-1/2 items-center justify-center rounded-full text-moss-500 hover:bg-moss-100 hover:text-moss-900"
            >
              <svg viewBox="0 0 20 20" className="h-3.5 w-3.5" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round"><path d="M5 5l10 10M15 5L5 15" /></svg>
            </button>
          )}

          {open && (
            <div
              id={`${id}-list`}
              role="listbox"
              aria-label={`${label || 'Location'} suggestions`}
              onMouseDown={(e) => e.preventDefault()}
              className="card-shadow absolute z-40 mt-1 max-h-80 w-full overflow-auto rounded-xl border border-moss-200 bg-white"
            >
              <div className="sticky top-0 z-10 flex border-b border-moss-100 bg-moss-50/95 p-1 backdrop-blur">
                <button
                  type="button"
                  onClick={() => setTab('search')}
                  className={`flex-1 rounded-lg py-1.5 text-xs font-bold transition-colors ${tab === 'search' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-600 hover:text-moss-900'}`}
                >
                  Search & Saved
                </button>
                <button
                  type="button"
                  onClick={() => setTab('bd')}
                  className={`flex-1 rounded-lg py-1.5 text-xs font-bold transition-colors ${tab === 'bd' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-600 hover:text-moss-900'}`}
                >
                  BD Division / District
                </button>
              </div>

              {tab === 'search' ? (
                <div className="py-1">
                  {sections.map((s) => (
                    <div key={s.title}>
                      <p className="px-3.5 pb-1 pt-2 text-[11px] font-bold uppercase tracking-wider text-moss-500">{s.title}</p>
                      {s.items.map((p) => {
                        index += 1
                        const i = index
                        return (
                          <div
                            key={`${s.title}-${p.name}-${p.lat}-${p.lng}`}
                            id={`${id}-opt-${i}`}
                            role="option"
                            aria-selected={hi === i}
                            onClick={() => choose(p)}
                            onMouseEnter={() => setHi(i)}
                            className={`cursor-pointer px-3.5 py-2 ${hi === i ? 'bg-moss-100' : 'hover:bg-moss-50'}`}
                          >
                            <p className="text-sm font-semibold text-moss-950">{p.name}</p>
                            {p.detail && <p className="truncate text-xs text-moss-600">{p.detail}</p>}
                          </div>
                        )
                      })}
                    </div>
                  ))}
                  {!browsing && remote.loading && <p className="px-3.5 py-2 text-xs text-moss-600" role="status">Searching...</p>}
                  {!browsing && remote.error && <p className="px-3.5 py-2 text-xs font-medium text-sand-700" role="status">Place search unavailable. Use BD Division or Map pin.</p>}
                  {!browsing && !remote.loading && !remote.error && options.length === 0 && <p className="px-3.5 py-2 text-xs text-moss-600" role="status">No place found. Try BD Division or Map pin.</p>}
                </div>
              ) : (
                <div className="p-2.5 text-sm">
                  {!activeDiv ? (
                    <div className="grid grid-cols-2 gap-1.5">
                      {BD_DIVISIONS.map((d) => (
                        <button
                          key={d.name}
                          type="button"
                          onClick={() => { setDivName(d.name); setDistName('') }}
                          className="rounded-lg border border-moss-100 bg-moss-50/70 px-3 py-2 text-left transition-colors hover:border-moss-300 hover:bg-moss-100"
                        >
                          <p className="font-semibold text-moss-950">{d.name}</p>
                          <p className="text-[11px] text-moss-600">{d.bn} · {d.districts.length} districts</p>
                        </button>
                      ))}
                    </div>
                  ) : !activeDist ? (
                    <div>
                      <button type="button" onClick={() => setDivName('')} className="mb-2 text-xs font-bold text-moss-600 hover:text-moss-950">← All Divisions</button>
                      <p className="mb-1.5 text-xs font-bold uppercase tracking-wider text-moss-500">{activeDiv.name} Division</p>
                      <div className="grid grid-cols-2 gap-1.5">
                        {activeDiv.districts.map((dist) => (
                          <button
                            key={dist.name}
                            type="button"
                            onClick={() => setDistName(dist.name)}
                            className="rounded-lg border border-moss-100 bg-white px-3 py-2 text-left text-xs font-semibold text-moss-900 hover:border-moss-300 hover:bg-moss-50"
                          >
                            {dist.name} ({dist.upazilas.length})
                          </button>
                        ))}
                      </div>
                    </div>
                  ) : (
                    <div>
                      <div className="mb-2 flex items-center gap-2 text-xs font-bold text-moss-600">
                        <button type="button" onClick={() => { setDivName(''); setDistName('') }} className="hover:text-moss-950">Divisions</button>
                        <span>/</span>
                        <button type="button" onClick={() => setDistName('')} className="hover:text-moss-950">{activeDiv.name}</button>
                        <span>/</span>
                        <span className="text-moss-950">{activeDist.name}</span>
                      </div>
                      <div className="space-y-1">
                        {activeDist.upazilas.map((u) => (
                          <button
                            key={u.name}
                            type="button"
                            onClick={() => choose({ name: u.name, detail: `${activeDist.name}, ${activeDiv.name}`, lat: u.lat, lng: u.lng })}
                            className="flex w-full items-center justify-between rounded-lg px-3 py-2 text-left text-sm font-semibold text-moss-900 hover:bg-moss-100"
                          >
                            <span>{u.name}</span>
                            <span className="text-xs font-normal text-moss-500">Select</span>
                          </button>
                        ))}
                      </div>
                    </div>
                  )}
                </div>
              )}
            </div>
          )}
        </div>
        {onActivate && (
          <button
            type="button"
            onClick={onActivate}
            aria-pressed={active}
            className={`flex shrink-0 items-center gap-2 rounded-xl border px-3.5 text-sm font-semibold transition-colors ${active ? 'border-moss-800 bg-moss-800 text-white' : 'border-moss-200 bg-white text-moss-800 hover:bg-moss-50'}`}
          >
            <span className={`h-2.5 w-2.5 rounded-full ${active ? 'bg-white' : pinColor}`} />
            Map
          </button>
        )}
      </div>
      {value?.detail && value.detail !== 'City' && <p className="mt-1 truncate text-xs text-moss-600">{value.detail}</p>}
    </div>
  )
}
