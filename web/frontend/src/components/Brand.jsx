import { Link } from 'react-router-dom'

export default function Brand({ className = '' }) {
  return (
    <Link to="/" className={`flex items-center gap-2.5 ${className}`} aria-label="HiWayS home">
      <img src="/figure/hiways-logo-green.png" alt="" width="40" height="40" className="h-10 w-10 rounded-xl" />
      <span className="text-xl font-extrabold tracking-tight text-moss-950">HiWayS</span>
    </Link>
  )
}
