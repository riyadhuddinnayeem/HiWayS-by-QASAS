import { Suspense, lazy, useEffect } from 'react'
import { Navigate, Route, Routes, useLocation } from 'react-router-dom'
import AppShell from './components/AppShell'
import Footer from './components/Footer'
import Navbar from './components/Navbar'
import { RequireAuth } from './components/RouteGuards'
import { Spinner } from './components/ui'
import { useAuth } from './lib/AuthContext'

// Public & Auth pages
import About from './pages/About'
import Contact from './pages/Contact'
import Download from './pages/Download'
import ForgotPassword from './pages/ForgotPassword'
import Home from './pages/Home'
import Login from './pages/Login'
import NotFound from './pages/NotFound'
import RentACar from './pages/RentACar'
import Services from './pages/Services'
import Signup from './pages/Signup'

// Shared Account & Notifications
import AccountSettings from './pages/AccountSettings'
import Notifications from './pages/Notifications'

// Admin pages
import AdminAdmins from './pages/admin/AdminAdmins'
import AdminDisputes from './pages/admin/AdminDisputes'
import AdminFinance from './pages/admin/AdminFinance'
import AdminLayout from './pages/admin/AdminLayout'
import AdminMessages from './pages/admin/AdminMessages'
import AdminOverview from './pages/admin/AdminOverview'
import AdminPricing from './pages/admin/AdminPricing'
import AdminRatings from './pages/admin/AdminRatings'
import AdminRentals from './pages/admin/AdminRentals'
import AdminUsers from './pages/admin/AdminUsers'
import AdminVerifications from './pages/admin/AdminVerifications'

// Lazy-load map-heavy pages so Leaflet stays in its own async chunk
const PublicLiveTrack = lazy(() => import('./pages/PublicLiveTrack'))
const RiderBook = lazy(() => import('./pages/rider/RiderBook'))
const RiderActive = lazy(() => import('./pages/rider/RiderActive'))
const RiderRentals = lazy(() => import('./pages/rider/RiderRentals'))
const RiderHistory = lazy(() => import('./pages/rider/RiderHistory'))
const RiderSavedPlaces = lazy(() => import('./pages/rider/RiderSavedPlaces'))
const RiderPayments = lazy(() => import('./pages/rider/RiderPayments'))

const DriverDashboard = lazy(() => import('./pages/driver/DriverDashboard'))
const DriverPool = lazy(() => import('./pages/driver/DriverPool'))
const DriverActiveRide = lazy(() => import('./pages/driver/DriverActiveRide'))
const DriverRentals = lazy(() => import('./pages/driver/DriverRentals'))
const DriverCorridors = lazy(() => import('./pages/driver/DriverCorridors'))
const DriverVehicle = lazy(() => import('./pages/driver/DriverVehicle'))
const DriverEarnings = lazy(() => import('./pages/driver/DriverEarnings'))

const AdminLiveRides = lazy(() => import('./pages/admin/AdminLiveRides'))

function ScrollToTop() {
  const { pathname } = useLocation()
  useEffect(() => { window.scrollTo(0, 0) }, [pathname])
  return null
}

function TripsRedirect() {
  const { user } = useAuth()
  if (user?.is_driver && !user?.is_rider) return <Navigate to="/driver/pool" replace />
  return <Navigate to="/rider/book" replace />
}

const PageLoader = <div className="mx-auto max-w-5xl px-5 py-10"><Spinner /></div>

export default function App() {
  const { pathname } = useLocation()
  const inAppShell =
    pathname.startsWith('/rider') ||
    pathname.startsWith('/driver') ||
    pathname === '/account' ||
    pathname === '/notifications'
  const inAdmin = pathname.startsWith('/admin')

  return (
    <div className="flex min-h-screen flex-col">
      <ScrollToTop />
      {!inAppShell && <Navbar />}
      <main className="flex-1">
        <Suspense fallback={PageLoader}>
          <Routes>
            {/* Public & Marketing */}
            <Route path="/" element={<Home />} />
            <Route path="/services" element={<Services />} />
            <Route path="/about" element={<About />} />
            <Route path="/contact" element={<Contact />} />
            <Route path="/rent-a-car" element={<RentACar />} />
            <Route path="/download" element={<Download />} />
            <Route path="/track/:shareToken" element={<PublicLiveTrack />} />

            {/* Hybrid Auth */}
            <Route path="/login" element={<Login />} />
            <Route path="/signup" element={<Signup />} />
            <Route path="/forgot-password" element={<ForgotPassword />} />

            {/* Legacy Redirects */}
            <Route path="/dashboard" element={<RequireAuth><Navigate to="/account" replace /></RequireAuth>} />
            <Route path="/trips" element={<RequireAuth><TripsRedirect /></RequireAuth>} />

            {/* Rider App-Shell */}
            <Route path="/rider" element={<RequireAuth role="rider"><AppShell mode="rider" /></RequireAuth>}>
              <Route index element={<Navigate to="/rider/book" replace />} />
              <Route path="book" element={<RiderBook />} />
              <Route path="active" element={<RiderActive />} />
              <Route path="rent" element={<RiderRentals />} />
              <Route path="history" element={<RiderHistory />} />
              <Route path="places" element={<RiderSavedPlaces />} />
              <Route path="payments" element={<RiderPayments />} />
            </Route>

            {/* Driver App-Shell */}
            <Route path="/driver" element={<RequireAuth role="driver"><AppShell mode="driver" /></RequireAuth>}>
              <Route index element={<DriverDashboard />} />
              <Route path="pool" element={<DriverPool />} />
              <Route path="ride" element={<DriverActiveRide />} />
              <Route path="rentals" element={<DriverRentals />} />
              <Route path="corridors" element={<DriverCorridors />} />
              <Route path="vehicle" element={<DriverVehicle />} />
              <Route path="earnings" element={<DriverEarnings />} />
            </Route>

            {/* Shared Account & Notifications inside App-Shell */}
            <Route element={<RequireAuth><AppShell /></RequireAuth>}>
              <Route path="/account" element={<AccountSettings />} />
              <Route path="/notifications" element={<Notifications />} />
            </Route>

            {/* Admin Portal */}
            <Route path="/admin" element={<RequireAuth admin><AdminLayout /></RequireAuth>}>
              <Route index element={<AdminOverview />} />
              <Route path="live" element={<AdminLiveRides />} />
              <Route path="users" element={<AdminUsers />} />
              <Route path="verifications" element={<AdminVerifications />} />
              <Route path="rentals" element={<AdminRentals />} />
              <Route path="pricing" element={<AdminPricing />} />
              <Route path="finance" element={<AdminFinance />} />
              <Route path="disputes" element={<AdminDisputes />} />
              <Route path="admins" element={<AdminAdmins />} />
              <Route path="messages" element={<AdminMessages />} />
              <Route path="ratings" element={<AdminRatings />} />
            </Route>

            <Route path="*" element={<NotFound />} />
          </Routes>
        </Suspense>
      </main>
      {!inAppShell && !inAdmin && <Footer />}
    </div>
  )
}
