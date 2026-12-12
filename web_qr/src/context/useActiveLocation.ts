import { useContext } from 'react'
import { LocationContext } from './location-context'

export function useActiveLocation() {
  const context = useContext(LocationContext)
  if (!context) {
    throw new Error('useActiveLocation harus dipakai di dalam LocationProvider')
  }
  return context
}
