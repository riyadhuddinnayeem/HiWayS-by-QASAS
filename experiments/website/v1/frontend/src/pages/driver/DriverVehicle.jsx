import DriverVerificationCard from '../../components/DriverVerificationCard'
import { Spinner } from '../../components/ui'
import VehicleCard from '../trips/VehicleCard'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function DriverVehicle() {
  useTitle('Vehicle & Verification')
  const { tick, refresh } = useRealtime()
  const { data: vehicle, loading } = useFetch('/api/drivers/me/vehicle', tick)

  return (
    <div className="mx-auto max-w-4xl space-y-6 px-4 py-6 sm:px-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Vehicle & Driver Verification</h1>
        <p className="text-sm text-moss-600">Keep your vehicle profile updated and upload your NID & BRTA Driving Licence to unlock bidding.</p>
      </div>

      <DriverVerificationCard />

      {loading && vehicle === undefined ? (
        <Spinner />
      ) : (
        <VehicleCard vehicle={vehicle} onSaved={refresh} />
      )}
    </div>
  )
}
