import { useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { Alert, Button, Card, Field, Input } from '../components/ui'
import { api } from '../lib/api'
import { useAuth } from '../lib/AuthContext'
import useTitle from '../lib/useTitle'

export default function Signup() {
  useTitle('Sign up')
  const { register, loginWithOtp } = useAuth()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const startAsDriver = params.get('role') === 'driver'

  const [tab, setTab] = useState('password') // 'password' | 'otp'
  const [role, setRole] = useState(startAsDriver ? 'driver' : 'rider') // 'rider' | 'driver' | 'both'
  const [form, setForm] = useState({
    full_name: '',
    username: '',
    email: '',
    phone: '',
    password: '',
    driving_license: '',
  })
  const [otpSent, setOtpSent] = useState(false)
  const [devCode, setDevCode] = useState('')
  const [code, setCode] = useState('')
  const [state, setState] = useState({ busy: false, error: '', info: '' })

  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))
  const isRider = role === 'rider' || role === 'both'
  const isDriver = role === 'driver' || role === 'both'

  const submitPassword = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', info: '' })
    try {
      const user = await register({
        full_name: form.full_name.trim(),
        username: form.username.trim(),
        email: form.email.trim() || null,
        phone: form.phone.trim() || null,
        password: form.password,
        is_rider: isRider,
        is_driver: isDriver,
        driving_license: isDriver ? (form.driving_license.trim() || null) : null,
      })
      navigate(user.is_driver && !user.is_rider ? '/driver' : '/rider/book', { replace: true })
    } catch (err) {
      setState({ busy: false, error: err.message, info: '' })
    }
  }

  const sendOtp = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', info: '' })
    try {
      const res = await api('/api/auth/otp/send', {
        method: 'POST',
        auth: false,
        body: { phone_or_email: form.phone.trim(), purpose: 'login' },
      })
      setOtpSent(true)
      setDevCode(res?.dev_code || res?.code || '')
      setState({ busy: false, error: '', info: 'OTP sent to your phone. Complete signup below.' })
    } catch (err) {
      setState({ busy: false, error: err.message, info: '' })
    }
  }

  const verifyOtpSignup = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', info: '' })
    try {
      const user = await loginWithOtp({
        phone_or_email: form.phone.trim(),
        code: code.trim(),
        purpose: 'login',
        full_name: form.full_name.trim() || undefined,
        is_rider: isRider,
        is_driver: isDriver,
      })
      navigate(user?.is_driver && !user?.is_rider ? '/driver' : '/rider/book', { replace: true })
    } catch (err) {
      setState({ busy: false, error: err.message, info: '' })
    }
  }

  return (
    <div className="mx-auto max-w-lg px-5 py-12 sm:py-16">
      <Card className="p-6 sm:p-8">
        <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">Join HiWayS</p>
        <h1 className="mt-1.5 text-2xl font-extrabold tracking-tight text-moss-950">Create your account</h1>

        {/* Role Selector */}
        <div className="mt-5">
          <p className="mb-1.5 text-xs font-bold uppercase tracking-wider text-moss-600">I want to use HiWayS as</p>
          <div className="grid grid-cols-3 gap-2" role="radiogroup" aria-label="Account role">
            {[
              ['rider', 'Rider'],
              ['driver', 'Driver'],
              ['both', 'Both'],
            ].map(([k, l]) => (
              <button
                key={k}
                type="button"
                role="radio"
                aria-checked={role === k}
                onClick={() => setRole(k)}
                className={`rounded-xl border py-2 text-sm font-bold transition-colors ${role === k ? 'border-moss-900 bg-moss-900 text-white' : 'border-moss-200 bg-white text-moss-800 hover:bg-moss-50'}`}
              >
                {l}
              </button>
            ))}
          </div>
        </div>

        {/* Auth Method Tabs */}
        <div className="mt-4 grid grid-cols-2 rounded-xl bg-moss-100 p-1" role="tablist">
          <button
            type="button"
            role="tab"
            aria-selected={tab === 'password'}
            onClick={() => { setTab('password'); setState({ busy: false, error: '', info: '' }) }}
            className={`rounded-lg py-2 text-xs font-bold transition-colors ${tab === 'password' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700'}`}
          >
            Email / Password
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={tab === 'otp'}
            onClick={() => { setTab('otp'); setState({ busy: false, error: '', info: '' }) }}
            className={`rounded-lg py-2 text-xs font-bold transition-colors ${tab === 'otp' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700'}`}
          >
            Phone OTP
          </button>
        </div>

        {tab === 'password' ? (
          <form onSubmit={submitPassword} className="mt-5 space-y-4">
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Full name">
                <Input required minLength={2} value={form.full_name} onChange={set('full_name')} placeholder="Tariqul Islam" />
              </Field>
              <Field label="Username">
                <Input required minLength={3} value={form.username} onChange={set('username')} placeholder="tariqul_bd" />
              </Field>
            </div>
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Email">
                <Input required type="email" value={form.email} onChange={set('email')} placeholder="you@example.com" />
              </Field>
              <Field label="Phone" hint="Bangladesh mobile">
                <Input value={form.phone} onChange={set('phone')} placeholder="01712345678" />
              </Field>
            </div>
            <Field label="Password" hint="At least 8 characters">
              <Input required type="password" minLength={8} value={form.password} onChange={set('password')} />
            </Field>
            {isDriver && (
              <Field label="BRTA Driving Licence (optional now)" hint="You can also upload NID & licence docs inside Driver Vehicle & ID">
                <Input value={form.driving_license} onChange={set('driving_license')} placeholder="DK-0123456-C" />
              </Field>
            )}
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Creating account...' : 'Create account'}
            </Button>
          </form>
        ) : !otpSent ? (
          <form onSubmit={sendOtp} className="mt-5 space-y-4">
            <Field label="Full name">
              <Input required minLength={2} value={form.full_name} onChange={set('full_name')} placeholder="Tariqul Islam" />
            </Field>
            <Field label="Phone number">
              <Input required value={form.phone} onChange={set('phone')} placeholder="01712345678" />
            </Field>
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Sending OTP...' : 'Send 6-digit OTP'}
            </Button>
          </form>
        ) : (
          <form onSubmit={verifyOtpSignup} className="mt-5 space-y-4">
            <Alert kind="ok">{state.info}{devCode ? ` (Dev OTP: ${devCode})` : ''}</Alert>
            <Field label="6-digit OTP code">
              <Input required inputMode="numeric" maxLength={6} value={code} onChange={(e) => setCode(e.target.value)} className="text-center text-lg font-bold tracking-[0.25em] tabular-nums" />
            </Field>
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Creating account...' : 'Verify & create account'}
            </Button>
          </form>
        )}

        <p className="mt-6 text-center text-sm text-moss-700">
          Already have an account?{' '}
          <Link to="/login" className="font-bold text-moss-900 underline">Log in</Link>
        </p>
      </Card>
    </div>
  )
}
