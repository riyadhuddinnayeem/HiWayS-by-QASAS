import { useEffect } from 'react'

export default function useTitle(title) {
  useEffect(() => {
    document.title = title ? `${title} | HiWayS` : 'HiWayS | Intercity carpooling with your own fare'
  }, [title])
}
