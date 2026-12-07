import { useState } from 'react'
import { Link } from 'react-router-dom'
import RatingPrompts from '../components/RatingPrompts'
import { Alert, Badge, Card } from '../components/ui'
import { useAuth } from '../lib/AuthContext'
import { useRealtime } from '../lib/RealtimeContext'
import useTitle from '../lib/useTitle'
import DriverPanel from './trips/DriverPanel'
import RiderPanel from './trips/RiderPanel'

export default function Trips() {
  useTitle('Trips')
  const { user } = useAuth()
  const { status } = useRealtime()
  const both = user.is_rider && user.is_driver
  const [view, setView] = useState(user.is_rider ? 'rider' : 'driver')

  if (!user.is_rider && !user.is_driver) {
    return (
      <div className="mx-auto max-w-xl px-5 py-16">
        <Card className="p-8 text-center">
          <h1 className="text-2xl font-extrabold tracking-tight">Choose how you use HiWayS</h1>
          <p className="mt-2 text-sm text-moss-700">Turn on the rider or driver role in your <Link to="/dashboard" className="font-semibold underline">dashboard</Link> to use trips and bidding.</p>
        </Card>
      </div>
    )
  }

  return (
    <div className="mx-auto max-w-7xl px-5 py-8 sm:py-10">
      <div className="mb-6 flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-3xl font-extrabold tracking-tight">{view === 'rider' ? 'Your trips' : 'Drive and bid'}</h1>
          <p className="mt-1 text-moss-700">{view === 'rider' ? 'Name your fare and choose from driver bids.' : 'Find passengers along your route and set your price.'}</p>
        </div>
        <div className="flex items-center gap-3">
          <span title="Live updates" className="flex items-center gap-2 text-xs font-semibold text-moss-600">
            <span className={`h-2.5 w-2.5 rounded-full ${status === 'online' ? 'bg-moss-500' : status === 'connecting' ? 'bg-sand-500' : 'bg-clay-500'}`} />
            {status === 'online' ? 'Live' : status === 'connecting' ? 'Connecting' : 'Offline, retrying'}
          </span>
          {both && (
            <div role="tablist" aria-label="Mode" className="flex rounded-full border border-moss-200 bg-white p-1">
              {[['rider', 'Rider'], ['driver', 'Driver']].map(([k, l]) => (
                <button key={k} role="tab" aria-selected={view === k} onClick={() => setView(k)}
                  className={`rounded-full px-5 py-1.5 text-sm font-semibold transition-colors ${view === k ? 'bg-moss-900 text-white' : 'text-moss-700 hover:bg-moss-50'}`}>{l}</button>
              ))}
            </div>
          )}
        </div>
      </div>
      <RatingPrompts />
      {view === 'rider' ? <RiderPanel /> : <DriverPanel />}
    </div>
  )
}
