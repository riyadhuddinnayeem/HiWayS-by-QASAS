import { useState } from 'react'
import RatingsSummary from '../components/RatingsSummary'
import { Alert, Badge, Button, Card, Field, Input, Select } from '../components/ui'
import { api } from '../lib/api'
import { useAuth } from '../lib/AuthContext'
import { LangToggle, useI18n } from '../lib/i18n'
import useTitle from '../lib/useTitle'

export default function AccountSettings() {
  useTitle('Account Settings')
  const { user, setUser } = useAuth()
  const { lang, setLang } = useI18n()

  const [form, setForm] = useState({
    full_name: user?.full_name || '',
    phone: user?.phone || '',
    is_rider: Boolean(user?.is_rider),
    is_driver: Boolean(user?.is_driver),
    gender: user?.gender || '',
    preferred_lang: user?.preferred_lang || lang,
  })
  const [state, setState] = useState({ busy: false, error: '', ok: '' })

  const [pw, setPw] = useState({ current_password: '', new_password: '' })
  const [pwState, setPwState] = useState({ busy: false, error: '', ok: '' })

  const saveProfile = async (e) => {
    e.preventDefault()
    if (!form.is_rider && !form.is_driver && !user?.is_admin) {
      setState({ busy: false, error: 'Select at least one role (Rider or Driver).', ok: '' })
      return
    }
    setState({ busy: true, error: '', ok: '' })
    try {
      const updated = await api('/api/auth/me', {
        method: 'PATCH',
        body: {
          full_name: form.full_name.trim(),
          phone: form.phone.trim() || null,
          is_rider: form.is_rider,
          is_driver: form.is_driver,
          gender: form.gender || null,
          preferred_lang: form.preferred_lang,
        },
      })
      setUser(updated)
      setLang(form.preferred_lang)
      setState({ busy: false, error: '', ok: 'Account settings saved.' })
    } catch (err) {
      setState({ busy: false, error: err.message, ok: '' })
    }
  }

  const changePassword = async (e) => {
    e.preventDefault()
    setPwState({ busy: true, error: '', ok: '' })
    try {
      await api('/api/auth/change-password', { method: 'POST', body: pw })
      setPw({ current_password: '', new_password: '' })
      setPwState({ busy: false, error: '', ok: 'Password updated successfully.' })
    } catch (err) {
      setPwState({ busy: false, error: err.message, ok: '' })
    }
  }

  return (
    <div className="mx-auto max-w-4xl space-y-6 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Account Settings</h1>
          <p className="text-sm text-moss-600">Manage your profile, Rider/Driver roles, language preference, and password.</p>
        </div>
        <div className="flex items-center gap-2">
          {user?.phone_verified && <Badge tone="moss">Phone Verified</Badge>}
          <LangToggle />
        </div>
      </div>

      <Card className="p-5 sm:p-6">
        <h2 className="text-lg font-extrabold">Profile & Roles</h2>
        <form onSubmit={saveProfile} className="mt-4 space-y-4">
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Full name">
              <Input required value={form.full_name} onChange={(e) => setForm({ ...form, full_name: e.target.value })} />
            </Field>
            <Field label="Phone number">
              <Input value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} placeholder="01712345678" />
            </Field>
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Gender (used for Women-Only Pool eligibility)">
              <Select value={form.gender} onChange={(e) => setForm({ ...form, gender: e.target.value })}>
                <option value="">Prefer not to say</option>
                <option value="female">Female</option>
                <option value="male">Male</option>
                <option value="other">Other</option>
              </Select>
            </Field>
            <Field label="App Language">
              <Select value={form.preferred_lang} onChange={(e) => setForm({ ...form, preferred_lang: e.target.value })}>
                <option value="en">English</option>
                <option value="bn">বাংলা (Bangla)</option>
              </Select>
            </Field>
          </div>

          <div className="flex flex-wrap gap-6 rounded-2xl bg-moss-50 p-4 text-sm font-semibold">
            <label className="flex items-center gap-2">
              <input type="checkbox" checked={form.is_rider} onChange={(e) => setForm({ ...form, is_rider: e.target.checked })} className="h-4 w-4 accent-moss-800" />
              Rider Mode
            </label>
            <label className="flex items-center gap-2">
              <input type="checkbox" checked={form.is_driver} onChange={(e) => setForm({ ...form, is_driver: e.target.checked })} className="h-4 w-4 accent-moss-800" />
              Driver Mode
            </label>
          </div>

          <Alert>{state.error}</Alert>
          {state.ok && <Alert kind="ok">{state.ok}</Alert>}
          <Button type="submit" disabled={state.busy}>{state.busy ? 'Saving...' : 'Save Changes'}</Button>
        </form>
      </Card>

      <RatingsSummary />

      <Card className="p-5 sm:p-6">
        <h2 className="text-lg font-extrabold">Change Password</h2>
        <form onSubmit={changePassword} className="mt-4 space-y-4">
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Current password">
              <Input required type="password" value={pw.current_password} onChange={(e) => setPw({ ...pw, current_password: e.target.value })} />
            </Field>
            <Field label="New password" hint="Minimum 8 characters">
              <Input required type="password" minLength={8} value={pw.new_password} onChange={(e) => setPw({ ...pw, new_password: e.target.value })} />
            </Field>
          </div>
          <Alert>{pwState.error}</Alert>
          {pwState.ok && <Alert kind="ok">{pwState.ok}</Alert>}
          <Button type="submit" variant="outline" disabled={pwState.busy}>{pwState.busy ? 'Updating...' : 'Update Password'}</Button>
        </form>
      </Card>
    </div>
  )
}
