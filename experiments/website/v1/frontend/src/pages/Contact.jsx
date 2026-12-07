import { useState } from 'react'
import { Alert, Button, Card, Field, Input, PageHeader } from '../components/ui'
import { useAuth } from '../lib/AuthContext'
import { api } from '../lib/api'
import useTitle from '../lib/useTitle'

export default function Contact() {
  useTitle('Contact')
  const { user } = useAuth()
  const [form, setForm] = useState({ name: user?.full_name || '', email: user?.email || '', message: '' })
  const [state, setState] = useState({ busy: false, error: '', done: false })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))

  const submit = async (e) => {
    e.preventDefault()
    setState({ busy: true, error: '', done: false })
    try {
      await api('/api/contact', { method: 'POST', body: form, auth: false })
      setState({ busy: false, error: '', done: true })
      setForm((f) => ({ ...f, message: '' }))
    } catch (err) {
      setState({ busy: false, error: err.message, done: false })
    }
  }

  return (
    <>
      <PageHeader eyebrow="Contact" title="Talk to the HiWayS team">
        Questions, feedback or partnership ideas. Send us a message and we will get back to you by email.
      </PageHeader>
      <Card className="mx-auto max-w-xl p-6 sm:p-8">
        <form onSubmit={submit} className="space-y-4">
          <Field label="Your name"><Input required minLength={2} value={form.name} onChange={set('name')} autoComplete="name" /></Field>
          <Field label="Email"><Input required type="email" value={form.email} onChange={set('email')} autoComplete="email" /></Field>
          <Field label="Message">
            <textarea required minLength={5} maxLength={4000} rows={5} value={form.message} onChange={set('message')}
              className="w-full rounded-xl border border-moss-200 bg-white px-3.5 py-2.5 text-sm focus:border-moss-600 focus:outline-none focus:ring-2 focus:ring-moss-300/60" />
          </Field>
          <Alert>{state.error}</Alert>
          {state.done && <Alert kind="ok">Thank you. Your message has been received.</Alert>}
          <Button type="submit" disabled={state.busy} className="w-full">{state.busy ? 'Sending...' : 'Send message'}</Button>
        </form>
      </Card>
    </>
  )
}
