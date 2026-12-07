import { useEffect, useRef, useState } from 'react'
import { Alert, Button, Input } from './ui'
import { api } from '../lib/api'
import { useAuth } from '../lib/AuthContext'
import { useRealtime } from '../lib/RealtimeContext'

/**
 * Slide-over real-time Chat & Phone Reveal drawer for a confirmed/onboard booking.
 */
export default function ChatDrawer({ bookingId, peerName, peerPhone, onClose }) {
  const { user } = useAuth()
  const { tick } = useRealtime()
  const [messages, setMessages] = useState([])
  const [phone, setPhone] = useState(peerPhone || '')
  const [loading, setLoading] = useState(true)
  const [body, setBody] = useState('')
  const [sending, setSending] = useState(false)
  const [error, setError] = useState('')
  const endRef = useRef(null)

  useEffect(() => {
    if (!bookingId || peerPhone) return
    api(`/api/bookings/${bookingId}/contact`)
      .then((res) => { if (res?.phone) setPhone(res.phone) })
      .catch(() => {})
  }, [bookingId, peerPhone])

  useEffect(() => {
    if (!bookingId) return
    api(`/api/bookings/${bookingId}/chat`)
      .then((res) => {
        setMessages(Array.isArray(res) ? res : (res?.messages || res?.items || []))
        setError('')
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [bookingId, tick])

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages.length])

  const send = async (e) => {
    e.preventDefault()
    const trimmed = body.trim()
    if (!trimmed) return
    setSending(true); setError('')
    try {
      const msg = await api(`/api/bookings/${bookingId}/chat`, { method: 'POST', body: { body: trimmed } })
      setMessages((prev) => [...prev, msg])
      setBody('')
    } catch (err) {
      setError(err.message)
    } finally {
      setSending(false)
    }
  }

  return (
    <div className="fixed inset-0 z-50 flex justify-end bg-moss-950/40 backdrop-blur-[1px]" role="dialog" aria-modal="true" aria-label={`Chat with ${peerName || 'trip partner'}`}>
      <div className="flex h-full w-full max-w-md flex-col bg-white shadow-2xl">
        <div className="flex items-center justify-between border-b border-moss-100 px-5 py-4">
          <div>
            <h2 className="text-base font-extrabold text-moss-950">{peerName || 'Trip chat'}</h2>
            <p className="text-xs text-moss-600">Booking #{bookingId} · End-to-end trip messaging</p>
          </div>
          <div className="flex items-center gap-2">
            {phone && (
              <a
                href={`tel:${phone}`}
                className="inline-flex items-center gap-1.5 rounded-full bg-moss-100 px-3 py-1.5 text-xs font-bold text-moss-900 hover:bg-moss-200"
              >
                <svg viewBox="0 0 24 24" className="h-3.5 w-3.5" fill="none" stroke="currentColor" strokeWidth="2.2"><path d="M22 16.92v3a2 2 0 01-2.18 2 19.79 19.79 0 01-8.63-3.07 19.5 19.5 0 01-6-6 19.79 19.79 0 01-3.07-8.67A2 2 0 014.11 2h3a2 2 0 012 1.72c.127.96.361 1.903.7 2.81a2 2 0 01-.45 2.11L8.09 9.91a16 16 0 006 6l1.27-1.27a2 2 0 012.11-.45c.907.339 1.85.573 2.81.7A2 2 0 0122 16.92z" /></svg>
                {phone}
              </a>
            )}
            <button
              type="button"
              onClick={onClose}
              aria-label="Close chat"
              className="flex h-8 w-8 items-center justify-center rounded-full text-moss-600 hover:bg-moss-100"
            >
              ✕
            </button>
          </div>
        </div>

        <div className="flex-1 space-y-3 overflow-y-auto bg-moss-50/50 p-4">
          {loading && <p className="text-center text-xs text-moss-600">Loading messages...</p>}
          {!loading && messages.length === 0 && (
            <div className="rounded-xl border border-moss-200/60 bg-white p-4 text-center text-xs text-moss-600">
              No messages yet. Coordinate pickup landmarks or ETA here.
            </div>
          )}
          {messages.map((m) => {
            const mine = m.sender_id === user?.id
            return (
              <div key={m.id || `${m.created_at}-${m.body}`} className={`flex ${mine ? 'justify-end' : 'justify-start'}`}>
                <div className={`max-w-[82%] rounded-2xl px-3.5 py-2 text-sm ${mine ? 'bg-moss-900 text-white' : 'border border-moss-200 bg-white text-moss-950'}`}>
                  <p className="whitespace-pre-wrap break-words">{m.body}</p>
                  {m.created_at && (
                    <p className={`mt-1 text-[10px] ${mine ? 'text-moss-300' : 'text-moss-500'}`}>
                      {new Date(m.created_at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                    </p>
                  )}
                </div>
              </div>
            )
          })}
          <div ref={endRef} />
        </div>

        {error && <div className="px-4 pt-2"><Alert>{error}</Alert></div>}

        <form onSubmit={send} className="flex items-center gap-2 border-t border-moss-100 bg-white p-3">
          <Input
            value={body}
            onChange={(e) => setBody(e.target.value)}
            placeholder="Write a message..."
            maxLength={500}
            disabled={sending}
          />
          <Button type="submit" disabled={sending || !body.trim()} className="shrink-0 px-4 py-2.5">
            Send
          </Button>
        </form>
      </div>
    </div>
  )
}
