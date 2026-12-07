import { useCallback, useEffect, useState } from 'react'
import { api } from './api'

// `refreshKey`: change it to reload (used for real-time and manual refreshes)
export default function useFetch(path, refreshKey = 0) {
  const [state, setState] = useState({ data: null, error: '', loading: true })
  const load = useCallback(() => {
    return api(path)
      .then((data) => setState({ data, error: '', loading: false }))
      .catch((e) => setState((s) => ({ data: s.data, error: e.message, loading: false })))
  }, [path])
  useEffect(() => { load() }, [load, refreshKey])
  return { ...state, reload: load }
}
