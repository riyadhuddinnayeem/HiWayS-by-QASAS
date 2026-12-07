import { useEffect, useState } from 'react'
import { Alert, Badge, Button, Card, Field, Input, Spinner } from './ui'
import { useAuth } from '../lib/AuthContext'
import { useRealtime } from '../lib/RealtimeContext'
import { api } from '../lib/api'
import useFetch from '../lib/useFetch'

const MAX_FILE_BYTES = 600 * 1024

function readAsDataUrl(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => resolve(reader.result)
    reader.onerror = () => reject(new Error('Could not read file'))
    reader.readAsDataURL(file)
  })
}

const STATUS_BADGE = {
  pending: { tone: 'sand', label: 'Pending review' },
  approved: { tone: 'moss', label: 'Verified driver' },
  rejected: { tone: 'clay', label: 'Action required' },
}

export default function DriverVerificationCard() {
  const { user, setUser } = useAuth()
  const realtime = useRealtime()
  const [rk, setRk] = useState(0)
  const { data: v, loading, error } = useFetch('/api/drivers/me/verification', (realtime?.tick || 0) + rk)

  const [form, setForm] = useState({
    license_number: user.driving_license || '',
    license_expiry: '',
    nid_number: '',
    license_doc_data: null,
    license_doc_name: '',
    vehicle_doc_data: null,
    vehicle_doc_name: '',
  })
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const [editing, setEditing] = useState(false)

  useEffect(() => {
    if (v) {
      setForm({
        license_number: v.license_number || user.driving_license || '',
        license_expiry: v.license_expiry || '',
        nid_number: v.nid_number || '',
        license_doc_data: null,
        license_doc_name: v.license_doc_name || '',
        vehicle_doc_data: null,
        vehicle_doc_name: v.vehicle_doc_name || '',
      })
    }
  }, [v, user.driving_license])

  if (!user.is_driver) return null
  if (loading && v === undefined) return <Card className="p-6"><Spinner /></Card>

  const pickFile = (field) => async (e) => {
    const file = e.target.files?.[0]
    if (!file) return
    if (file.size > MAX_FILE_BYTES) {
      setState({ busy: false, error: 'Each document must be 600 KB or smaller (PNG, JPG, WEBP, or PDF).', ok: '' })
      e.target.value = ''
      return
    }
    try {
      const dataUrl = await readAsDataUrl(file)
      setState((s) => ({ ...s, error: '' }))
      setForm((f) => ({
        ...f,
        [`${field}_data`]: dataUrl,
        [`${field}_name`]: file.name,
      }))
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  const submit = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', ok: '' })
    try {
      const payload = {
        license_number: form.license_number,
        license_expiry: form.license_expiry || null,
        nid_number: form.nid_number || null,
      }
      if (form.license_doc_data) {
        payload.license_doc_data = form.license_doc_data
        payload.license_doc_name = form.license_doc_name
      }
      if (form.vehicle_doc_data) {
        payload.vehicle_doc_data = form.vehicle_doc_data
        payload.vehicle_doc_name = form.vehicle_doc_name
      }
      const saved = await api('/api/drivers/me/verification', { method: 'PUT', body: payload })
      setUser({ ...user, driving_license: saved.license_number })
      setEditing(false)
      setRk((k) => k + 1)
      setState({ busy: false, error: '', ok: 'Documents submitted for admin verification.' })
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  const badge = v ? STATUS_BADGE[v.status] || { tone: 'gray', label: v.status } : { tone: 'gray', label: 'Not submitted' }
  const showForm = !v || editing || v.status === 'rejected'

  return (
    <Card className="p-6">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <div className="flex flex-wrap items-center gap-2.5">
            <h2 className="text-lg font-bold">Driver & vehicle verification</h2>
            <Badge tone={badge.tone}>{badge.label}</Badge>
          </div>
          <p className="mt-1 text-sm text-moss-700">
            Submit your BRTA driving licence and vehicle registration documents so passengers see a Verified badge on your bids.
          </p>
        </div>
        {v && !showForm && (
          <Button variant="outline" className="px-4 py-1.5 text-xs" onClick={() => setEditing(true)}>
            Update documents
          </Button>
        )}
      </div>

      {error && <div className="mt-4"><Alert>{error}</Alert></div>}
      {v?.status === 'rejected' && (
        <div className="mt-4">
          <Alert>Verification was declined{v.admin_note ? `: ${v.admin_note}` : '. Please check your documents and submit again.'}</Alert>
        </div>
      )}
      {v?.status === 'approved' && v.admin_note && (
        <p className="mt-3 rounded-xl bg-moss-50 px-4 py-2.5 text-xs text-moss-800">Admin note: {v.admin_note}</p>
      )}

      {v && !showForm && (
        <dl className="mt-4 grid gap-3 rounded-2xl bg-moss-50 p-4 text-sm sm:grid-cols-3">
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">Licence number</dt>
            <dd className="mt-0.5 font-bold">{v.license_number}</dd>
          </div>
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">Licence expiry</dt>
            <dd className="mt-0.5 font-semibold">{v.license_expiry || 'Not specified'}</dd>
          </div>
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wider text-moss-600">Uploaded files</dt>
            <dd className="mt-0.5 text-xs font-medium text-moss-800">
              {[v.has_license_doc && (v.license_doc_name || 'Licence doc'), v.has_vehicle_doc && (v.vehicle_doc_name || 'Vehicle doc')].filter(Boolean).join(', ') || 'Numbers only'}
            </dd>
          </div>
        </dl>
      )}

      {showForm && (
        <form onSubmit={submit} className="mt-5 space-y-4">
          <div className="grid gap-4 sm:grid-cols-3">
            <Field label="Driving licence number">
              <Input
                required
                minLength={4}
                placeholder="DK-0123456-C"
                value={form.license_number}
                onChange={(e) => setForm({ ...form, license_number: e.target.value })}
              />
            </Field>
            <Field label="Licence expiry date" hint="Optional">
              <Input
                type="date"
                value={form.license_expiry}
                onChange={(e) => setForm({ ...form, license_expiry: e.target.value })}
              />
            </Field>
            <Field label="National ID (NID)" hint="Optional">
              <Input
                placeholder="10 or 17 digits"
                value={form.nid_number}
                onChange={(e) => setForm({ ...form, nid_number: e.target.value })}
              />
            </Field>
          </div>

          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Driving licence scan / photo" hint="PNG, JPG, WEBP or PDF up to 600 KB">
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp,application/pdf"
                onChange={pickFile('license_doc')}
                className="block w-full rounded-xl border border-moss-200 bg-white px-3 py-2 text-xs text-moss-800 file:mr-3 file:rounded-lg file:border-0 file:bg-moss-900 file:px-3 file:py-1.5 file:text-xs file:font-semibold file:text-white hover:file:bg-moss-800"
              />
              {form.license_doc_name && <span className="mt-1 block text-xs text-moss-700">Selected: {form.license_doc_name}</span>}
            </Field>
            <Field label="Vehicle registration / tax token" hint="PNG, JPG, WEBP or PDF up to 600 KB">
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp,application/pdf"
                onChange={pickFile('vehicle_doc')}
                className="block w-full rounded-xl border border-moss-200 bg-white px-3 py-2 text-xs text-moss-800 file:mr-3 file:rounded-lg file:border-0 file:bg-moss-900 file:px-3 file:py-1.5 file:text-xs file:font-semibold file:text-white hover:file:bg-moss-800"
              />
              {form.vehicle_doc_name && <span className="mt-1 block text-xs text-moss-700">Selected: {form.vehicle_doc_name}</span>}
            </Field>
          </div>

          <Alert>{state.error}</Alert>
          {state.ok && <Alert kind="ok">{state.ok}</Alert>}
          <div className="flex flex-wrap items-center gap-2">
            <Button type="submit" disabled={state.busy}>
              {state.busy ? 'Submitting...' : v ? 'Resubmit for verification' : 'Submit for verification'}
            </Button>
            {editing && (
              <Button type="button" variant="ghost" onClick={() => setEditing(false)}>
                Cancel
              </Button>
            )}
          </div>
        </form>
      )}
      {!showForm && state.ok && <div className="mt-4"><Alert kind="ok">{state.ok}</Alert></div>}
    </Card>
  )
}

