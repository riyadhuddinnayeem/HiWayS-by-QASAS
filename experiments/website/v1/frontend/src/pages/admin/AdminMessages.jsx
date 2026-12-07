import { useState } from 'react'
import { Alert, Badge, Button, Card, Spinner } from '../../components/ui'
import { api } from '../../lib/api'
import useFetch from '../../lib/useFetch'

export default function AdminMessages() {
  const { data, error, loading, reload } = useFetch('/api/admin/messages')
  const [actionError, setActionError] = useState('')

  const mark = async (m) => {
    try {
      await api(`/api/admin/messages/${m.id}`, { method: 'PATCH', body: { is_read: !m.is_read } })
      setActionError('')
      reload()
    } catch (e) {
      setActionError(e.message)
    }
  }

  if (loading && !data) return <Spinner />
  if (error) return <Alert>{error}</Alert>

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-extrabold tracking-tight">Messages</h1>
        <p className="mt-1 text-moss-700">Contact form messages and car rental requests.</p>
      </div>
      <Alert>{actionError}</Alert>
      {!data.length && <Card className="p-10 text-center text-moss-600">No messages yet.</Card>}
      <div className="space-y-3">
        {data.map((m) => (
          <Card key={m.id} className={`p-5 ${m.is_read ? 'opacity-75' : ''}`}>
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <p className="font-bold">{m.name} {!m.is_read && <Badge tone="sand">New</Badge>}</p>
                <a href={`mailto:${m.email}`} className="text-xs text-moss-600 underline">{m.email}</a>
              </div>
              <div className="flex items-center gap-3">
                <time className="text-xs text-moss-600">{new Date(m.created_at).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</time>
                <Button variant="ghost" className="px-3 py-1.5 text-xs" onClick={() => mark(m)}>{m.is_read ? 'Mark unread' : 'Mark read'}</Button>
              </div>
            </div>
            <p className="mt-3 whitespace-pre-line text-sm leading-relaxed text-moss-800">{m.message}</p>
          </Card>
        ))}
      </div>
    </div>
  )
}
