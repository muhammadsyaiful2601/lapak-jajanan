import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import type { RealtimePostgresChangesPayload } from '@supabase/supabase-js'
import { toCatalogMenu, type CatalogMenu } from '../data/mockCatalog'
import { getLocationSelector, isUuid } from '../lib/location'
import { isSupabaseConfigured } from '../lib/supabase'
import {
  fetchCatalogSnapshot,
  subscribeCatalogRealtime,
} from '../services/catalog.service'
import type { Category, Location, Menu, Topping } from '../types'

export type LocationValidationStatus = 'loading' | 'valid' | 'missing' | 'invalid'

function applyRecordChange<T extends { id: string }>(
  current: T[],
  payload: RealtimePostgresChangesPayload<T>,
  sortFn?: (a: T, b: T) => number,
): T[] {
  let next: T[]
  if (payload.eventType === 'INSERT') {
    const incoming = payload.new as T
    const exists = current.some((item) => item.id === incoming.id)
    next = exists
      ? current.map((item) => (item.id === incoming.id ? incoming : item))
      : [...current, incoming]
  } else if (payload.eventType === 'UPDATE') {
    const updated = payload.new as T
    const exists = current.some((item) => item.id === updated.id)
    next = exists
      ? current.map((item) => (item.id === updated.id ? updated : item))
      : [...current, updated]
  } else if (payload.eventType === 'DELETE') {
    const removedId = (payload.old as Partial<T>).id
    next = removedId ? current.filter((item) => item.id !== removedId) : current
  } else {
    next = current
  }

  return sortFn ? [...next].sort(sortFn) : next
}

export function useCatalog() {
  const [menus, setMenus] = useState<CatalogMenu[]>([])
  const [categories, setCategories] = useState<Category[]>([])
  const [toppings, setToppings] = useState<Topping[]>([])
  const [locations, setLocations] = useState<Location[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [locationSelector] = useState<string | null>(() => getLocationSelector())
  const mountedRef = useRef(true)

  const loadCatalog = useCallback(async (showLoader = true) => {
    if (showLoader) setLoading(true)
    try {
      const snapshot = await fetchCatalogSnapshot()
      if (!mountedRef.current) return
      setError(null)
      setMenus(snapshot.menus)
      setCategories(snapshot.categories)
      setToppings(snapshot.toppings)
      setLocations(snapshot.locations)
    } catch (caught) {
      if (!mountedRef.current) return
      setError(
        caught instanceof Error
          ? caught.message
          : 'Gagal memuat katalog menu dari server.',
      )
    } finally {
      if (mountedRef.current) {
        setLoading(false)
      }
    }
  }, [])

  useEffect(() => {
    mountedRef.current = true
    void fetchCatalogSnapshot()
      .then((snapshot) => {
        if (!mountedRef.current) return
        setError(null)
        setMenus(snapshot.menus)
        setCategories(snapshot.categories)
        setToppings(snapshot.toppings)
        setLocations(snapshot.locations)
      })
      .catch((caught) => {
        if (!mountedRef.current) return
        setError(
          caught instanceof Error
            ? caught.message
            : 'Gagal memuat katalog menu dari server.',
        )
      })
      .finally(() => {
        if (mountedRef.current) {
          setLoading(false)
        }
      })

    const unsubscribe = subscribeCatalogRealtime({
      onMenuChange: (payload) => {
        if (!mountedRef.current) return
        setMenus((prev) => {
          const mapped: RealtimePostgresChangesPayload<CatalogMenu> = {
            ...payload,
            new:
              payload.eventType === 'INSERT' || payload.eventType === 'UPDATE'
                ? toCatalogMenu(payload.new as Menu)
                : payload.new,
          } as RealtimePostgresChangesPayload<CatalogMenu>
          return applyRecordChange(prev, mapped, (a, b) => a.name.localeCompare(b.name))
        })
      },
      onToppingChange: (payload) => {
        if (!mountedRef.current) return
        setToppings((prev) =>
          applyRecordChange(prev, payload, (a, b) =>
            a.topping_name.localeCompare(b.topping_name),
          ),
        )
      },
      onCategoryChange: (payload) => {
        if (!mountedRef.current) return
        setCategories((prev) =>
          applyRecordChange(prev, payload, (a, b) => a.sort_order - b.sort_order),
        )
      },
      onLocationChange: (payload) => {
        if (!mountedRef.current) return
        setLocations((prev) =>
          applyRecordChange(prev, payload, (a, b) => a.name.localeCompare(b.name)),
        )
      },
      onReconnect: () => {
        if (!mountedRef.current) return
        void loadCatalog(false)
      },
    })

    return () => {
      mountedRef.current = false
      unsubscribe()
    }
  }, [loadCatalog])

  const activeLocation = useMemo<Location | null>(() => {
    if (!locationSelector) return null
    const trimmed = locationSelector.trim()
    return (
      locations.find((loc) =>
        isUuid(trimmed) ? loc.id === trimmed : loc.slug === trimmed,
      ) ?? null
    )
  }, [locations, locationSelector])

  const locationStatus = useMemo<LocationValidationStatus>(() => {
    if (loading) return 'loading'
    if (!locationSelector) return 'missing'
    if (error && isSupabaseConfigured) return 'invalid'
    return activeLocation ? 'valid' : 'invalid'
  }, [activeLocation, error, loading, locationSelector])

  return {
    menus,
    categories,
    toppings,
    locations,
    activeLocation,
    locationSelector,
    locationStatus,
    loading,
    error,
    isMockMode: !isSupabaseConfigured,
    reload: () => loadCatalog(true),
  }
}
