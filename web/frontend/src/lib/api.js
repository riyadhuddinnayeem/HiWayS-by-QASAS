const BASE = import.meta.env.VITE_API_URL || ''
const TOKEN_KEY = 'hiways_token'

export const tokenStore = {
  get: () => { try { return sessionStorage.getItem(TOKEN_KEY) } catch { return null } },
  set: (t) => {
    try {
      sessionStorage.setItem(TOKEN_KEY, t)
      localStorage.removeItem(TOKEN_KEY)
    } catch { /* private mode */ }
  },
  clear: () => {
    try {
      sessionStorage.removeItem(TOKEN_KEY)
      localStorage.removeItem(TOKEN_KEY)
    } catch { /* private mode */ }
  },
}

function messageFrom(data, status) {
  const d = data?.detail
  if (typeof d === 'string') return d
  if (Array.isArray(d)) return d.map((e) => (e.msg || '').replace(/^Value error, /, '')).filter(Boolean).join('. ')
  return status >= 500 ? 'The server had a problem. Please try again.' : 'Something went wrong.'
}

export async function api(path, { method = 'GET', body, auth = true } = {}) {
  const headers = {}
  if (body !== undefined) headers['Content-Type'] = 'application/json'
  const token = auth ? tokenStore.get() : null
  if (token) headers.Authorization = `Bearer ${token}`
  let res
  try {
    res = await fetch(`${BASE}${path}`, { method, headers, body: body !== undefined ? JSON.stringify(body) : undefined })
  } catch {
    throw new Error('Cannot reach the HiWayS server. Check your connection and try again.')
  }
  if (res.status === 204) return null
  const data = await res.json().catch(() => null)
  if (!res.ok) {
    const err = new Error(messageFrom(data, res.status))
    err.status = res.status
    throw err
  }
  return data
}
