import { useState } from 'react'
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { Alert, Button, Card, Field, Input } from '../components/ui'
import { api } from '../lib/api'
import { useAuth } from '../lib/AuthContext'
import useTitle from '../lib/useTitle'

function landingPath(user, next) {
  if (next && next.startsWith('/')) return next
  if (user?.is_admin && !user.is_rider && !user.is_driver) return '/admin'
  if (user?.is_driver && !user.is_rider) return '/driver'
  return '/rider/book'
}

export default function Login() {
  useTitle('Log in')
  const { login, loginWithOtp } = useAuth()
  const navigate = useNavigate()
  const location = useLocation()
  const [params] = useSearchParams()
  const asAdmin = params.get('as') === 'admin'
  const next = params.get('next') || location.state?.from || ''

  const [tab, setTab] = useState(asAdmin ? 'password' : 'otp') // 'otp' | 'password'
  const [identifier, setIdentifier] = useState('')
  const [password, setPassword] = useState('')

  // OTP state
  const [phone, setPhone] = useState('')
  const [otpSent, setOtpSent] = useState(false)
  const [devCode, setDevCode] = useState('')
  const [code, setCode] = useState('')

  const [state, setState] = useState({ busy: false, error: '', info: '' })

  const submitPassword = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', info: '' })
    try {
      const user = await login(identifier.trim(), password)
      navigate(asAdmin && user.is_admin ? '/admin' : landingPath(user, next), { replace: true })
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
        body: { phone_or_email: phone.trim(), purpose: 'login' },
      })
      setOtpSent(true)
      setDevCode(res?.dev_code || res?.code || '')
      setState({ busy: false, error: '', info: 'Verification code sent. Enter the 6-digit OTP below.' })
    } catch (err) {
      setState({ busy: false, error: err.message, info: '' })
    }
  }

  const verifyOtp = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', info: '' })
    try {
      const user = await loginWithOtp({ phone_or_email: phone.trim(), code: code.trim(), purpose: 'login' })
      navigate(landingPath(user, next), { replace: true })
    } catch (err) {
      setState({ busy: false, error: err.message, info: '' })
    }
  }

  return (
    <div className="mx-auto max-w-md px-5 py-12 sm:py-16">
      <Card className="p-6 sm:p-8">
        <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">
          {asAdmin ? 'Admin Portal' : 'Welcome back'}
        </p>
        <h1 className="mt-1.5 text-2xl font-extrabold tracking-tight text-moss-950">
          {asAdmin ? 'Admin sign in' : 'Sign in to HiWayS'}
        </h1>

        {!asAdmin && (
          <div className="mt-5 grid grid-cols-2 rounded-xl bg-moss-100 p-1" role="tablist">
            <button
              type="button"
              role="tab"
              aria-selected={tab === 'otp'}
              onClick={() => { setTab('otp'); setState({ busy: false, error: '', info: '' }) }}
              className={`rounded-lg py-2 text-xs font-bold transition-colors ${tab === 'otp' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700 hover:text-moss-950'}`}
            >
              Phone OTP
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={tab === 'password'}
              onClick={() => { setTab('password'); setState({ busy: false, error: '', info: '' }) }}
              className={`rounded-lg py-2 text-xs font-bold transition-colors ${tab === 'password' ? 'bg-white text-moss-950 shadow-xs' : 'text-moss-700 hover:text-moss-950'}`}
            >
              Email / Password
            </button>
          </div>
        )}

        {tab === 'otp' && !asAdmin ? (
          !otpSent ? (
            <form onSubmit={sendOtp} className="mt-5 space-y-4">
              <Field label="Phone number or email" hint="e.g. 017XXXXXXXX or you@example.com">
                <Input required value={phone} onChange={(e) => setPhone(e.target.value)} placeholder="01712345678" autoComplete="tel" />
              </Field>
              <Alert>{state.error}</Alert>
              <Button type="submit" disabled={state.busy} className="w-full py-2.5">
                {state.busy ? 'Sending code...' : 'Send 6-digit OTP'}
              </Button>
            </form>
          ) : (
            <form onSubmit={verifyOtp} className="mt-5 space-y-4">
              <Alert kind="ok">{state.info}{devCode ? ` (Dev OTP: ${devCode})` : ''}</Alert>
              <Field label="Enter 6-digit OTP">
                <Input required inputMode="numeric" maxLength={6} value={code} onChange={(e) => setCode(e.target.value)} placeholder="123456" className="text-center text-lg font-bold tracking-[0.25em] tabular-nums" />
              </Field>
              <Alert>{state.error}</Alert>
              <Button type="submit" disabled={state.busy} className="w-full py-2.5">
                {state.busy ? 'Verifying...' : 'Verify & sign in'}
              </Button>
              <button type="button" onClick={() => { setOtpSent(false); setCode('') }} className="w-full text-center text-xs font-semibold text-moss-600 hover:text-moss-950">
                Change phone number or resend
              </button>
            </form>
          )
        ) : (
          <form onSubmit={submitPassword} className="mt-5 space-y-4">
            <Field label="Email, phone, or username">
              <Input required value={identifier} onChange={(e) => setIdentifier(e.target.value)} placeholder="you@example.com" autoComplete="username" />
            </Field>
            <Field label="Password">
              <Input required type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" />
            </Field>
            <div className="text-right">
              <Link to="/forgot-password" className="text-xs font-semibold text-moss-700 hover:text-moss-950 hover:underline">
                Forgot password?
              </Link>
            </div>
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Signing in...' : 'Log in'}
            </Button>
          </form>
        )}

        <p className="mt-6 text-center text-sm text-moss-700">
          New to HiWayS?{' '}
          <Link to="/signup" className="font-bold text-moss-900 underline">Create an account</Link>
        </p>
      </Card>
    </div>
  )
}
