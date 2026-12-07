import { useState } from 'react'
import DriverVerificationCard from '../components/DriverVerificationCard'
import RatingsSummary from '../components/RatingsSummary'
import { Alert, Badge, Button, Card, Field, Input } from '../components/ui'
import { useAuth } from '../lib/AuthContext'
import { api } from '../lib/api'
import useTitle from '../lib/useTitle'

function RolesCard() {
  const { user, setUser } = useAuth()
  const [roles, setRoles] = useState({ rider: user.is_rider, driver: user.is_driver })
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const changed = roles.rider !== user.is_rider || roles.driver !== user.is_driver

  const save = async () => {
    setState({ busy: true, error: '', ok: '' })
    try {
      setUser(await api('/api/auth/me', { method: 'PATCH', body: { is_rider: roles.rider, is_driver: roles.driver } }))
      setState({ busy: false, error: '', ok: 'Your roles were updated.' })
    } catch (e) {
      setState({ busy: false, error: e.message, ok: '' })
    }
  }

  return (
    <Card className="p-6">
      <h2 className="text-lg font-bold">Your roles</h2>
      <p className="mt-1 text-sm text-moss-700">You can ride, drive, or do both with the same account.</p>
      <div className="mt-5 grid gap-3 sm:grid-cols-2">
        {[['rider', 'Rider', 'Post trips and accept driver bids'], ['driver', 'Driver', 'Bid on requests along your route']].map(([k, t, d]) => (
          <label key={k} className={`flex cursor-pointer items-start gap-3 rounded-2xl border p-4 ${roles[k] ? 'border-moss-700 bg-moss-50' : 'border-moss-200'}`}>
            <input type="checkbox" className="mt-1 h-4 w-4 accent-moss-700" checked={roles[k]} onChange={(e) => setRoles({ ...roles, [k]: e.target.checked })} />
            <span><span className="block font-bold">{t}</span><span className="text-xs text-moss-700">{d}</span></span>
          </label>
        ))}
      </div>
      <div className="mt-4 space-y-3">
        <Alert>{state.error}</Alert>
        {state.ok && <Alert kind="ok">{state.ok}</Alert>}
        <Button onClick={save} disabled={!changed || state.busy}>{state.busy ? 'Saving...' : 'Save roles'}</Button>
      </div>
    </Card>
  )
}

function ProfileCard() {
  const { user, setUser } = useAuth()
  const [form, setForm] = useState({ full_name: user.full_name, phone: user.phone || '', driving_license: user.driving_license || '' })
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const save = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', ok: '' })
    try {
      setUser(await api('/api/auth/me', { method: 'PATCH', body: { full_name: form.full_name, phone: form.phone, driving_license: form.driving_license } }))
      setState({ busy: false, error: '', ok: 'Profile saved.' })
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  return (
    <Card className="p-6">
      <h2 className="text-lg font-bold">Profile</h2>
      <form onSubmit={save} className="mt-5 space-y-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Full name"><Input required minLength={2} value={form.full_name} onChange={set('full_name')} /></Field>
          <Field label="Phone"><Input type="tel" value={form.phone} onChange={set('phone')} /></Field>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Username"><Input value={user.username} disabled /></Field>
          <Field label="Email"><Input value={user.email} disabled /></Field>
        </div>
        {user.is_driver && (
          <Field label="Driving licence number" hint="Optional for now. It will become required for drivers in a later update.">
            <Input value={form.driving_license} onChange={set('driving_license')} />
          </Field>
        )}
        <Alert>{state.error}</Alert>
        {state.ok && <Alert kind="ok">{state.ok}</Alert>}
        <Button type="submit" disabled={state.busy}>{state.busy ? 'Saving...' : 'Save profile'}</Button>
      </form>
    </Card>
  )
}

function PasswordCard() {
  const [form, setForm] = useState({ current_password: '', new_password: '', confirm: '' })
  const [state, setState] = useState({ busy: false, error: '', ok: '' })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const save = async (e) => {
    e.preventDefault()
    if (form.new_password !== form.confirm) return setState({ busy: false, error: 'The new passwords do not match.', ok: '' })
    setState({ busy: true, error: '', ok: '' })
    try {
      await api('/api/auth/change-password', { method: 'POST', body: { current_password: form.current_password, new_password: form.new_password } })
      setForm({ current_password: '', new_password: '', confirm: '' })
      setState({ busy: false, error: '', ok: 'Password changed.' })
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  return (
    <Card className="p-6">
      <h2 className="text-lg font-bold">Change password</h2>
      <form onSubmit={save} className="mt-5 space-y-4">
        <Field label="Current password"><Input required type="password" autoComplete="current-password" value={form.current_password} onChange={set('current_password')} /></Field>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="New password"><Input required type="password" minLength={6} autoComplete="new-password" value={form.new_password} onChange={set('new_password')} /></Field>
          <Field label="Confirm new password"><Input required type="password" minLength={6} autoComplete="new-password" value={form.confirm} onChange={set('confirm')} /></Field>
        </div>
        <Alert>{state.error}</Alert>
        {state.ok && <Alert kind="ok">{state.ok}</Alert>}
        <Button type="submit" variant="secondary" disabled={state.busy}>{state.busy ? 'Saving...' : 'Update password'}</Button>
      </form>
    </Card>
  )
}

export default function Dashboard() {
  useTitle('My dashboard')
  const { user } = useAuth()
  return (
    <div className="mx-auto max-w-4xl px-5 py-10 sm:py-14">
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-3xl font-extrabold tracking-tight">Hello, {user.full_name.split(' ')[0]}</h1>
        {user.is_rider && <Badge tone="moss">Rider</Badge>}
        {user.is_driver && <Badge tone="sand">Driver</Badge>}
      </div>
      <p className="mt-2 text-moss-700">Manage your HiWayS account.</p>

      <Card className="mt-8 border-dashed bg-moss-50 p-6">
        <h2 className="text-lg font-bold">Trips and bidding</h2>
        <p className="mt-1 text-sm leading-relaxed text-moss-700">
          Post a request with your own fare, answer driver bids, or find passengers along your route.
        </p>
        <div className="mt-4"><Button to="/trips">{user.is_driver && !user.is_rider ? 'Open Drive and bid' : 'Open my trips'}</Button></div>
      </Card>

      <div className="mt-6 space-y-6">
        <RatingsSummary />
        <DriverVerificationCard />
        <RolesCard />
        <ProfileCard />
        <PasswordCard />
      </div>
    </div>
  )
}
