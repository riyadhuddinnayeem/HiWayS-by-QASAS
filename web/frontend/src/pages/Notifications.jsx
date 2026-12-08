import { useState } from 'react'
import { Alert, Badge, Button, Card, Spinner } from '../components/ui'
import { api } from '../lib/api'
import { useRealtime } from '../lib/RealtimeContext'
import useFetch from '../lib/useFetch'
import useTitle from '../lib/useTitle'

export default function Notifications() {
  useTitle('Notifications')
  const { tick, setUnreadCount, toast, refresh } = useRealtime()
  const { data, loading, error } = useFetch('/api/notifications', tick)
  const [busy, setBusy] = useState(false)

  const list = Array.isArray(data) ? data : (data?.items || [])
  const unread = list.filter((n) => !n.read_at && !n.is_read)

  const markAllRead = async () => {
    setBusy(true)
    try {
      await api('/api/notifications/read-all', { method: 'POST' })
      setUnreadCount(0)
      toast('All notifications marked as read', 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusy(false)
    }
  }

  const markOneRead = async (id) => {
    try {
      await api(`/api/notifications/${id}/read`, { method: 'POST' })
      refresh()
    } catch { /* ignore */ }
  }

  return (
    <div className="mx-auto max-w-4xl space-y-6 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Notifications</h1>
          <p className="text-sm text-moss-600">Live updates for bids, confirmations, reminders, verifications, and payments.</p>
        </div>
        {unread.length > 0 && (
          <Button variant="outline" className="px-4 py-2 text-xs" disabled={busy} onClick={markAllRead}>
            Mark all read ({unread.length})
          </Button>
        )}
      </div>

      {loading && !data && <Spinner />}
      {error && <Alert>{error}</Alert>}

      {!loading && list.length === 0 && (
        <Card className="p-8 text-center text-sm text-moss-600">
          You&apos;re all caught up. No notifications yet.
        </Card>
      )}

      <div className="space-y-2.5">
        {list.map((n) => {
          const isUnread = !n.read_at && !n.is_read
          return (
            <Card
              key={n.id}
              className={`flex items-start justify-between gap-4 p-4 transition-colors ${isUnread ? 'border-moss-300 bg-moss-50/70' : ''}`}
            >
              <div>
                <div className="flex items-center gap-2">
                  {isUnread && <Badge tone="moss">New</Badge>}
                  {n.kind && <Badge tone="gray">{n.kind}</Badge>}
                  {n.created_at && <span className="text-xs text-moss-500">{new Date(n.created_at).toLocaleString()}</span>}
                </div>
                <p className="mt-1.5 text-sm font-bold text-moss-950">{n.title || 'HiWayS Alert'}</p>
                {n.body && <p className="mt-0.5 text-xs text-moss-700">{n.body}</p>}
              </div>
              {isUnread && (
                <button type="button" onClick={() => markOneRead(n.id)} className="shrink-0 text-xs font-semibold text-moss-700 hover:underline">
                  Mark read
                </button>
              )}
            </Card>
          )
        })}
      </div>
    </div>
  )
}
