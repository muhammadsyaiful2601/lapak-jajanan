import type { Location, OrderType } from '../types'
import type { DeliveryCalcResult } from './distance'
import { getLocationStatus } from './location-status'

export interface CheckoutValidationInput {
  isSupabaseConfigured: boolean
  itemCount: number
  hasUnavailableItems: boolean
  locationSelector: string | null
  storeLocation: Pick<Location, 'id' | 'is_open' | 'name' | 'open_time' | 'close_time'> | null
  now?: Date
  storeLocationError: string
  customerName: string
  customerWhatsapp: string
  orderType: OrderType
  deliveryAddress: string
  deliveryLandmark: string
  deliverySettingsLoading: boolean
  deliverySettingsError: string
  deliveryCalc: DeliveryCalcResult | null
  /** Izinkan pesanan meski gerai tutup (pilihan "po dahulu" pelanggan). */
  allowClosedStore: boolean
}

export type CheckoutValidationResult =
  | { ok: true }
  | { ok: false; error: string }
  | { ok: false; closedStore: true; apology: string }

export function extractPhoneDigits(value: string): string {
  return value.replace(/\D/g, '')
}

export function isValidWhatsAppDigits(value: string): boolean {
  const digits = extractPhoneDigits(value)
  return digits.length >= 9 && digits.length <= 15
}

export function validateCheckoutInput(input: CheckoutValidationInput): CheckoutValidationResult {
  if (!input.isSupabaseConfigured) {
    return { ok: false, error: 'Supabase belum dikonfigurasi. Isi file .env terlebih dahulu.' }
  }
  if (input.itemCount === 0) {
    return { ok: false, error: 'Keranjang masih kosong.' }
  }
  if (input.hasUnavailableItems) {
    return {
      ok: false,
      error: 'Menu ini tidak tersedia lagi, harap pilih menu lainnya.',
    }
  }
  if (!input.locationSelector || !input.storeLocation) {
    return {
      ok: false,
      error:
        input.storeLocationError ||
        'Gerai belum dipilih. Buka checkout melalui tautan QR gerai.',
    }
  }
  const locationStatus = getLocationStatus(input.storeLocation, input.now)
  if (!locationStatus.isOpen && !input.allowClosedStore) {
    const openTime = input.storeLocation.open_time?.slice(0, 5) ?? ''
    const closeTime = input.storeLocation.close_time?.slice(0, 5) ?? ''
    const statusLabel = locationStatus.isPreorder
      ? 'Tutup • Mode PO'
      : locationStatus.label
    return {
      ok: false,
      closedStore: true,
      apology:
        `Mohon maaf, ${input.storeLocation.name ?? 'gerai'} ${statusLabel.toLowerCase()} saat ini. ` +
        `Jam operasional ${openTime}–${closeTime} WIB.`,
    }
  }
  if (!input.customerName.trim()) {
    return { ok: false, error: 'Nama penerima wajib diisi.' }
  }
  if (!isValidWhatsAppDigits(input.customerWhatsapp)) {
    return {
      ok: false,
      error: 'Masukkan nomor WhatsApp yang valid (9–15 digit).',
    }
  }
  if (input.orderType === 'DELIVERY' && !input.deliveryAddress.trim()) {
    return { ok: false, error: 'Alamat pengantaran wajib diisi.' }
  }
  if (input.orderType === 'DELIVERY' && !input.deliveryLandmark.trim()) {
    return { ok: false, error: 'Patokan pengantaran wajib diisi.' }
  }
  if (
    input.orderType === 'DELIVERY' &&
    `${input.deliveryAddress.trim()}\nPatokan: ${input.deliveryLandmark.trim()}`
      .length > 500
  ) {
    return { ok: false, error: 'Alamat dan patokan pengantaran maksimal 500 karakter.' }
  }
  if (input.orderType === 'DELIVERY' && input.deliverySettingsLoading) {
    return { ok: false, error: 'Tunggu sampai pengaturan ongkir selesai dimuat.' }
  }
  if (input.orderType === 'DELIVERY' && input.deliverySettingsError) {
    return {
      ok: false,
      error: `Pengaturan ongkir tidak tersedia: ${input.deliverySettingsError}`,
    }
  }
  if (
    input.orderType === 'DELIVERY' &&
    input.deliveryCalc &&
    !input.deliveryCalc.isWithinMaxKm
  ) {
    return {
      ok: false,
      error: input.deliveryCalc.error ?? 'Lokasi pengantaran di luar jangkauan.',
    }
  }
  return { ok: true }
}
