import { supabase } from './supabase'
import type { Location } from '../types'

const STORAGE_KEY = 'lapak-jajanan-location'

/** Deteksi lokasi dari QR code: /?location=<uuid> (FR-P01). */
export function getLocationSelector(): string | null {
  const fromQuery = new URLSearchParams(window.location.search).get('location')
  if (fromQuery) {
    sessionStorage.setItem(STORAGE_KEY, fromQuery)
    return fromQuery
  }
  return sessionStorage.getItem(STORAGE_KEY)
}

export function getLocationLabel(): string {
  const selector = getLocationSelector()
  if (!selector) return 'Lokasi belum dipilih'
  return selector === 'lokasi-utama'
    ? 'Lokasi Utama'
    : selector === 'pasar-kuliner'
      ? 'Pasar Kuliner'
      : 'Lokasi Terpilih'
}

export function getLocationName(): string {
  const id = getLocationSelector()
  return id === 'pasar-kuliner' ? 'Pasar Kuliner' : 'Lokasi Utama'
}

export async function fetchActiveLocation(): Promise<Location | null> {
  if (!supabase) return null
  const name = getLocationName()
  const { data, error } = await supabase
    .from('locations')
    .select('*')
    .eq('name', name)
    .maybeSingle()
  if (error || !data) return null
  return data as Location
}

export function subscribeActiveLocation(
  onChange: (location: Location) => void,
): (() => void) | null {
  if (!supabase) return null
  const client = supabase
  const name = getLocationName()
  const channel = client
    .channel(`active-location-${name}`)
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'locations' },
      () => {
        void fetchActiveLocation().then((location) => {
          if (location) onChange(location)
        })
      },
    )
    .subscribe()

  return () => {
    void client.removeChannel(channel)
  }
}
