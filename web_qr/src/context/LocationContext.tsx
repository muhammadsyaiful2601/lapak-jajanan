import { useEffect, useMemo, useState, type ReactNode } from 'react'
import { useLocation } from 'react-router-dom'
import { LocationContext, type LocationContextValue } from './location-context'
import {
  fetchActiveLocation,
  getLocationSelector,
  resolveLocationLabel,
  subscribeActiveLocation,
} from '../lib/location'
import { supabase } from '../lib/supabase'
import type { Location } from '../types'

interface LocationLoadState {
  resolvedSelector: string | null
  location: Location | null
  error: string | null
  settled: boolean
}

export function LocationProvider({ children }: { children: ReactNode }) {
  const routerLocation = useLocation()
  const selector = useMemo(
    () => getLocationSelector(routerLocation.search),
    [routerLocation.search],
  )

  const [state, setState] = useState<LocationLoadState>({
    resolvedSelector: null,
    location: null,
    error: null,
    settled: false,
  })
  const [now, setNow] = useState(() => new Date())

  useEffect(() => {
    const timer = window.setInterval(() => setNow(new Date()), 30_000)
    return () => window.clearInterval(timer)
  }, [])

  useEffect(() => {
    if (!supabase) return

    let active = true

    void fetchActiveLocation(selector, supabase)
      .then((result) => {
        if (!active) return
        setState({
          resolvedSelector: selector,
          location: result.location,
          error: result.error,
          settled: true,
        })
      })
      .catch((caught: unknown) => {
        if (!active) return
        setState({
          resolvedSelector: selector,
          location: null,
          error:
            caught instanceof Error
              ? caught.message
              : 'Informasi lokasi gerai gagal dimuat.',
          settled: true,
        })
      })

    const unsubscribe = subscribeActiveLocation(
      selector,
      (result) => {
        if (!active) return
        setState({
          resolvedSelector: selector,
          location: result.location,
          error: result.error,
          settled: true,
        })
      },
      supabase,
    )

    return () => {
      active = false
      unsubscribe?.()
    }
  }, [selector])

  const value = useMemo<LocationContextValue>(() => {
    const hasActiveClient = Boolean(supabase)
    const matchesSelector = state.resolvedSelector === selector
    const isLoading = hasActiveClient && (!state.settled || !matchesSelector)
    const location = hasActiveClient && matchesSelector ? state.location : null
    const error = hasActiveClient && matchesSelector ? state.error : null

    return {
      location,
      label: resolveLocationLabel({ location, selector, isLoading, error }),
      isLoading,
      error,
      selector,
      now,
    }
  }, [state, selector, now])

  return (
    <LocationContext.Provider value={value}>{children}</LocationContext.Provider>
  )
}
