import { Card, PageHeader } from '../components/ui'
import useTitle from '../lib/useTitle'

const team = ['Sagor Ahmed', 'Riyadh Uddin Nayeem', 'Majedul Islam Shakib']
const initials = (n) => n.split(' ').map((p) => p[0]).slice(0, 2).join('')

export default function About() {
  useTitle('About us')
  return (
    <>
      <PageHeader eyebrow="About us" title="Long-distance travel, shared fairly">
        HiWayS is an adaptive intercity carpooling platform. Drivers heading somewhere anyway meet passengers heading the same way, and both agree on a price.
      </PageHeader>

      <section className="mx-auto grid max-w-5xl gap-4 px-5 sm:grid-cols-3">
        {[
          ['Open pricing', 'Passengers name their fare and drivers answer with accept or counter. Nobody is forced into a price.'],
          ['Fair shares', 'You are charged only for the road you ride. Costs are split per stretch among the people actually on board.'],
          ['Flexible drivers', 'Drivers are not tied to fixed timetables. They pick corridors or browse the pool and take trips that suit them.'],
        ].map(([t, d]) => (
          <Card key={t} className="p-6">
            <h2 className="text-lg font-bold">{t}</h2>
            <p className="mt-2 text-sm leading-relaxed text-moss-700">{d}</p>
          </Card>
        ))}
      </section>

      <section className="mx-auto mt-20 max-w-5xl px-5">
        <h2 className="text-center text-3xl font-extrabold tracking-tight">The team</h2>
        <ul className="mt-10 grid gap-4 sm:grid-cols-3">
          {team.map((name) => (
            <li key={name}>
              <Card className="flex flex-col items-center p-8 text-center">
                <span className="flex h-20 w-20 items-center justify-center rounded-full bg-moss-800 text-2xl font-extrabold text-white">{initials(name)}</span>
                <p className="mt-4 text-lg font-bold">{name}</p>
              </Card>
            </li>
          ))}
        </ul>
      </section>
    </>
  )
}
