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
