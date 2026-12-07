import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react'
import { api, tokenStore } from './api'

const AuthContext = createContext(null)

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null)
  const [loading, setLoading] = useState(Boolean(tokenStore.get()))

  const refreshMe = useCallback(async () => {
    if (!tokenStore.get()) { setUser(null); return null }
    try {
      const me = await api('/api/auth/me')
      setUser(me)
      return me
    } catch {
      tokenStore.clear()
      setUser(null)
      return null
    }
  }, [])

  useEffect(() => {
    if (!tokenStore.get()) return
    refreshMe().finally(() => setLoading(false))
  }, [refreshMe])

  const finish = useCallback((data) => {
    if (data?.access_token) tokenStore.set(data.access_token)
    if (data?.user) setUser(data.user)
    return data?.user || null
  }, [])

  const value = useMemo(
    () => ({
      user,
      loading,
      login: async (identifier, password) =>
        finish(await api('/api/auth/login', { method: 'POST', body: { identifier, password }, auth: false })),
      loginWithOtp: async (payload) =>
        finish(await api('/api/auth/otp/verify', { method: 'POST', body: payload, auth: false })),
      register: async (payload) =>
        finish(await api('/api/auth/register', { method: 'POST', body: payload, auth: false })),
      logout: () => { tokenStore.clear(); setUser(null) },
      refreshMe,
      setUser,
      hasPermission: (code) => Boolean(user?.is_admin && user.permissions?.includes(code)),
    }),
    [user, loading, finish, refreshMe],
  )
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export const useAuth = () => useContext(AuthContext)
