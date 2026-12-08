import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react'
import { money } from '../components/ui'
import { useAuth } from './AuthContext'
import { api, tokenStore } from './api'

const RealtimeContext = createContext(null)

const place = (p) => p?.name || 'Pickup'

// What to tell the user for each server event
const MESSAGES = {
  'request.new': (d) => ({ text: `New request: ${place(d.pickup)} to ${d.dropoff?.name || 'drop-off'} for ${money(d.offered_fare)}`, tone: 'info' }),
  'bid.countered': (d) => ({ text: `${d.driver?.first_name || 'A driver'} offers ${money(d.amount)} (you offered ${money(d.offered_fare)})`, tone: 'info' }),
  'bid.rejected': (d) => ({ text: d.reason ? `Bid not accepted: ${d.reason}` : 'Your bid was not accepted', tone: 'warn' }),
  'bid.withdrawn': () => ({ text: 'A driver withdrew their bid', tone: 'warn' }),
  'request.cancelled': () => ({ text: 'A request you bid on was cancelled', tone: 'warn' }),
  'booking.confirmed': () => ({ text: 'Booking confirmed', tone: 'ok' }),
  'booking.pickedup': () => ({ text: 'You have been picked up. Have a safe trip!', tone: 'ok' }),
  'booking.completed': (d) => ({ text: `Trip complete. Your fare is ${money(d.final_fare)}`, tone: 'ok' }),
  'booking.cancelled': () => ({ text: 'A booking was cancelled', tone: 'warn' }),
  'booking.reminder': (d) => ({ text: d.for === 'driver' ? `Pickup due in ${d.minutes} minutes. Check your ride.` : `Reminder: your pickup is in ${d.minutes} minutes`, tone: 'info' }),
  'ride.started': () => ({ text: 'Your ride has started', tone: 'ok' }),
  'ride.route_updated': (d) => ({
    text: d.summary ? `Driver switched route: ${d.summary}` : 'Driver switched to an alternate road route',
    tone: 'info',
  }),
  'rating.received': (d) => ({ text: `You received a ${d.stars}-star rating${d.as === 'driver' ? ' as a driver' : ' as a passenger'}`, tone: 'ok' }),
  'verification.decided': (d) => ({
    text: d.status === 'approved' ? 'Your driver documents have been verified!' : `Driver verification update: ${d.admin_note || 'please check your documents'}`,
    tone: d.status === 'approved' ? 'ok' : 'warn',
  }),
  'chat.message': (d) => ({
    text: `${d.sender_name || 'New message'}: ${(d.body || '').slice(0, 70)}`,
    tone: 'info',
  }),
  'sos.alert': (d) => ({
    text: `SOS Alert${d.ride_id ? ` on Ride #${d.ride_id}` : ''}${d.note ? `: ${d.note}` : ' — Immediate attention required'}`,
    tone: 'error',
  }),
  'rental.updated': (d) => ({
    text: `Rental #${d.rental_id || d.id || ''} updated: ${(d.status || 'changed').replace('_', ' ')}`,
    tone: 'info',
  }),
  'notification.new': (d) => ({
    text: d.title || d.body || 'New notification',
    tone: 'info',
  }),
}

function buildWsUrl(queryParam) {
  const base = import.meta.env.VITE_API_URL
  const origin = base ? new URL(base) : window.location
  const scheme = origin.protocol === 'https:' ? 'wss' : 'ws'
  return `${scheme}://${origin.host}/ws?${queryParam}`
}

async function resolveWsUrl(token) {
  try {
    const res = await api('/api/ws/ticket', { method: 'POST' })
    if (res?.ticket) return buildWsUrl(`ticket=${encodeURIComponent(res.ticket)}`)
  } catch {
    // Graceful fallback when backend only supports ?token=
  }
  return buildWsUrl(`token=${encodeURIComponent(token)}`)
}

