import type { RealtimePostgresChangesPayload } from '@supabase/supabase-js'
import {
  mockCategories,
  mockMenus,
  mockToppings,
  toCatalogMenu,
  type CatalogMenu,
} from '../data/mockCatalog'
import { isUuid } from '../lib/location'
import { isSupabaseConfigured, supabase } from '../lib/supabase'
import type { Category, Location, Menu, ShippingRate, Topping } from '../types'

const MOCK_LOCATIONS: Location[] = [
  {
    id: 'mock-lokasi-utama',
    slug: 'lokasi-utama',
    name: 'Lokasi Utama',
    address: 'Jl. Merdeka No. 12',
    open_time: '09:00:00',
    close_time: '21:00:00',
    is_open: true,
  },
  {
    id: 'mock-pasar-kuliner',
    slug: 'pasar-kuliner',
    name: 'Pasar Kuliner',
    address: 'Pasar Kuliner Blok B No. 5',
    open_time: '10:00:00',
    close_time: '22:00:00',
    is_open: true,
  },
]

const MOCK_SHIPPING_RATES: ShippingRate[] = [
  { id: 'mock-zone-1', zone_name: 'Zona 1 — Sekitar Lapak (0–1 km)', fee: 5000, is_active: true },
  { id: 'mock-zone-2', zone_name: 'Zona 2 — Within Kelurahan (1–3 km)', fee: 7000, is_active: true },
  { id: 'mock-zone-3', zone_name: 'Zona 3 — Luar Kelurahan (3–5 km)', fee: 10000, is_active: true },
]

export interface CatalogSnapshot {
  menus: CatalogMenu[]
  categories: Category[]
  toppings: Topping[]
  locations: Location[]
}

export interface CatalogRealtimeHandlers {
  onMenuChange?: (payload: RealtimePostgresChangesPayload<Menu>) => void
  onToppingChange?: (payload: RealtimePostgresChangesPayload<Topping>) => void
  onCategoryChange?: (payload: RealtimePostgresChangesPayload<Category>) => void
  onLocationChange?: (payload: RealtimePostgresChangesPayload<Location>) => void
  onShippingRateChange?: (payload: RealtimePostgresChangesPayload<ShippingRate>) => void
  onReconnect?: () => void
}

export async function fetchCatalogSnapshot(): Promise<CatalogSnapshot> {
  if (!isSupabaseConfigured || !supabase) {
    return {
      menus: mockMenus,
      categories: mockCategories,
      toppings: mockToppings,
      locations: MOCK_LOCATIONS,
    }
  }

  const [menuResult, categoryResult, toppingResult, locationResult] = await Promise.all([
    supabase.from('menus').select('*').order('name'),
    supabase.from('categories').select('*').order('sort_order'),
    supabase.from('menu_toppings').select('*').order('topping_name'),
    supabase.from('locations').select('*').order('name'),
  ])

  if (menuResult.error) throw new Error(`Gagal memuat menu: ${menuResult.error.message}`)
  if (categoryResult.error) throw new Error(`Gagal memuat kategori: ${categoryResult.error.message}`)
  if (toppingResult.error) throw new Error(`Gagal memuat topping: ${toppingResult.error.message}`)
  if (locationResult.error) throw new Error(`Gagal memuat lokasi: ${locationResult.error.message}`)

  return {
    menus: ((menuResult.data ?? []) as Menu[]).map(toCatalogMenu),
    categories: (categoryResult.data ?? []) as Category[],
    toppings: (toppingResult.data ?? []) as Topping[],
    locations: (locationResult.data ?? []) as Location[],
  }
}

export async function fetchLocationBySelector(selector: string): Promise<Location | null> {
  const trimmed = selector.trim()
  if (!trimmed) return null

  if (!isSupabaseConfigured || !supabase) {
    return (
      MOCK_LOCATIONS.find(
        (loc) => loc.id === trimmed || loc.slug === trimmed,
      ) ?? null
    )
  }

  const column = isUuid(trimmed) ? 'id' : 'slug'
  const { data, error } = await supabase
    .from('locations')
    .select('id, slug, name, address, open_time, close_time, is_open')
    .eq(column, trimmed)
    .maybeSingle()

  if (error) {
    throw new Error(`Informasi lokasi gerai gagal dimuat: ${error.message}`)
  }

  return (data as Location | null) ?? null
}

export async function fetchActiveShippingRates(): Promise<ShippingRate[]> {
  if (!isSupabaseConfigured || !supabase) {
    return MOCK_SHIPPING_RATES
  }

  const { data, error } = await supabase
    .from('shipping_rates')
    .select('id, zone_name, fee, is_active')
    .eq('is_active', true)
    .order('fee')

  if (error) {
    throw new Error(`Tarif pengantaran gagal dimuat: ${error.message}`)
  }

  return (data ?? []) as ShippingRate[]
}

export function subscribeCatalogRealtime(handlers: CatalogRealtimeHandlers): () => void {
  if (!isSupabaseConfigured || !supabase) {
    return () => {}
  }

  const client = supabase
  const channelName = `catalog-realtime-${crypto.randomUUID()}`
  let hasDisconnected = false

  const channel = client
    .channel(channelName)
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'menus' },
      (payload) => handlers.onMenuChange?.(payload as RealtimePostgresChangesPayload<Menu>),
    )
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'menu_toppings' },
      (payload) => handlers.onToppingChange?.(payload as RealtimePostgresChangesPayload<Topping>),
    )
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'categories' },
      (payload) => handlers.onCategoryChange?.(payload as RealtimePostgresChangesPayload<Category>),
    )
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'locations' },
      (payload) => handlers.onLocationChange?.(payload as RealtimePostgresChangesPayload<Location>),
    )
    .on(
      'postgres_changes',
      { event: '*', schema: 'public', table: 'shipping_rates' },
      (payload) =>
        handlers.onShippingRateChange?.(
          payload as RealtimePostgresChangesPayload<ShippingRate>,
        ),
    )
    .subscribe((status) => {
      if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT' || status === 'CLOSED') {
        hasDisconnected = true
      } else if (status === 'SUBSCRIBED' && hasDisconnected) {
        hasDisconnected = false
        handlers.onReconnect?.()
      }
    })

  return () => {
    void client.removeChannel(channel)
  }
}
