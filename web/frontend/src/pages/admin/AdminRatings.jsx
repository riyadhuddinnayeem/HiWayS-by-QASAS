import { useState } from 'react'
import { Stars } from '../../components/Stars'
import { Alert, Badge, Button, Card, Input, Select, Spinner } from '../../components/ui'
import { api } from '../../lib/api'
import useFetch from '../../lib/useFetch'

const PAGE = 25

function Row({ item, onChanged }) {
  const [reason, setReason] = useState('')
  const [asking, setAsking] = useState(false)
  const [state, setState] = useState({ busy: false, error: '' })

  const set = async (hidden) => {
    setState({ busy: true, error: '' })
    try {
      await api(`/api/admin/ratings/${item.id}/visibility`, { method: 'POST', body: { hidden, reason: hidden ? reason : null } })
      setAsking(false); setReason('')
      onChanged()
    } catch (e) {
      setState({ busy: false, error: e.message })
    }
  }

  return (
    <Card className={`p-5 ${item.is_hidden ? 'bg-gray-50 opacity-80' : ''}`}>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <Stars value={item.stars} size={16} />
            <strong>{item.rater.name || `User ${item.rater.id}`}</strong>
            <span className="text-moss-600">rated</span>
            <strong>{item.ratee.name || `User ${item.ratee.id}`}</strong>
            <Badge tone={item.as === 'driver' ? 'sand' : 'moss'}>as {item.as}</Badge>
            {item.is_hidden && <Badge tone="gray">hidden</Badge>}
          </div>
          <p className="mt-1 text-xs text-moss-600">@{item.rater.username} to @{item.ratee.username} · trip {item.booking_id} · {new Date(item.created_at).toLocaleString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })}</p>
        </div>
        <div>
          {item.is_hidden
            ? <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={state.busy} onClick={() => set(false)}>Show again</Button>
            : <Button variant="danger" className="px-4 py-1.5 text-xs" disabled={state.busy} onClick={() => setAsking((a) => !a)}>Hide</Button>}
        </div>
      </div>
      {item.comment ? <p className="mt-3 whitespace-pre-line rounded-xl bg-moss-50 p-3 text-sm text-moss-800">{item.comment}</p> : <p className="mt-3 text-xs text-moss-500">No comment.</p>}
      {item.is_hidden && item.hidden_reason && <p className="mt-2 text-xs text-moss-600">Hidden because: {item.hidden_reason}</p>}
      {asking && (
        <div className="mt-3 flex flex-wrap items-center gap-2">
          <Input value={reason} onChange={(e) => setReason(e.target.value)} maxLength={200} placeholder="Reason (optional)" aria-label="Reason for hiding" className="max-w-sm" />
          <Button className="px-4 py-2" disabled={state.busy} onClick={() => set(true)}>{state.busy ? '...' : 'Hide this rating'}</Button>
        </div>
      )}
      {state.error && <div className="mt-3"><Alert>{state.error}</Alert></div>}
    </Card>
  )
}

export default function AdminRatings() {
  const [filter, setFilter] = useState({ hidden: '', max: '', comment: false })
  const [page, setPage] = useState(0)
  const params = new URLSearchParams({ limit: PAGE, offset: page * PAGE })
  if (filter.hidden) params.set('hidden', filter.hidden)
  if (filter.max) params.set('max_stars', filter.max)
  if (filter.comment) params.set('with_comment', 'true')
  const { data, error, loading, reload } = useFetch(`/api/admin/ratings?${params}`)
  const change = (patch) => { setFilter((f) => ({ ...f, ...patch })); setPage(0) }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-extrabold tracking-tight">Ratings</h1>
        <p className="mt-1 text-moss-700">Review what riders and drivers say about each other. A hidden rating stops counting and is not shown to anyone.</p>
      </div>
      <div className="grid gap-3 rounded-2xl bg-moss-50 p-4 sm:grid-cols-3">
        <label className="text-sm font-semibold">Show
          <Select className="mt-1" value={filter.hidden} onChange={(e) => change({ hidden: e.target.value })}>
            <option value="">All ratings</option><option value="false">Visible only</option><option value="true">Hidden only</option>
          </Select>
        </label>
        <label className="text-sm font-semibold">Stars
          <Select className="mt-1" value={filter.max} onChange={(e) => change({ max: e.target.value })}>
            <option value="">Any</option><option value="2">2 or fewer</option><option value="3">3 or fewer</option>
          </Select>
        </label>
        <label className="flex items-end gap-2 pb-2.5 text-sm font-semibold">
          <input type="checkbox" className="h-4 w-4 accent-moss-700" checked={filter.comment} onChange={(e) => change({ comment: e.target.checked })} /> Only with a comment
        </label>
      </div>
      {error && <Alert>{error}</Alert>}
      {loading && !data && <Spinner />}
      {data && !data.items.length && <Card className="p-10 text-center text-moss-600">No ratings match.</Card>}
      <div className="space-y-3">{data?.items.map((i) => <Row key={`${i.id}-${i.is_hidden}`} item={i} onChanged={reload} />)}</div>
      {data && data.total > PAGE && (
        <div className="flex items-center justify-between text-sm text-moss-700">
          <span>{page * PAGE + 1}-{Math.min(data.total, (page + 1) * PAGE)} of {data.total}</span>
          <span className="flex gap-2">
            <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={page === 0} onClick={() => setPage((p) => p - 1)}>Previous</Button>
            <Button variant="outline" className="px-4 py-1.5 text-xs" disabled={(page + 1) * PAGE >= data.total} onClick={() => setPage((p) => p + 1)}>Next</Button>
          </span>
        </div>
      )}
    </div>
  )
}