export function RealtimeProvider({ children }) {
  const { user } = useAuth()
  const [status, setStatus] = useState('offline')
  const [tick, setTick] = useState(0)
  const [locations, setLocations] = useState({})
  const [lastEvent, setLastEvent] = useState(null)
  const [unreadCount, setUnreadCount] = useState(0)
  const [toasts, setToasts] = useState([])
  const toastId = useRef(0)

  const toast = useCallback((text, tone = 'info') => {
    const id = ++toastId.current
    setToasts((t) => [...t.slice(-3), { id, text, tone }])
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 6000)
  }, [])

  // Fetch initial unread notification count gracefully
  useEffect(() => {
    if (!user) { setUnreadCount(0); return }
    api('/api/notifications?unread_only=true')
      .then((res) => {
        const list = Array.isArray(res) ? res : (res?.items || [])
        setUnreadCount(typeof res?.unread_count === 'number' ? res.unread_count : list.filter((n) => !n.read_at && !n.is_read).length)
      })
      .catch(() => {})
  }, [user, tick])

  useEffect(() => {
    const token = tokenStore.get()
    if (!user || !token) { setStatus('offline'); return undefined }
    let ws
    let closed = false
    let retry = 0
    let ping
    let timer

    const connect = async () => {
      if (closed) return
      setStatus('connecting')
      const url = await resolveWsUrl(token)
      if (closed) return
      ws = new WebSocket(url)
      ws.onopen = () => {
        retry = 0
        setStatus('online')
        ping = setInterval(() => ws.readyState === 1 && ws.send('ping'), 25000)
      }
      ws.onmessage = (m) => {
        let ev
        try { ev = JSON.parse(m.data) } catch { return }
        if (ev.type === 'hello') return
        if (ev.type === 'ride.location') {
          setLocations((l) => ({ ...l, [ev.data.ride_id]: { lat: ev.data.lat, lng: ev.data.lng, at: ev.ts } }))
          return
        }
        setLastEvent({ type: ev.type, data: ev.data || {}, ts: ev.ts || Date.now() })
        if (ev.type === 'notification.new') {
          setUnreadCount((c) => c + 1)
        }
        const msg = MESSAGES[ev.type]?.(ev.data || {})
        if (msg) toast(msg.text, msg.tone)
        setTick((t) => t + 1)
      }
      ws.onclose = () => {
        clearInterval(ping)
        if (closed) return
        setStatus('offline')
        retry += 1
        timer = setTimeout(connect, Math.min(15000, 1000 * 2 ** retry))
      }
      ws.onerror = () => ws.close()
    }
    connect()
    return () => {
      closed = true
      clearTimeout(timer)
      clearInterval(ping)
      ws?.close()
    }
  }, [user, toast])

  const refresh = useCallback(() => setTick((t) => t + 1), [])
  const value = useMemo(
    () => ({ status, tick, locations, lastEvent, unreadCount, setUnreadCount, toast, refresh }),
    [status, tick, locations, lastEvent, unreadCount, toast, refresh],
  )
  const tones = {
    info: 'border-moss-300 bg-white text-moss-900',
    ok: 'border-moss-600 bg-moss-800 text-white',
    warn: 'border-sand-300 bg-sand-100 text-sand-700',
    error: 'border-clay-500/40 bg-clay-100 text-clay-500',
  }
  return (
    <RealtimeContext.Provider value={value}>
      {children}
      <div className="pointer-events-none fixed bottom-20 right-4 z-50 flex w-[min(92vw,22rem)] flex-col gap-2 md:bottom-4" role="status" aria-live="polite">
        {toasts.map((t) => (
          <div key={t.id} className={`card-shadow pointer-events-auto rounded-xl border px-4 py-3 text-sm font-medium ${tones[t.tone]}`}>{t.text}</div>
        ))}
      </div>
    </RealtimeContext.Provider>
  )
}

export const useRealtime = () => useContext(RealtimeContext)
