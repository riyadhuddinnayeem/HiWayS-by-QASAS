import { lazy, Suspense } from 'react'
import Wordmark from '../components/Wordmark'
import { Badge, Button, Card, Spinner, money } from '../components/ui'
import { useAuth } from '../lib/AuthContext'
import { useI18n } from '../lib/i18n'
import useCategories, { seatsText } from '../lib/useCategories'
import useTitle from '../lib/useTitle'

// the map data is large, so the animation loads after the page itself
const BangladeshAnimation = lazy(() => import('../components/BangladeshAnimation'))

const steps = [
  { n: '01', title: 'Pick your trip', text: 'Choose Shared Pool, Full-Car Private, or Rent-a-Car with pickup and drop-off anywhere in Bangladesh.' },
  { n: '02', title: 'Name your fare', text: 'See the 7-factor fair fare range and post your own bid into the live Passenger Pool.' },
  { n: '03', title: 'Verified drivers bid', text: 'BRTA-verified drivers heading your way accept or counter. Compare ratings and co-rider previews.' },
  { n: '04', title: 'Ride, verify & split', text: 'Confirm boarding with a 4-digit Pickup PIN, share your live map link, and split common stretches fairly.' },
]

const TRIP_MODES = [
  {
    badge: 'Most Popular',
    title: 'Intercity Shared Pool',
    subtitle: 'Win-Win Dynamic Fare Splitting',
    text: 'Travel on Dhaka–Chattogram, Sylhet, Rajshahi, or Khulna corridors and split overlapping road segments automatically. Sedans & MPVs confirm instantly; Microbuses & Coasters support Per-Seat Quorum Pool.',
    highlights: ['Never pay more than your agreed solo fare', 'Women-Only Co-Riders (Verified Driver) option', 'Instant Wallet credit on online shared savings'],
    cta: 'Book Shared Pool',
    to: '/rider/book?mode=shared',
  },
  {
    badge: 'Private',
    title: 'Full-Car Private Booking',
    subtitle: 'Whole Vehicle · Bilateral Bidding',
    text: 'Reserve the entire car exclusively for your family or business group. The ride locks immediately on confirmation so no other passengers can join along the way.',
    highlights: ['100% private locked cabin', 'Direct bilateral bidding with verified drivers', 'Door-to-door highway pickup & drop-off'],
    cta: 'Book Full Car',
    to: '/rider/book?mode=private_full',
  },
  {
    badge: 'Fixed Quote',
    title: 'HiWayS Rent-a-Car',
    subtitle: 'Daily & Multi-Day Charter',
    text: 'Transparent published daily body rent plus fuel across 6 vehicle classes—from 4-seat Sedans to 29-seat Coasters—with clear 10h / 200km daily allowance and night-halt terms.',
    highlights: ['Upfront fixed quote before booking', '10h / 200km daily allowance clearly itemized', 'Verified driver & vehicle assignment'],
    cta: 'Explore Rentals',
    to: '/rent-a-car',
  },
]

function SplitDiagram() {
  const legs = [
    { km: '0 – 60 km', who: ['A', 'B'], share: 'Split between A & B' },
    { km: '60 – 150 km', who: ['A', 'C'], share: 'Split between A & C' },
    { km: '150 – 240 km', who: ['A'], share: 'A pays solo stretch' },
  ]
  return (
    <div className="grid gap-3 sm:grid-cols-3">
      {legs.map((l) => (
        <div key={l.km} className="rounded-2xl bg-moss-50 p-4">
          <p className="text-xs font-bold uppercase tracking-wider text-moss-600 tabular-nums">{l.km}</p>
          <div className="mt-3 flex gap-1.5">
            {l.who.map((w) => (
              <span key={w} className="flex h-8 w-8 items-center justify-center rounded-full bg-moss-800 text-xs font-bold text-white">{w}</span>
            ))}
          </div>
          <p className="mt-3 text-sm font-semibold text-moss-900">{l.share}</p>
        </div>
      ))}
    </div>
  )
}

