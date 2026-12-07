import { Link } from 'react-router-dom'
import Brand from './Brand'

export default function Footer() {
  return (
    <footer className="mt-24 border-t border-moss-200 bg-moss-950 text-moss-200">
      <div className="mx-auto flex max-w-7xl flex-col gap-8 px-5 py-12 sm:flex-row sm:items-start sm:justify-between">
        <div className="max-w-xs">
          <Brand className="[&_span]:text-white" />
          <p className="mt-4 text-sm leading-relaxed text-moss-300">Intercity carpooling where you name the fare and pay only for your stretch of road.</p>
        </div>
        <nav aria-label="Footer" className="grid grid-cols-2 gap-x-14 gap-y-2.5 text-sm font-medium">
          <Link to="/services" className="hover:text-white">Services</Link>
          <Link to="/login" className="hover:text-white">Log in</Link>
          <Link to="/about" className="hover:text-white">About us</Link>
          <Link to="/signup" className="hover:text-white">Sign up</Link>
          <Link to="/contact" className="hover:text-white">Contact</Link>
          <Link to="/rent-a-car" className="hover:text-white">Rent a car</Link>
        </nav>
      </div>
      <div className="border-t border-moss-800">
        <p className="mx-auto max-w-7xl px-5 py-5 text-xs text-moss-400">© {new Date().getFullYear()} HiWayS. All rights reserved.</p>
      </div>
    </footer>
  )
}
