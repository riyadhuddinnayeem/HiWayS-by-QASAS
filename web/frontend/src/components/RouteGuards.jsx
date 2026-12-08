import { Navigate, useLocation } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Spinner } from './ui'

function homeFor(user) {
  if (user?.is_admin && !user.is_rider && !user.is_driver) return '/admin'
  if (user?.is_driver && !user.is_rider) return '/driver'
  if (user?.is_rider) return '/rider/book'
  return '/'
}

export function RequireAuth({ children, admin = false, role = null }) {
  const { user, loading } = useAuth()
  const location = useLocation()
  if (loading) return <div className="mx-auto max-w-7xl px-5"><Spinner /></div>
  if (!user) return <Navigate to={`/login${admin ? '?as=admin' : ''}`} state={{ from: location.pathname }} replace />
  if (admin && !user.is_admin) return <Navigate to={homeFor(user)} replace />
  if (role === 'rider' && !user.is_rider) return <Navigate to={homeFor(user)} replace />
  if (role === 'driver' && !user.is_driver) return <Navigate to={homeFor(user)} replace />
  return children
}
