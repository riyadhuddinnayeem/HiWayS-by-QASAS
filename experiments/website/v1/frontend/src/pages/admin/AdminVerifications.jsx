import { useState } from 'react'
import { Alert, Badge, Button, Card, Input, Select, Spinner } from '../../components/ui'
import { api } from '../../lib/api'
import useFetch from '../../lib/useFetch'

const TONES = {
  pending: 'sand',
  approved: 'moss',
  rejected: 'clay',
}

function DocPreview({ title, name, dataUrl }) {
  const [open, setOpen] = useState(false)
  if (!dataUrl) {
    return <span className="text-xs text-moss-600">{title}: none uploaded</span>
  }
  const isPdf = dataUrl.startsWith('data:application/pdf')
  return (
    <div>
      <button
        type="button"
        onClick={() => setOpen((o) => !o)}
        className="rounded-lg border border-moss-300 bg-white px-3 py-1.5 text-xs font-semibold text-moss-900 hover:bg-moss-50"
      >
        {open ? `Hide ${title}` : `View ${title}`} {name ? `(${name})` : ''}
      </button>
      {open && (
        <div className="mt-2 overflow-hidden rounded-xl border border-moss-200 bg-white p-2">
          {isPdf ? (
            <a href={dataUrl} download={name || 'document.pdf'} className="text-xs font-semibold text-moss-800 underline">
              Download PDF ({name || 'document.pdf'})
            </a>
          ) : (
            <img src={dataUrl} alt={title} className="max-h-72 rounded-lg object-contain" />
          )}
        </div>
      )}
    </div>
  )
}

function VerificationRow({ item, onChanged }) {
  const [note, setNote] = useState(item.admin_note || '')
  const [state, setState] = useState({ busy: '', error: '' })

  const decide = async (status) => {
    setState({ busy: status, error: '' })
    try {
      await api(`/api/admin/verifications/${item.driver_id}/decision`, {
        method: 'POST',
        body: { status, admin_note: note || null },
      })
      onChanged()
      setState({ busy: '', error: '' })
    } catch (e) {
      setState({ busy: '', error: e.message })
    }
  }

  const d = item.driver
  const v = item.vehicle

  return (
    <Card className="p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <strong className="text-base">{d ? d.full_name : `Driver #${item.driver_id}`}</strong>
            {d && <span className="text-sm text-moss-600">@{d.username}</span>}
            <Badge tone={TONES[item.status] || 'gray'}>{item.status}</Badge>
          </div>
          <p className="mt-1 text-xs text-moss-600">
            {d?.email} {d?.phone ? `· ${d.phone}` : ''} · submitted{' '}
            {new Date(item.submitted_at).toLocaleString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })}
          </p>
        </div>
        {v ? (
          <Badge tone="moss">{v.category} · {v.model || 'Vehicle'} · {v.plate}</Badge>
        ) : (
          <Badge tone="gray">No vehicle registered yet</Badge>
        )}
      </div>

      <dl className="mt-4 grid gap-3 rounded-xl bg-moss-50 p-3.5 text-sm sm:grid-cols-3">
        <div>
          <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">Licence number</dt>
          <dd className="mt-0.5 font-bold">{item.license_number}</dd>
        </div>
        <div>
          <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">Expiry date</dt>
          <dd className="mt-0.5 font-semibold">{item.license_expiry || 'Not provided'}</dd>
        </div>
        <div>
          <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">NID number</dt>
          <dd className="mt-0.5 font-semibold">{item.nid_number || 'Not provided'}</dd>
        </div>
      </dl>

      <div className="mt-3 flex flex-wrap gap-3">
        <DocPreview title="Driving licence" name={item.license_doc_name} dataUrl={item.license_doc_data} />
        <DocPreview title="Vehicle document" name={item.vehicle_doc_name} dataUrl={item.vehicle_doc_data} />
      </div>

      <div className="mt-4 flex flex-wrap items-center gap-2 border-t border-moss-100 pt-4">
        <Input
          value={note}
          onChange={(e) => setNote(e.target.value)}
          maxLength={280}
          placeholder="Admin note or reason (optional)"
          aria-label="Admin note"
          className="max-w-md flex-1"
        />
        <Button
          className="px-4 py-2 text-xs"
          disabled={!!state.busy}
          onClick={() => decide('approved')}
        >
          {state.busy === 'approved' ? '...' : 'Approve'}
        </Button>
        <Button
          variant="danger"
          className="px-4 py-2 text-xs"
          disabled={!!state.busy}
          onClick={() => decide('rejected')}
        >
          {state.busy === 'rejected' ? '...' : 'Reject'}
        </Button>
      </div>
      {state.error && <div className="mt-3"><Alert>{state.error}</Alert></div>}
    </Card>
  )
}

export default function AdminVerifications() {
  const [statusFilter, setStatusFilter] = useState('')
  const path = statusFilter ? `/api/admin/verifications?status=${statusFilter}` : '/api/admin/verifications'
  const { data, error, loading, reload } = useFetch(path)

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-3xl font-extrabold tracking-tight">Driver verifications</h1>
          <p className="mt-1 text-moss-700">Inspect driving licences and vehicle registration documents submitted by drivers.</p>
        </div>
        <label className="text-sm font-semibold">
          Status
          <Select className="mt-1" value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)}>
            <option value="">All submissions</option>
            <option value="pending">Pending review</option>
            <option value="approved">Approved</option>
            <option value="rejected">Rejected</option>
          </Select>
        </label>
      </div>

      {error && <Alert>{error}</Alert>}
      {loading && !data && <Spinner />}
      {data && !data.length && (
        <Card className="p-10 text-center text-moss-600">No driver verification submissions match this filter.</Card>
      )}
      <div className="space-y-4">
        {data?.map((item) => (
          <VerificationRow key={`${item.driver_id}-${item.status}-${item.reviewed_at || ''}`} item={item} onChanged={reload} />
        ))}
      </div>
    </div>
  )
}

