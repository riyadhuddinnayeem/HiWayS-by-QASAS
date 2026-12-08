import { useState } from 'react'
import { Link } from 'react-router-dom'
import { Alert, Button, Card, Field, Input } from '../components/ui'
import { api } from '../lib/api'
import useTitle from '../lib/useTitle'

export default function ForgotPassword() {
  useTitle('Reset Password')
  const [step, setStep] = useState(1) // 1 = request code, 2 = reset, 3 = done
  const [identifier, setIdentifier] = useState('')
  const [code, setCode] = useState('')
  const [devCode, setDevCode] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [state, setState] = useState({ busy: false, error: '' })

  const requestReset = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '' })
    try {
      const res = await api('/api/auth/forgot-password', {
        method: 'POST',
        auth: false,
        body: { phone_or_email: identifier.trim() },
      })
      setDevCode(res?.dev_code || res?.code || '')
      setStep(2)
      setState({ busy: false, error: '' })
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  const confirmReset = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '' })
    try {
      await api('/api/auth/reset-password', {
        method: 'POST',
        auth: false,
        body: { phone_or_email: identifier.trim(), code: code.trim(), new_password: newPassword },
      })
      setStep(3)
      setState({ busy: false, error: '' })
    } catch (err) {
      setState({ busy: false, error: err.message })
    }
  }

  return (
    <div className="mx-auto max-w-md px-5 py-12 sm:py-16">
      <Card className="p-6 sm:p-8">
        <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">Account Recovery</p>
        <h1 className="mt-1.5 text-2xl font-extrabold tracking-tight text-moss-950">Reset your password</h1>

        {step === 1 && (
          <form onSubmit={requestReset} className="mt-5 space-y-4">
            <Field label="Phone number or email">
              <Input required value={identifier} onChange={(e) => setIdentifier(e.target.value)} placeholder="01712345678 or you@example.com" />
            </Field>
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Sending code...' : 'Send reset OTP'}
            </Button>
          </form>
        )}

        {step === 2 && (
          <form onSubmit={confirmReset} className="mt-5 space-y-4">
            <Alert kind="ok">Reset code sent to {identifier}.{devCode ? ` (Dev OTP: ${devCode})` : ''}</Alert>
            <Field label="6-digit reset OTP">
              <Input required inputMode="numeric" maxLength={6} value={code} onChange={(e) => setCode(e.target.value)} className="text-center text-lg font-bold tracking-[0.25em] tabular-nums" />
            </Field>
            <Field label="New password" hint="At least 8 characters">
              <Input required type="password" minLength={8} value={newPassword} onChange={(e) => setNewPassword(e.target.value)} />
            </Field>
            <Alert>{state.error}</Alert>
            <Button type="submit" disabled={state.busy} className="w-full py-2.5">
              {state.busy ? 'Updating...' : 'Set new password'}
            </Button>
          </form>
        )}

        {step === 3 && (
          <div className="mt-5 space-y-4">
            <Alert kind="ok">Password updated successfully. You can now sign in with your new password.</Alert>
            <Button to="/login" className="w-full py-2.5">Go to login</Button>
          </div>
        )}

        <p className="mt-6 text-center text-sm text-moss-700">
          Remembered it? <Link to="/login" className="font-bold text-moss-900 underline">Back to login</Link>
        </p>
      </Card>
    </div>
  )
}