export default function Home() {
  useTitle('')
  const { user } = useAuth()
  const { t } = useI18n()
  const { categories, error } = useCategories()

  const riderDest = user ? '/rider/book' : '/signup'
  const driverDest = user ? (user.is_driver ? '/driver' : '/account') : '/signup?role=driver'

  return (
    <>
      {/* HERO: motto on the left, looping Bangladesh animation on the right */}
      <section className="relative overflow-hidden">
        <div className="mx-auto grid max-w-7xl items-center gap-8 px-5 py-8 lg:grid-cols-[1.05fr_0.95fr] lg:py-14">
          <div>
            <div className="py-2">
              <Wordmark />
            </div>
            <p className="mt-6 text-2xl font-bold leading-snug tracking-tight text-moss-900 sm:text-3xl">
              {t('hero.tagline1')} <span className="text-moss-600">{t('hero.tagline2')}</span>
            </p>
            <p className="mt-4 max-w-lg text-lg leading-relaxed text-moss-700">
              {t('hero.subtitle')}
            </p>
            <div className="mt-8 flex flex-wrap gap-3">
              <Button to={riderDest} className="px-6 py-3 text-base">{t('hero.cta.ride')}</Button>
              <Button to={driverDest} variant="outline" className="px-6 py-3 text-base">{t('hero.cta.drive')}</Button>
            </div>
            <dl className="mt-10 grid max-w-md grid-cols-3 gap-6 border-t border-moss-200 pt-6">
              {[['3 Modes', 'pool · private · rent'], ['2-Way', 'bilateral bidding'], ['4-Digit PIN', 'verified boarding']].map(([a, b]) => (
                <div key={b}>
                  <dt className="text-xl font-extrabold text-moss-900">{a}</dt>
                  <dd className="text-xs font-medium text-moss-600">{b}</dd>
                </div>
              ))}
            </dl>
          </div>
          <div className="mx-auto w-full max-w-md lg:max-w-none">
            <Suspense fallback={<div className="aspect-[460/640] w-full rounded-2xl bg-moss-100/60" aria-hidden="true" />}>
              <BangladeshAnimation />
            </Suspense>
          </div>
        </div>
      </section>

      {/* 3 TRIP MODES SHOWCASE */}
      <section className="bg-white py-16">
        <div className="mx-auto max-w-7xl px-5">
          <div className="max-w-2xl">
            <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">Three ways to travel</p>
            <h2 className="mt-2 text-3xl font-extrabold tracking-tight sm:text-4xl">Built for every Bangladesh highway journey</h2>
          </div>
          <div className="mt-10 grid gap-5 lg:grid-cols-3">
            {TRIP_MODES.map((m) => (
              <Card key={m.title} className="flex flex-col justify-between p-6">
                <div>
                  <div className="flex items-center justify-between gap-2">
                    <Badge tone={m.badge === 'Most Popular' ? 'moss' : 'sand'}>{m.badge}</Badge>
                    <span className="text-xs font-semibold text-moss-500">{m.subtitle}</span>
                  </div>
                  <h3 className="mt-4 text-xl font-extrabold tracking-tight text-moss-950">{m.title}</h3>
                  <p className="mt-2 text-sm leading-relaxed text-moss-700">{m.text}</p>
                  <ul className="mt-4 space-y-1.5 border-t border-moss-100 pt-4 text-xs font-medium text-moss-800">
                    {m.highlights.map((h) => (
                      <li key={h} className="flex items-start gap-2">
                        <span className="mt-1 h-1.5 w-1.5 shrink-0 rounded-full bg-moss-600" />
                        <span>{h}</span>
                      </li>
                    ))}
                  </ul>
                </div>
                <div className="mt-6">
                  <Button to={user ? m.to : (m.to === '/rent-a-car' ? '/rent-a-car' : '/signup')} variant={m.badge === 'Most Popular' ? 'primary' : 'outline'} className="w-full">
                    {m.cta}
                  </Button>
                </div>
              </Card>
            ))}
          </div>
        </div>
      </section>

      {/* HOW IT WORKS */}
      <section className="mx-auto max-w-7xl px-5 py-16">
        <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">How it works</p>
        <h2 className="mt-2 max-w-xl text-3xl font-extrabold tracking-tight sm:text-4xl">From request to arrival in four steps</h2>
        <ol className="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {steps.map((s) => (
            <li key={s.n}>
              <Card className="h-full p-6">
                <span className="text-sm font-extrabold text-sand-500 tabular-nums">{s.n}</span>
                <h3 className="mt-3 text-lg font-bold">{s.title}</h3>
                <p className="mt-2 text-sm leading-relaxed text-moss-700">{s.text}</p>
              </Card>
            </li>
          ))}
        </ol>
      </section>

      {/* FARE SPLIT */}
      <section className="bg-white py-16">
        <div className="mx-auto grid max-w-7xl items-center gap-10 px-5 lg:grid-cols-2">
          <div>
            <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">HiWayS Win-Win Split</p>
            <h2 className="mt-2 text-3xl font-extrabold tracking-tight sm:text-4xl">Pay only for your stretch of road</h2>
            <p className="mt-4 text-lg leading-relaxed text-moss-700">
              Every common segment is divided by seat weight among riders sharing that highway stretch—so passengers save up to 40% while drivers earn a multi-stop bonus (+15% to +20%) on shared stretches. You are mathematically guaranteed never to pay above your agreed solo fare.
            </p>
          </div>
          <SplitDiagram />
        </div>
      </section>

      {/* VEHICLES */}
      <section className="mx-auto max-w-7xl px-5 py-16">
        <p className="text-xs font-bold uppercase tracking-[0.18em] text-moss-600">Vehicles</p>
        <h2 className="mt-2 text-3xl font-extrabold tracking-tight sm:text-4xl">The right vehicle for every trip</h2>
        {!categories && !error && <Spinner />}
        {error && <p className="mt-6 text-sm text-moss-600">Vehicle list is unavailable right now.</p>}
        {categories && (
          <div className="mt-10 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {categories.map((c) => (
              <Card key={c.key} className="p-6">
                <h3 className="text-lg font-bold">{c.label}</h3>
                <p className="text-sm text-moss-600">{c.examples}</p>
                <div className="mt-5 flex items-end justify-between">
                  <div>
                    <p className="text-xs font-semibold uppercase tracking-wider text-moss-500">Seats</p>
                    <p className="text-xl font-extrabold tabular-nums">{seatsText(c)}</p>
                  </div>
                  <div className="text-right">
                    <p className="text-xs font-semibold uppercase tracking-wider text-moss-500">Typical fare / km</p>
                    <p className="text-xl font-extrabold tabular-nums">{money(c.fare_min)} – {money(c.fare_max)}</p>
                  </div>
                </div>
              </Card>
            ))}
          </div>
        )}
      </section>

      {/* DRIVER CTA */}
      <section className="mx-auto max-w-7xl px-5 pb-6">
        <div className="flex flex-col items-start justify-between gap-6 rounded-3xl bg-moss-900 p-8 text-white sm:flex-row sm:items-center sm:p-12">
          <div className="max-w-xl">
            <h2 className="text-3xl font-extrabold tracking-tight">Already driving long distance?</h2>
            <p className="mt-3 text-moss-200">Pick a route corridor, verify your BRTA licence, and see passengers along your highway path. Fill empty seats, counter-bid freely, and track earnings in your Driver Wallet.</p>
          </div>
          <Button to={driverDest} variant="secondary" className="shrink-0 px-6 py-3 text-base">Become a driver</Button>
        </div>
      </section>
    </>
  )
}
