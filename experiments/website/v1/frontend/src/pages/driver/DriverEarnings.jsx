import { useState } from 'react'
import { Alert, Badge, Button, Card, Field, Input, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const CREDIT_LIMIT = -1500

export default function DriverEarnings() {
  useTitle('Driver Wallet & Earnings')
  const { tick, toast, refresh } = useRealtime()
  const { data: wallet, loading, error } = useFetch('/api/wallet/driver', tick)
  const { data: txData } = useFetch('/api/payments/transactions', tick)

  const [topupAmount, setTopupAmount] = useState('500')
  const [payoutAmount, setPayoutAmount] = useState('')
  const [busy, setBusy] = useState('')

  const balance = wallet?.balance ?? 0
  const gross = wallet?.total_earned ?? wallet?.total_gross ?? wallet?.gross_earnings ?? 0
  const commissionOwed = balance < 0 ? Math.abs(balance) : 0
  const creditUsedPct = Math.min(100, Math.round((commissionOwed / Math.abs(CREDIT_LIMIT)) * 100))
  const txs = Array.isArray(txData) ? txData : (txData?.items || [])

  const topup = async (e) => {
    e.preventDefault()
    const amt = parseInt(topupAmount, 10)
    if (!amt || amt <= 0) return
    setBusy('topup')
    try {
      await api('/api/wallet/driver/topup', { method: 'POST', body: { amount: amt, gateway: 'bkash_sandbox' } })
      toast(`Commission top-up of ${money(amt)} credited!`, 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusy('')
    }
  }

  const requestPayout = async (e) => {
    e.preventDefault()
    const amt = parseInt(payoutAmount || String(Math.max(0, balance)), 10)
    if (!amt || amt <= 0) return
    setBusy('payout')
    try {
      await api('/api/wallet/driver/payout', { method: 'POST', body: { amount: amt } })
      toast(`Payout request of ${money(amt)} submitted for admin settlement.`, 'ok')
      setPayoutAmount('')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusy('')
    }
  }

  return (
    <div className="mx-auto max-w-5xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Driver Wallet & Commission Ledger</h1>
        <p className="text-sm text-moss-600">Track Cash vs Online fares, platform commission balance, credit limit, and payout settlements.</p>
      </div>

      {loading && !wallet && <Spinner />}
      {error && <Alert>{error}</Alert>}

      {/* Balance & Credit Limit Visual Bar */}
      <Card className="p-6">
        <div className="grid gap-6 md:grid-cols-3">
          <div>
            <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Current Wallet Balance</p>
            <p className={`mt-1 text-4xl font-extrabold tabular-nums ${balance < 0 ? 'text-clay-500' : 'text-moss-950'}`}>
              {money(balance)}
            </p>
            <p className="mt-1 text-xs text-moss-600">
              {balance < 0 ? 'Commission owed from cash trips' : 'Available for payout withdrawal'}
            </p>
          </div>
          <div>
            <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Total Gross Fares</p>
            <p className="mt-1 text-3xl font-extrabold text-moss-950 tabular-nums">{money(gross)}</p>
            <p className="mt-1 text-xs text-moss-600">All completed intercity rides</p>
          </div>
          <div>
            <div className="flex items-center justify-between text-xs font-bold">
              <span className="uppercase tracking-wider text-moss-500">Cash Credit Limit</span>
              <span className="tabular-nums text-moss-800">{money(-commissionOwed)} / {money(CREDIT_LIMIT)}</span>
            </div>
            <div className="mt-3 h-3 w-full overflow-hidden rounded-full bg-moss-100">
              <div
                className={`h-full rounded-full transition-all ${creditUsedPct >= 80 ? 'bg-clay-500' : creditUsedPct >= 50 ? 'bg-sand-500' : 'bg-moss-700'}`}
                style={{ width: `${creditUsedPct}%` }}
              />
            </div>
            <p className="mt-2 text-xs text-moss-600">
              Bidding pauses automatically if balance drops below <strong>{money(CREDIT_LIMIT)}</strong>.
            </p>
          </div>
        </div>
      </Card>

      {/* Top-Up & Payout Actions */}
      <div className="grid gap-5 md:grid-cols-2">
        <Card className="p-5">
          <h2 className="text-base font-extrabold text-moss-950">Online Commission Top-Up</h2>
          <p className="mt-1 text-xs text-moss-600">Settle negative cash commission balance instantly via bKash / SSLCommerz.</p>
          <form onSubmit={topup} className="mt-4 flex items-end gap-2">
            <div className="flex-1">
              <Field label="Amount (BDT)">
                <Input type="number" min="50" step="50" value={topupAmount} onChange={(e) => setTopupAmount(e.target.value)} />
              </Field>
            </div>
            <Button type="submit" disabled={busy === 'topup'} className="py-2.5">
              {busy === 'topup' ? 'Processing...' : 'Top Up Now'}
            </Button>
          </form>
        </Card>

        <Card className="p-5">
          <h2 className="text-base font-extrabold text-moss-950">Request Payout Withdrawal</h2>
          <p className="mt-1 text-xs text-moss-600">Withdraw positive online fare earnings to your registered bKash / bank account.</p>
          <form onSubmit={requestPayout} className="mt-4 flex items-end gap-2">
            <div className="flex-1">
              <Field label="Amount (BDT)">
                <Input
                  type="number"
                  min="100"
                  max={Math.max(0, balance)}
                  placeholder={balance > 0 ? String(balance) : '0'}
                  value={payoutAmount}
                  onChange={(e) => setPayoutAmount(e.target.value)}
                />
              </Field>
            </div>
            <Button type="submit" variant="outline" disabled={busy === 'payout' || balance <= 0} className="py-2.5">
              {busy === 'payout' ? 'Sending...' : 'Request Payout'}
            </Button>
          </form>
        </Card>
      </div>

      {/* Ledger Table */}
      <section className="space-y-3">
        <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">Wallet Ledger</h2>
        {txs.length === 0 ? (
          <Card className="p-6 text-center text-sm text-moss-600">No wallet transactions recorded yet.</Card>
        ) : (
          <Card className="overflow-x-auto">
            <table className="w-full min-w-[540px] text-left text-sm">
              <thead className="border-b border-moss-100 bg-moss-50 text-xs uppercase tracking-wider text-moss-600">
                <tr>
                  <th className="px-4 py-3">Date</th>
                  <th className="px-4 py-3">Type</th>
                  <th className="px-4 py-3">Description</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3 text-right">Amount</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-moss-100">
                {txs.map((tx) => (
                  <tr key={tx.id}>
                    <td className="px-4 py-3 text-xs text-moss-600">{tx.created_at ? new Date(tx.created_at).toLocaleDateString() : '—'}</td>
                    <td className="px-4 py-3"><Badge tone="moss">{(tx.kind || tx.method || 'trip').toUpperCase()}</Badge></td>
                    <td className="px-4 py-3 font-medium text-moss-950">{tx.description || `Transaction #${tx.id}`}</td>
                    <td className="px-4 py-3"><StatusBadge status={tx.status || 'completed'} /></td>
                    <td className="px-4 py-3 text-right font-bold tabular-nums">{money(tx.amount || 0)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </Card>
        )}
      </section>
    </div>
  )
}
