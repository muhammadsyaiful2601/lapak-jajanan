const STORAGE_KEY = 'lapak-jajanan-location'
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function isUuid(value: string): boolean {
  return UUID_PATTERN.test(value.trim())
}

/** Deteksi lokasi dari QR code: /?location=<uuid|slug> (FR-P01). */
export function getLocationSelector(): string | null {
  if (typeof window === 'undefined') return null
  const fromQuery = new URLSearchParams(window.location.search).get('location')?.trim()
  if (fromQuery) {
    sessionStorage.setItem(STORAGE_KEY, fromQuery)
    return fromQuery
  }
  return sessionStorage.getItem(STORAGE_KEY)
}

export function saveLocationSelector(selector: string): void {
  if (typeof window === 'undefined') return
  const trimmed = selector.trim()
  if (trimmed) {
    sessionStorage.setItem(STORAGE_KEY, trimmed)
  }
}

export function getLocationLabel(resolvedName?: string | null): string {
  if (resolvedName?.trim()) return resolvedName.trim()
  const selector = getLocationSelector()
  if (!selector) return 'Lokasi belum dipilih'
  return selector === 'lokasi-utama'
    ? 'Lokasi Utama'
    : selector === 'pasar-kuliner'
      ? 'Pasar Kuliner'
      : 'Lokasi Terpilih'
}

export function buildGoogleMapsUrl(latitude: number, longitude: number): string {
  return `https://www.google.com/maps?q=${latitude},${longitude}`
}

export function buildDeliveryAddressText(address: string, detail?: string | null): string {
  const cleanAddress = address.trim()
  const cleanDetail = detail?.trim()
  if (!cleanDetail) return cleanAddress
  return `${cleanAddress} (${cleanDetail})`
}
