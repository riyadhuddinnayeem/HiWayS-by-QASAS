import { useEffect, useState } from 'react'
import { Alert, Badge, Button, Card, Field, Input, Spinner } from '../../components/ui'
import { useAuth } from '../../lib/AuthContext'
import { api } from '../../lib/api'
import useFetch from '../../lib/useFetch'

function PermissionBoxes({ all, value, onChange, disabled }) {
  return (
    <div className="grid gap-2 sm:grid-cols-2">
      {all.map((p) => (
        <label key={p.code} className={`flex items-start gap-2.5 rounded-xl border px-3 py-2.5 text-sm ${value.includes(p.code) ? 'border-moss-600 bg-moss-50' : 'border-moss-200'} ${disabled ? 'opacity-60' : 'cursor-pointer'}`}>
          <input type="checkbox" disabled={disabled} className="mt-0.5 h-4 w-4 accent-moss-700" checked={value.includes(p.code)}
            onChange={(e) => onChange(e.target.checked ? [...value, p.code] : value.filter((c) => c !== p.code))} />
          <span><span className="block font-semibold">{p.code.replaceAll('_', ' ')}</span><span className="text-xs text-moss-600">{p.label}</span></span>
        </label>
      ))}
    </div>
  )
}

function AdminRow({ admin, all, me, onChanged }) {
  const [perms, setPerms] = useState(admin.permissions)
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const dirty = perms.join() !== admin.permissions.join()
  const self = admin.id === me.id

  const put = async (body, okText) => {
    setState({ busy: true, error: '', ok: '' })
    try {
      await api(`/api/admin/users/${admin.id}/admin`, { method: 'PUT', body })
      setState({ busy: false, error: '', ok: okText })
      onChanged()
    } catch (e) {
      setState({ busy: false, error: e.message, ok: '' })
    }
  }

  return (
    <Card className="p-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <p className="font-bold">{admin.full_name} {self && <Badge tone="sand">You</Badge>}</p>
          <p className="text-xs text-moss-600">@{admin.username} · {admin.email}</p>
        </div>
        <Button variant="danger" className="px-3.5 py-1.5 text-xs" disabled={state.busy || self}
          onClick={() => window.confirm(`Remove admin access from ${admin.full_name}?`) && put({ is_admin: false, permissions: [] }, 'Admin access removed.')}>
          Remove admin access
        </Button>
      </div>
      <div className="mt-4"><PermissionBoxes all={all} value={perms} onChange={setPerms} /></div>
      <div className="mt-4 space-y-3">
        <Alert>{state.error}</Alert>
        {state.ok && <Alert kind="ok">{state.ok}</Alert>}
        <Button variant="secondary" disabled={!dirty || state.busy} onClick={() => put({ is_admin: true, permissions: perms }, 'Permissions saved.')}>Save permissions</Button>
      </div>
    </Card>
  )
}

function NewAdminForm({ all, onCreated }) {
  const empty = { full_name: '', username: '', email: '', password: '', permissions: ['view_reports'] }
  const [form, setForm] = useState(empty)
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const submit = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', ok: '' })
    try {
      await api('/api/admin/admins', { method: 'POST', body: form })
      setForm(empty)
      setState({ busy: false, error: '', ok: 'New admin created.' })
      onCreated()
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  return (
    <Card className="p-6">
      <h2 className="text-lg font-bold">Create a new admin</h2>
      <form onSubmit={submit} className="mt-5 space-y-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Full name"><Input required minLength={2} value={form.full_name} onChange={set('full_name')} /></Field>
          <Field label="Username"><Input required minLength={3} value={form.username} onChange={set('username')} autoComplete="off" /></Field>
          <Field label="Email"><Input required type="email" value={form.email} onChange={set('email')} autoComplete="off" /></Field>
          <Field label="Temporary password" hint="At least 6 characters. Ask them to change it after the first login."><Input required type="password" minLength={6} value={form.password} onChange={set('password')} autoComplete="new-password" /></Field>
        </div>
        <fieldset><legend className="mb-2 text-sm font-semibold">Permissions</legend>
          <PermissionBoxes all={all} value={form.permissions} onChange={(permissions) => setForm({ ...form, permissions })} />
        </fieldset>
        <Alert>{state.error}</Alert>
        {state.ok && <Alert kind="ok">{state.ok}</Alert>}
        <Button type="submit" disabled={state.busy}>{state.busy ? 'Creating...' : 'Create admin'}</Button>
      </form>
    </Card>
  )
}

export default function AdminAdmins() {
  const { user: me, setUser } = useAuth()
  const admins = useFetch('/api/admin/admins')
  const perms = useFetch('/api/admin/permissions')

  // keep the signed-in admin's own permissions fresh after edits
  useEffect(() => {
    const mine = admins.data?.find((a) => a.id === me.id)
    if (mine && mine.permissions.join() !== me.permissions.join()) setUser(mine)
  }, [admins.data, me, setUser])

  if (admins.loading || perms.loading) return <Spinner />
  if (admins.error || perms.error) return <Alert>{admins.error || perms.error}</Alert>

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-extrabold tracking-tight">Admins & permissions</h1>
        <p className="mt-1 text-moss-700">Create admins and choose exactly what each one can do.</p>
      </div>
      <NewAdminForm all={perms.data} onCreated={admins.reload} />
      <h2 className="pt-2 text-lg font-bold">Current admins ({admins.data.length})</h2>
      <div className="space-y-4">
        {admins.data.map((a) => <AdminRow key={`${a.id}-${a.permissions.join()}`} admin={a} all={perms.data} me={me} onChanged={admins.reload} />)}
      </div>
    </div>
  )
}
