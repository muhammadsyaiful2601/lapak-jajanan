import type { DeliveryLocationState, DeliveryLocationStatus } from '../types'

const DEFAULT_TIMEOUT_MS = 10000
const DEFAULT_MAX_AGE_MS = 60000

export function mapGeolocationError(code: number): {
  status: DeliveryLocationStatus
  message: string
} {
  switch (code) {
    case 1:
      return {
        status: 'permission_denied',
        message: 'Izin akses lokasi ditolak. Aktifkan izin lokasi di browser atau masukkan alamat secara manual.',
      }
    case 2:
      return {
        status: 'position_unavailable',
        message: 'Lokasi tidak dapat dideteksi. Pastikan GPS perangkat aktif dan coba lagi.',
      }
    case 3:
      return {
        status: 'timeout',
        message: 'Waktu pengambilan lokasi habis. Periksa sinyal GPS Anda lalu coba lagi.',
      }
    default:
      return {
        status: 'error',
        message: 'Terjadi kesalahan saat mengambil lokasi.',
      }
  }
}

export function isGeolocationSupported(): boolean {
  return typeof navigator !== 'undefined' && 'geolocation' in navigator
}

export function detectCurrentPosition(
  options: PositionOptions = {
    enableHighAccuracy: true,
    timeout: DEFAULT_TIMEOUT_MS,
    maximumAge: DEFAULT_MAX_AGE_MS,
  },
): Promise<DeliveryLocationState> {
  if (!isGeolocationSupported()) {
    return Promise.resolve({
      status: 'unsupported',
      coordinates: null,
      errorMessage: 'Browser Anda tidak mendukung fitur deteksi lokasi GPS.',
    })
  }

  if (typeof window !== 'undefined' && !window.isSecureContext) {
    return Promise.resolve({
      status: 'error',
      coordinates: null,
      errorMessage: 'Deteksi GPS hanya berfungsi pada koneksi aman (HTTPS atau localhost).',
    })
  }

  return new Promise((resolve) => {
    navigator.geolocation.getCurrentPosition(
      (position) => {
        resolve({
          status: 'success',
          coordinates: {
            latitude: position.coords.latitude,
            longitude: position.coords.longitude,
            accuracy: position.coords.accuracy,
            timestamp: position.timestamp || Date.now(),
          },
          errorMessage: null,
        })
      },
      (geoError) => {
        const mapped = mapGeolocationError(geoError.code)
        resolve({
          status: mapped.status,
          coordinates: null,
          errorMessage: mapped.message,
        })
      },
      options,
    )
  })
}
