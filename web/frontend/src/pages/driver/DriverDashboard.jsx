import { Link } from 'react-router-dom'
import { Alert, Badge, Button, Card, Spinner, StatusBadge, money } from '../../components/ui'
import { useAuth } from '../../lib/AuthContext'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

const CREDIT_LIMIT = -1500

export default function DriverDashboard() {
  useTitle('Driver Overview')
  const { user } = useAuth()
  const { tick } = useRealtime()
  const { data: verification } = useFetch('/api/drivers/me/verification', tick)
  const { data: wallet } = useFetch('/api/wallet/driver', tick)
  const { data: rides, loading } = useFetch('/api/rides', tick)

  const list = Array.isArray(rides) ? rides : []
  const activeRide = list.find((r) => ['open', 'in_progress'].includes(r.status))
  const completedCount = list.filter((r) => r.status === 'completed').length
  const balance = wallet?.balance ?? 0
  const grossTotal = wallet?.total_earned ?? wallet?.total_gross ?? wallet?.gross_earnings ?? 0
  const completionRate = user?.completion_rate ?? 100
  const isVerified = verification?.status === 'approved' || user?.driver_verified
  const nearCreditLimit = balance <= CREDIT_LIMIT * 0.7

  return (
    <div className="mx-auto max-w-6xl space-y-6 px-4 py-6 sm:px-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Driver Dashboard</h1>
          <p className="text-sm text-moss-600">Welcome back, {user?.full_name?.split(' ')[0]}. Manage rides, pool bids, and your commission wallet.</p>
        </div>
        <div className="flex gap-2">
          <Button to="/driver/pool" className="px-4 py-2 text-xs">Browse Passenger Pool</Button>
          <Button to="/driver/ride" variant="outline" className="px-4 py-2 text-xs">Active Ride</Button>
        </div>
      </div>

      {/* Mandatory Verification Gate Banner */}
      {!isVerified && (
        <div className="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-sand-300 bg-sand-100 p-4 text-sand-700">
          <div>
            <p className="text-sm font-extrabold">Driver Verification Required</p>
            <p className="text-xs">
              {verification?.status === 'pending'
                ? 'Your NID & BRTA Driving Licence are under admin review. Bidding unlocks immediately once approved.'
                : 'Submit your NID, BRTA Driving Licence, and Vehicle registration to unlock Passenger Pool bidding.'}
            </p>
          </div>
          <Button to="/driver/vehicle" className="px-4 py-2 text-xs">
            {verification?.status === 'pending' ? 'View Status' : 'Submit Documents'}
          </Button>
        </div>
      )}

      {nearCreditLimit && (
        <Alert>
          Your Driver Wallet balance is {money(balance)} (credit limit {money(CREDIT_LIMIT)}). Top up commission to avoid bidding pause.
        </Alert>
      )}

      {/* KPI Grid */}
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Wallet Balance</p>
          <p className={`mt-2 text-3xl font-extrabold tabular-nums ${balance < 0 ? 'text-clay-500' : 'text-moss-950'}`}>{money(balance)}</p>
          <p className="mt-1 text-xs text-moss-600">Limit: {money(CREDIT_LIMIT)}</p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Gross Earnings</p>
          <p className="mt-2 text-3xl font-extrabold text-moss-950 tabular-nums">{money(grossTotal)}</p>
          <p className="mt-1 text-xs text-moss-600">Cash + Online trips</p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Completed Rides</p>
          <p className="mt-2 text-3xl font-extrabold text-moss-950 tabular-nums">{completedCount}</p>
          <p className="mt-1 text-xs text-moss-600">Intercity highway trips</p>
        </Card>
        <Card className="p-5">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-500">Completion Rate</p>
          <p className="mt-2 text-3xl font-extrabold text-moss-950 tabular-nums">{Math.round(completionRate)}%</p>
          <p className="mt-1 text-xs text-moss-600">{isVerified ? 'BRTA Verified' : 'Unverified'}</p>
        </Card>
      </div>

      {/* Active Ride Shortcut */}
      {loading && !rides && <Spinner />}
      {activeRide ? (
        <Card className="border-moss-300 bg-moss-900 p-6 text-white">
          <div className="flex flex-wrap items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2">
                <StatusBadge status={activeRide.status} />
                <Badge tone="sand">{activeRide.seats_taken}/{activeRide.seats_capacity} seats</Badge>
              </div>
              <h2 className="mt-2 text-xl font-extrabold">Active Ride #{activeRide.id}</h2>
              <p className="mt-1 text-xs text-moss-300">
                {activeRide.bookings?.length || 0} passenger booking(s) · {activeRide.odometer_km || 0} km recorded
              </p>
            </div>
            <Button to="/driver/ride" variant="secondary">Open Ride Manifest →</Button>
          </div>
        </Card>
      ) : (
        <Card className="p-6">
          <div className="flex flex-wrap items-center justify-between gap-4">
            <div>
              <h2 className="text-lg font-extrabold text-moss-950">No active ride right now</h2>
              <p className="mt-1 text-sm text-moss-600">Head to the Passenger Pool to accept or counter-bid intercity requests along your corridor.</p>
            </div>
            <div className="flex gap-2">
              <Button to="/driver/pool">Open Passenger Pool</Button>
              <Button to="/driver/rentals" variant="outline">Check Rentals</Button>
            </div>
          </div>
        </Card>
      )}

      {/* Quick Links */}
      <div className="grid gap-4 sm:grid-cols-3">
        {[
          { to: '/driver/corridors', title: 'Route Corridors', desc: 'Save Dhaka–Chattogram or other corridors to filter matching riders.' },
          { to: '/driver/vehicle', title: 'Vehicle & Verification', desc: 'Update vehicle plate, seats, and upload NID & BRTA licence docs.' },
          { to: '/driver/earnings', title: 'Wallet & Payouts', desc: 'View commission ledger, top up via bKash, or request a payout.' },
        ].map((item) => (
          <Link key={item.to} to={item.to} className="block">
            <Card className="h-full p-5 transition-colors hover:border-moss-300 hover:bg-moss-50/50">
              <h3 className="text-base font-extrabold text-moss-950">{item.title}</h3>
              <p className="mt-1 text-xs text-moss-600">{item.desc}</p>
            </Card>
          </Link>
        ))}
      </div>
    </div>
  )
}
