import { useEffect, useRef, useState } from 'react'
import { useCart } from '../context/useCart'
import { getLocationSelector } from '../lib/location'
import {
  fetchActiveShippingRates,
  fetchCatalogSnapshot,
  fetchLocationBySelector,
  subscribeCatalogRealtime,
} from '../services/catalog.service'
import { submitOrder } from '../services/order.service'
import type { CreateOrderPayload, Location, ShippingRate } from '../types'

export function useCheckout() {
  const { items, subtotal, hasUnavailableItems, syncWithCatalog, clear } = useCart()
  const [rates, setRates] = useState<ShippingRate[]>([])
  const [selectedRateId, setSelectedRateId] = useState('')
  const [ratesLoading, setRatesLoading] = useState(true)
  const [ratesError, setRatesError] = useState('')

  const [locationSelector] = useState(getLocationSelector)
  const [storeLocation, setStoreLocation] = useState<Location | null>(null)
  const [storeLocationError, setStoreLocationError] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [idempotencyKey, setIdempotencyKey] = useState(() => crypto.randomUUID())
  const submittingRef = useRef(false)

  useEffect(() => {
    let active = true

    async function loadCheckoutData(showLoader: boolean) {
      if (showLoader) setRatesLoading(true)
      try {
        const [loadedRates, snapshot] = await Promise.all([
          fetchActiveShippingRates(),
          fetchCatalogSnapshot(),
        ])
        if (!active) return
        setRatesError('')
        setRates(loadedRates)
        setSelectedRateId((current) =>
          loadedRates.some((rate) => rate.id === current)
            ? current
            : (loadedRates[0]?.id ?? ''),
        )
        syncWithCatalog(snapshot.menus, snapshot.toppings)
      } catch (caught) {
        if (active) {
          setRatesError(
            caught instanceof Error
              ? caught.message
              : 'Tarif pengantaran gagal dimuat.',
          )
        }
      } finally {
        if (active) setRatesLoading(false)
      }
    }

    void loadCheckoutData(false)

    const unsubscribe = subscribeCatalogRealtime({
      onShippingRateChange: () => {
        if (active) void loadCheckoutData(false)
      },
      onMenuChange: () => {
        if (active) void loadCheckoutData(false)
      },
      onToppingChange: () => {
        if (active) void loadCheckoutData(false)
      },
      onLocationChange: (payload) => {
        if (!active || !locationSelector) return
        if (payload.eventType === 'UPDATE' || payload.eventType === 'INSERT') {
          const updated = payload.new as Location
          if (updated.id === locationSelector || updated.slug === locationSelector) {
            setStoreLocation(updated)
          }
        }
      },
      onReconnect: () => {
        if (active) void loadCheckoutData(false)
      },
    })

    return () => {
      active = false
      unsubscribe()
    }
  }, [locationSelector, syncWithCatalog])

  useEffect(() => {
    if (!locationSelector) return
    let active = true

    void (async () => {
      try {
        const loc = await fetchLocationBySelector(locationSelector)
        if (!active) return
        setStoreLocation(loc)
        setStoreLocationError(loc ? '' : 'Lokasi gerai dari tautan QR tidak ditemukan.')
      } catch (caught) {
        if (active) {
          setStoreLocationError(
            caught instanceof Error
              ? caught.message
              : 'Informasi lokasi gerai gagal dimuat.',
          )
        }
      }
    })()

    return () => {
      active = false
    }
  }, [locationSelector])

  async function placeOrder(
    payload: Omit<CreateOrderPayload, 'items' | 'locationId' | 'idempotencyKey'>,
  ) {
    if (submittingRef.current) {
      throw new Error('Pesanan sedang diproses. Mohon tunggu sebentar.')
    }
    if (items.length === 0) {
      throw new Error('Keranjang masih kosong.')
    }
    if (hasUnavailableItems) {
      throw new Error('Ada item di keranjang yang sudah habis. Periksa keranjang terlebih dahulu.')
    }
    const resolvedLocationId = storeLocation?.id ?? locationSelector
    if (!resolvedLocationId) {
      throw new Error('Gerai belum dipilih. Buka checkout melalui tautan QR gerai.')
    }
    if (storeLocation && !storeLocation.is_open) {
      throw new Error('Gerai sedang tutup saat ini.')
    }

    submittingRef.current = true
    setSubmitting(true)
    try {
      const order = await submitOrder({
        ...payload,
        idempotencyKey,
        locationId: resolvedLocationId,
        items: items.map((item) => ({
          menuId: item.menuId,
          variantId: item.variantId ?? 'reguler',
          toppingIds: (item.toppings ?? []).map((t) => t.id),
          quantity: item.quantity,
          note: item.note,
        })),
      })
      clear()
      setIdempotencyKey(crypto.randomUUID())
      return order
    } finally {
      submittingRef.current = false
      setSubmitting(false)
    }
  }

  return {
    items,
    subtotal,
    hasUnavailableItems,
    rates,
    selectedRateId,
    setSelectedRateId,
    ratesLoading,
    ratesError,
    locationSelector,
    storeLocation,
    storeLocationError,
    submitting,
    placeOrder,
  }
}
