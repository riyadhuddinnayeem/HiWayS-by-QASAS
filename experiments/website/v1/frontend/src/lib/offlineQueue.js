// Offline-resilient GPS ping queue for highway dead-zones (localStorage backed, capped at 200 pings)
const QUEUE_KEY = 'hiways_offline_gps_queue'
const MAX_ITEMS = 200

export function readGpsQueue() {
  try {
    const raw = localStorage.getItem(QUEUE_KEY)
    const parsed = raw ? JSON.parse(raw) : []
    return Array.isArray(parsed) ? parsed : []
  } catch {
    return []
  }
}

function writeGpsQueue(items) {
  try {
    localStorage.setItem(QUEUE_KEY, JSON.stringify(items.slice(-MAX_ITEMS)))
  } catch {
    /* ignore storage quota errors */
  }
}

export function enqueueGpsPing(rideId, lat, lng, ts = new Date().toISOString()) {
  const list = readGpsQueue()
  list.push({ rideId, lat, lng, ts })
  writeGpsQueue(list)
  return list.length
}

export function queuedPingCount(rideId) {
  const list = readGpsQueue()
  return rideId ? list.filter((p) => p.rideId === rideId).length : list.length
}

export async function flushGpsQueue(sendFn) {
  const list = readGpsQueue()
  if (!list.length) return { sent: 0, remaining: 0 }
  const remaining = []
  let sent = 0
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i]
    try {
      await sendFn(item.rideId, item.lat, item.lng, item.ts)
      sent += 1
    } catch {
      remaining.push(...list.slice(i))
      break
    }
  }
  writeGpsQueue(remaining)
  return { sent, remaining: remaining.length }
}
