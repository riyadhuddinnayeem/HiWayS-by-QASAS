import { useEffect, useState } from 'react'
import { Alert, Badge, Button, Card, Input, Select, Spinner } from '../../components/ui'
import { useAuth } from '../../lib/AuthContext'
import { api } from '../../lib/api'

export default function AdminUsers() {
  const { user: me } = useAuth()
  const [q, setQ] = useState('')
  const [role, setRole] = useState('')
  const [rows, setRows] = useState(null)
  const [error, setError] = useState('')
  const [busyId, setBusyId] = useState(null)

  useEffect(() => {
    const id = setTimeout(() => {
      const qs = new URLSearchParams()
      if (q.trim()) qs.set('q', q.trim())
      if (role) qs.set('role', role)
      api(`/api/admin/users?${qs}`).then((r) => { setRows(r); setError('') }).catch((e) => setError(e.message))
    }, 250)
    return () => clearTimeout(id)
  }, [q, role])

  const toggle = async (u) => {
    setBusyId(u.id)
    try {
      const updated = await api(`/api/admin/users/${u.id}`, { method: 'PATCH', body: { is_active: !u.is_active } })
      setRows((rs) => rs.map((r) => (r.id === u.id ? updated : r)))
      setError('')
    } catch (e) {
      setError(e.message)
    } finally {
      setBusyId(null)
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-3xl font-extrabold tracking-tight">Users</h1>
        <p className="mt-1 text-moss-700">Search, review and activate or deactivate accounts.</p>
      </div>
      <div className="flex flex-col gap-3 sm:flex-row">
        <Input placeholder="Search name, username or email" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Search users" />
        <div className="sm:w-48"><Select value={role} onChange={(e) => setRole(e.target.value)} aria-label="Filter by role">
          <option value="">All roles</option><option value="rider">Riders</option><option value="driver">Drivers</option><option value="admin">Admins</option>
        </Select></div>
      </div>
      <Alert>{error}</Alert>
      {!rows && !error && <Spinner />}
      {rows && (
        <Card className="overflow-x-auto">
          <table className="w-full min-w-[720px] text-left text-sm">
            <thead className="border-b border-moss-100 bg-moss-50 text-xs uppercase tracking-wider text-moss-600">
              <tr><th className="px-5 py-3.5">User</th><th className="px-5 py-3.5">Roles</th><th className="px-5 py-3.5">Joined</th><th className="px-5 py-3.5">Status</th><th className="px-5 py-3.5" /></tr>
            </thead>
            <tbody className="divide-y divide-moss-100">
              {rows.map((u) => (
                <tr key={u.id}>
                  <td className="px-5 py-3.5"><p className="font-bold">{u.full_name}</p><p className="text-xs text-moss-600">@{u.username} · {u.email}</p></td>
                  <td className="px-5 py-3.5"><div className="flex flex-wrap gap-1.5">
                    {u.is_admin && <Badge tone="dark">Admin</Badge>}{u.is_rider && <Badge>Rider</Badge>}{u.is_driver && <Badge tone="sand">Driver</Badge>}
                  </div></td>
                  <td className="px-5 py-3.5 text-moss-700">{new Date(u.created_at).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' })}</td>
                  <td className="px-5 py-3.5">{u.is_active ? <Badge>Active</Badge> : <Badge tone="clay">Deactivated</Badge>}</td>
                  <td className="px-5 py-3.5 text-right">
                    {u.id !== me.id && (
                      <Button variant={u.is_active ? 'danger' : 'secondary'} className="px-3.5 py-1.5 text-xs" disabled={busyId === u.id} onClick={() => toggle(u)}>
                        {u.is_active ? 'Deactivate' : 'Activate'}
                      </Button>
                    )}
                  </td>
                </tr>
              ))}
              {!rows.length && <tr><td colSpan="5" className="px-5 py-10 text-center text-moss-600">No users match.</td></tr>}
            </tbody>
          </table>
        </Card>
      )}
    </div>
  )
}
