import { useState } from 'react'
import { Alert, Button, Field, Input } from './ui'
import { api } from '../lib/api'
import { useI18n } from '../lib/i18n'
import { useRealtime } from '../lib/RealtimeContext'

export default function SosModal({ rideId, bookingId, onClose }) {
  const { t } = useI18n()
  const { toast } = useRealtime()
  const [note, setNote] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [sent, setSent] = useState(false)

  const triggerSos = async (e) => {
    e.preventDefault()
    setBusy(true); setError('')
    let lat = null
    let lng = null
    if (navigator.geolocation) {
      await new Promise((resolve) => {
        navigator.geolocation.getCurrentPosition(
          (p) => { lat = p.coords.latitude; lng = p.coords.longitude; resolve() },
          () => resolve(),
          { timeout: 4000, enableHighAccuracy: true },
        )
      })
    }
    try {
      await api('/api/safety/sos', {
        method: 'POST',
        body: { ride_id: rideId || null, booking_id: bookingId || null, lat, lng, note: note.trim() || 'Emergency SOS triggered' },
      })
      setSent(true)
      toast('SOS Alert sent to HiWayS Safety Operations', 'error')
    } catch (err) {
      setError(err.message)
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-moss-950/60 p-4 backdrop-blur-[1px]" role="dialog" aria-modal="true" aria-label={t('sos.title')}>
      <div className="card-shadow w-full max-w-md rounded-2xl border border-clay-500/40 bg-white p-6">
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-xs font-bold uppercase tracking-wider text-clay-500">Safety Operations</p>
            <h2 className="mt-1 text-xl font-extrabold text-moss-950">{t('sos.title')}</h2>
          </div>
          <button type="button" onClick={onClose} className="rounded-full p-1 text-moss-500 hover:bg-moss-100" aria-label="Close">✕</button>
        </div>

        <a
          href="tel:999"
          className="mt-4 flex w-full items-center justify-center gap-2 rounded-xl bg-clay-500 px-4 py-3 text-sm font-extrabold text-white transition-colors hover:bg-red-700"
        >
          <svg viewBox="0 0 24 24" className="h-4 w-4" fill="none" stroke="currentColor" strokeWidth="2.4"><path d="M22 16.92v3a2 2 0 01-2.18 2 19.79 19.79 0 01-8.63-3.07 19.5 19.5 0 01-6-6 19.79 19.79 0 01-3.07-8.67A2 2 0 014.11 2h3a2 2 0 012 1.72c.127.96.361 1.903.7 2.81a2 2 0 01-.45 2.11L8.09 9.91a16 16 0 006 6l1.27-1.27a2 2 0 012.11-.45c.907.339 1.85.573 2.81.7A2 2 0 0122 16.92z" /></svg>
          {t('sos.call999')}
        </a>

        {sent ? (
          <div className="mt-4 space-y-3">
            <Alert kind="ok">
              SOS Alert dispatched to HiWayS Admin Operations with your live GPS coordinates and trip details. Stay on the line or dial 999 if in immediate danger.
            </Alert>
            <Button variant="outline" className="w-full" onClick={onClose}>Close</Button>
          </div>
        ) : (
          <form onSubmit={triggerSos} className="mt-4 space-y-3 border-t border-moss-100 pt-4">
            <p className="text-xs text-moss-700">
              Sending an SOS alert immediately notifies HiWayS Safety Admins with your current GPS location, vehicle plate, and driver/passenger profile.
            </p>
            <Field label="Brief note (optional)">
              <Input
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder="e.g., Driver deviated off highway, need assistance"
                maxLength={300}
              />
            </Field>
            <Alert>{error}</Alert>
            <div className="flex gap-2">
              <Button type="submit" variant="danger" disabled={busy} className="flex-1">
                {busy ? 'Sending SOS...' : 'Send SOS to HiWayS Admin'}
              </Button>
              <Button type="button" variant="outline" onClick={onClose}>Cancel</Button>
            </div>
          </form>
        )}
      </div>
    </div>
  )
}
