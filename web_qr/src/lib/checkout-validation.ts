import type { Location, OrderType, ShippingRate } from '../types'

export interface CheckoutValidationInput {
  isSupabaseConfigured: boolean
  itemCount: number
  hasUnavailableItems: boolean
  locationSelector: string | null
  storeLocation: Pick<Location, 'id' | 'is_open'> | null
  storeLocationError: string
  customerName: string
  customerWhatsapp: string
  orderType: OrderType
  deliveryAddress: string
  deliveryLandmark: string
  ratesLoading: boolean
  ratesError: string
  selectedRate: ShippingRate | null
}

export function extractPhoneDigits(value: string): string {
  return value.replace(/\D/g, '')
}

export function isValidWhatsAppDigits(value: string): boolean {
  const digits = extractPhoneDigits(value)
  return digits.length >= 9 && digits.length <= 15
}

export function validateCheckoutInput(input: CheckoutValidationInput): string | null {
  if (!input.isSupabaseConfigured) {
    return 'Supabase belum dikonfigurasi. Isi file .env terlebih dahulu.'
  }
  if (input.itemCount === 0) {
    return 'Keranjang masih kosong.'
  }
  if (input.hasUnavailableItems) {
    return 'Ada item di keranjang yang sudah habis. Kembali ke keranjang untuk memperbaruinya.'
  }
  if (!input.locationSelector || !input.storeLocation) {
    return (
      input.storeLocationError ||
      'Gerai belum dipilih. Buka checkout melalui tautan QR gerai.'
    )
  }
  if (!input.storeLocation.is_open) {
    return 'Gerai sedang tutup saat ini.'
  }
  if (!input.customerName.trim()) {
    return 'Nama penerima wajib diisi.'
  }
  if (!isValidWhatsAppDigits(input.customerWhatsapp)) {
    return 'Masukkan nomor WhatsApp yang valid (9–15 digit).'
  }
  if (input.orderType === 'DELIVERY' && !input.deliveryAddress.trim()) {
    return 'Alamat pengantaran wajib diisi.'
  }
  if (input.orderType === 'DELIVERY' && !input.deliveryLandmark.trim()) {
    return 'Patokan pengantaran wajib diisi.'
  }
  if (
    input.orderType === 'DELIVERY' &&
    `${input.deliveryAddress.trim()}\nPatokan: ${input.deliveryLandmark.trim()}`
      .length > 500
  ) {
    return 'Alamat dan patokan pengantaran maksimal 500 karakter.'
  }
  if (input.orderType === 'DELIVERY' && input.ratesLoading) {
    return 'Tunggu sampai tarif pengantaran selesai dimuat.'
  }
  if (input.orderType === 'DELIVERY' && !input.selectedRate) {
    return input.ratesError
      ? `Tarif pengantaran tidak tersedia: ${input.ratesError}`
      : 'Belum ada zona pengantaran aktif. Silakan hubungi gerai.'
  }
  return null
}
