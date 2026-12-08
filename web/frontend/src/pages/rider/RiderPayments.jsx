import { useState } from 'react'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function RiderPayments() {
  useTitle('Rider Wallet & Payments')
  const { tick, toast, refresh } = useRealtime()
  const { data: wallet, loading: wLoad } = useFetch('/api/wallet/rider', tick)
  const { data: txData, loading: txLoad, error } = useFetch('/api/payments/transactions', tick)
  const [busy, setBusy] = useState(false)

  const txs = Array.isArray(txData) ? txData : (txData?.items || [])
  const balance = wallet?.balance ?? wallet?.wallet_balance ?? 0

  const requestWithdraw = async () => {
    if (balance <= 0) return
    setBusy(true)
    try {
      await api('/api/wallet/rider/withdraw', { method: 'POST', body: { amount: balance } })
      toast('Withdrawal request submitted to bKash/bank', 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="mx-auto max-w-5xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Rider Wallet & Payment Receipts</h1>
        <p className="text-sm text-moss-600">Track instant Win-Win shared-ride savings credits and all Cash / Online receipts.</p>
      </div>

      {/* Rider Wallet Balance Card */}
      <Card className="bg-moss-900 p-6 text-white">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <p className="text-xs font-bold uppercase tracking-widest text-moss-300">HiWayS Rider Wallet (Shared-Ride Savings)</p>
            <p className="mt-2 text-4xl font-extrabold tracking-tight tabular-nums">
              {wLoad ? '...' : money(balance)}
            </p>
            <p className="mt-1 text-xs text-moss-300">
              Automatically credited whenever your online Shared Pool fare splits lower than your upfront solo fare.
            </p>
          </div>
          <Button variant="secondary" disabled={busy || balance <= 0} onClick={requestWithdraw}>
            {busy ? 'Processing...' : 'Withdraw to bKash'}
          </Button>
        </div>
      </Card>

      {/* Transactions List */}
      <section className="space-y-3">
        <h2 className="text-sm font-bold uppercase tracking-wider text-moss-600">Payment & Wallet Ledger</h2>
        {txLoad && !txData && <Spinner />}
        {error && <Alert>{error}</Alert>}
        {!txLoad && txs.length === 0 && (
          <Card className="p-8 text-center text-sm text-moss-600">
            No payment transactions recorded yet. Completed Cash and Online (bKash/SSLCommerz) trips appear here.
          </Card>
        )}
        {txs.map((tx) => (
          <Card key={tx.id} className="flex flex-wrap items-center justify-between gap-3 p-4">
            <div>
              <div className="flex items-center gap-2">
                <Badge tone={tx.method === 'online' ? 'moss' : 'sand'}>{(tx.method || tx.kind || 'cash').toUpperCase()}</Badge>
                <StatusBadge status={tx.status || 'completed'} />
              </div>
              <p className="mt-1 text-sm font-bold text-moss-950">{tx.description || `Trip Payment #${tx.booking_id || tx.id}`}</p>
              {tx.created_at && <p className="text-xs text-moss-500">{new Date(tx.created_at).toLocaleString()}</p>}
            </div>
            <p className="text-lg font-extrabold tabular-nums text-moss-950">{money(tx.amount || 0)}</p>
          </Card>
        ))}
      </section>
    </div>
  )
}
