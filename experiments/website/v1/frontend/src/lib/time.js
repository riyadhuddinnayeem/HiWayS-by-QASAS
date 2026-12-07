const DAY = 86400000
const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()

/** 'Today 18:30', 'Tomorrow 08:00', 'Thu 08:00', '24 Nov, 08:00'; empty means as soon as possible. */
export function formatWhen(iso) {
  if (!iso) return 'As soon as possible'
  const d = new Date(iso)
  const time = d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })
  const days = Math.round((startOfDay(d) - startOfDay(new Date())) / DAY)
  if (days === 0) return `Today ${time}`
  if (days === 1) return `Tomorrow ${time}`
  if (days > 1 && days < 7) return `${d.toLocaleDateString('en-GB', { weekday: 'short' })} ${time}`
  return `${d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}, ${time}`
}

/** Value for <input type="datetime-local"> in the user's own time zone. */
export function toLocalInput(date) {
  const p = (n) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}T${p(date.getHours())}:${p(date.getMinutes())}`
}

/** A date today or tomorrow at a given hour, as a Date. */
export function atHour(daysAhead, hour) {
  const d = new Date()
  d.setDate(d.getDate() + daysAhead)
  d.setHours(hour, 0, 0, 0)
  return d
}

export const HOURS_BEFORE_START = 3 // a driver may start a scheduled ride this long before it is due (matches the server)
export const tooEarlyToStart = (iso) => iso && new Date(iso).getTime() - HOURS_BEFORE_START * 3600000 > Date.now()
