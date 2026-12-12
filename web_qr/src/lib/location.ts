import type { SupabaseClient } from '@supabase/supabase-js'
import { supabase } from './supabase'
import type { Location } from '../types'

const STORAGE_KEY = 'lapak-jajanan-location'

export interface LocationFetchResult {
  location: Location | null
  error: string | null
}

export function isUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
    value,
  )
}

/** Deteksi lokasi dari QR code: /?location=<slug|uuid> (FR-P01). */
export function getLocationSelector(search?: string): string | null {
  const queryString =
    search !== undefined
      ? search
      : typeof window !== 'undefined'
        ? window.location.search
        : ''
  const fromQuery = new URLSearchParams(queryString).get('location')?.trim()
  if (fromQuery) {
    if (typeof sessionStorage !== 'undefined') {
      sessionStorage.setItem(STORAGE_KEY, fromQuery)
    }
    return fromQuery
  }
  if (typeof sessionStorage !== 'undefined') {
    const saved = sessionStorage.getItem(STORAGE_KEY)?.trim()
    return saved || null
  }
  return null
}

export function resolveLocationLabel(params: {
  location: Location | null
  selector: string | null
  isLoading: boolean
  error: string | null
}): string {
  if (params.location?.name) return params.location.name
  if (params.isLoading) return 'Memuat gerai...'
  if (params.error || params.selector) return 'Gerai tidak ditemukan'
  return 'Lokasi belum dipilih'
}

export function createLocationChannelName(selector: string | null): string {
  const safeSlug = (selector || 'default').replace(/[^a-zA-Z0-9_-]/g, '_')
  const suffix =
    typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
      ? crypto.randomUUID()
      : `${Date.now()}-${Math.random().toString(36).slice(2)}`
  return `active-location-${safeSlug}-${suffix}`
}

export async function fetchActiveLocation(
  selector?: string | null,
  client: SupabaseClient | null = supabase,
): Promise<LocationFetchResult> {
  if (!client) return { location: null, error: null }

  const activeSelector =
    selector !== undefined ? selector : getLocationSelector()

  const baseQuery = client.from('locations').select('*')

  if (activeSelector) {
    const { data, error } = isUuid(activeSelector)
      ? await baseQuery.eq('id', activeSelector).maybeSingle()
      : await baseQuery.eq('slug', activeSelector).maybeSingle()

    if (error) {
      return { location: null, error: error.message }
    }
    if (!data) {
      return {
        location: null,
        error: 'Gerai dari tautan QR tidak ditemukan.',
      }
    }
    return { location: data as Location, error: null }
  }

  const { data, error } = await baseQuery
    .order('is_open', { ascending: false })
    .order('created_at', { ascending: true })
    .limit(1)
    .maybeSingle()

  if (error) {
    return { location: null, error: error.message }
  }
  return { location: (data as Location | null) ?? null, error: null }
}

export function subscribeActiveLocation(
  selector: string | null,
  onChange: (result: LocationFetchResult) => void,
  client: SupabaseClient | null = supabase,
): (() => void) | null {
  if (!client) return null

  const channel = client
    .channel(createLocationChannelName(selector))
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'locations' },
      () => {
        void fetchActiveLocation(selector, client).then((result) => {
          onChange(result)
        })
      },
    )
    .subscribe()

  return () => {
    void client.removeChannel(channel)
  }
}
