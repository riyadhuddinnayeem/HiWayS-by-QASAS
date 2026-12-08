import { Navigate, useLocation } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Spinner } from './ui'

export function RequireAuth({ children, admin = false }) {
  const { user, loading } = useAuth()
  const location = useLocation()
  if (loading) return <div className="mx-auto max-w-7xl px-5"><Spinner /></div>
  if (!user) return <Navigate to={`/login${admin ? '?as=admin' : ''}`} state={{ from: location.pathname }} replace />
  if (admin && !user.is_admin) return <Navigate to="/dashboard" replace />
  return children
}
