import { useState } from 'react'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function AdminFinance() {
  useTitle('Admin · Finance & Payouts')
  const { tick, toast, refresh } = useRealtime()
  const { data, loading, error } = useFetch('/api/admin/finance', tick)
  const [busyId, setBusyId] = useState(null)

  const summary = data?.summary || data || {}
  const payouts = data?.pending_payouts || data?.payout_requests || data?.payouts || []
  const transactions = data?.recent_transactions || data?.transactions || []

  const decidePayout = async (id, action) => {
    setBusyId(id)
    try {
      await api(`/api/admin/finance/payouts/${id}/approve`, { method: 'POST', body: { action } })
      toast(`Payout #${id} ${action}d`, 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyId(null)
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Finance & Commission Ledger</h1>
        <p className="text-sm text-moss-600">Platform commission revenue, Cash vs Online volume, and driver payout approvals.</p>
      </div>

      {loading && !data && <Spinner />}
      {error && <Alert>{error}</Alert>}

      <div className="grid gap-4 sm:grid-cols-3">
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Gross GMV</p>
          <p className="mt-2 text-3xl font-extrabold tabular-nums">{money(summary.total_gmv ?? summary.gross_volume ?? summary.total_driver_earned ?? 0)}</p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Platform Commission</p>
          <p className="mt-2 text-3xl font-extrabold text-moss-800 tabular-nums">{money(summary.total_commission_paid ?? summary.total_commission ?? 0)}</p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Pending Payouts</p>
          <p className="mt-2 text-3xl font-extrabold text-sand-700 tabular-nums">{payouts.filter((p) => p.status === 'pending').length}</p>
        </Card>
      </div>

      <section className="space-y-3">
        <h2 className="text-xs font-bold uppercase tracking-wider text-moss-600">Driver Payout Requests</h2>
        {payouts.length === 0 ? (
          <Card className="p-6 text-center text-sm text-moss-600">No driver payout requests pending.</Card>
        ) : (
          payouts.map((p) => (
            <Card key={p.id} className="flex flex-wrap items-center justify-between gap-3 p-4">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-bold">Payout #{p.id}</span>
                  <StatusBadge status={p.status} />
                </div>
                <p className="text-xs text-moss-600">Driver #{p.user_id || p.driver_id} · {p.created_at ? new Date(p.created_at).toLocaleString() : ''}</p>
              </div>
              <div className="flex items-center gap-2">
                <strong className="text-lg tabular-nums">{money(p.amount)}</strong>
                {p.status === 'pending' && (
                  <>
                    <Button className="px-3.5 py-1.5 text-xs" disabled={busyId === p.id} onClick={() => decidePayout(p.id, 'approve')}>Approve</Button>
                    <Button variant="danger" className="px-3.5 py-1.5 text-xs" disabled={busyId === p.id} onClick={() => decidePayout(p.id, 'reject')}>Reject</Button>
                  </>
                )}
              </div>
            </Card>
          ))
        )}
      </section>

      {transactions.length > 0 && (
        <section className="space-y-3">
          <h2 className="text-xs font-bold uppercase tracking-wider text-moss-600">Recent Transactions</h2>
          <Card className="overflow-x-auto">
            <table className="w-full min-w-[540px] text-left text-sm">
              <thead className="border-b border-moss-100 bg-moss-50 text-xs uppercase tracking-wider text-moss-600">
                <tr>
                  <th className="px-4 py-3">ID</th>
                  <th className="px-4 py-3">Method</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3 text-right">Amount</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-moss-100">
                {transactions.slice(0, 25).map((t) => (
                  <tr key={t.id}>
                    <td className="px-4 py-3 font-semibold">#{t.id}</td>
                    <td className="px-4 py-3"><Badge tone="moss">{(t.method || t.kind || 'cash').toUpperCase()}</Badge></td>
                    <td className="px-4 py-3"><StatusBadge status={t.status || 'completed'} /></td>
                    <td className="px-4 py-3 text-right font-bold tabular-nums">{money(t.amount || 0)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </Card>
        </section>
      )}
    </div>
  )
}
