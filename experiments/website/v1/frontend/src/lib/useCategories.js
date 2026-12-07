import { useEffect, useState } from 'react'
import { api } from './api'

// Vehicle rate-card categories from the API (single source of truth: backend/app/services/fare.py)
export default function useCategories() {
  const [categories, setCategories] = useState(null)
  const [error, setError] = useState('')
  useEffect(() => {
    let alive = true
    api('/api/fare/categories', { auth: false })
      .then((c) => alive && setCategories(c))
      .catch((e) => alive && setError(e.message))
    return () => { alive = false }
  }, [])
  return { categories, error }
}

export const seatsText = (c) => (c.seats_min === c.seats_max ? `${c.seats_min}` : `${c.seats_min}–${c.seats_max}`)
