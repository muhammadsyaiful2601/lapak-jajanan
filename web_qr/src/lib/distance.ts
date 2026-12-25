export interface Coordinates {
  latitude: number
  longitude: number
}

/** Hitung jarak lintas besar (great-circle) antara dua titik koordinat dalam km. */
export function haversineDistanceKm(from: Coordinates, to: Coordinates): number {
  const toRad = (deg: number) => (deg * Math.PI) / 180
  const earthRadiusKm = 6371

  const dLat = toRad(to.latitude - from.latitude)
  const dLng = toRad(to.longitude - from.longitude)
  const lat1 = toRad(from.latitude)
  const lat2 = toRad(to.latitude)

  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) ** 2

  return 2 * earthRadiusKm * Math.asin(Math.sqrt(a))
}

/** Format jarak km ke string ringkas, misalnya 1,2 km. */
export function formatDistanceKm(distanceKm: number): string {
  return `${distanceKm.toFixed(1).replace('.', ',')} km`
}

/** Pengaturan ongkir per kilometer dari store_settings. */
export interface DeliverySettings {
  baseFee: number
  feePerKm: number
  distanceMultiplier: number
  maxKm: number
}

export interface RouteResponse {
  /** Jarak tempuh jalan dalam km (route.distance / 1000). */
  distanceKm: number
  /** Koordinat rute GeoJSON sebagai [lat, lng]. */
  coordinates: [number, number][]
}

export interface RouteResult extends RouteResponse {
  source: 'osrm'
}

interface FetchRouteOptions {
  /** Batas waktu request (ms). */
  timeoutMs?: number
}

/** Batasi waktu fetch agar UI tidak menggantung saat OSRM lambat/offline. */
async function fetchJsonWithTimeout<T>(
  url: string,
  timeoutMs: number,
): Promise<T> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    const response = await fetch(url, {
      signal: controller.signal,
      headers: { Accept: 'application/json' },
    })
    if (!response.ok) {
      throw new Error(`OSRM responded with ${response.status}`)
    }
    return (await response.json()) as T
  } finally {
    clearTimeout(timer)
  }
}

/**
 * Ambil rute jalan via OSRM public API (tanpa API key).
 * Mengembalikan null bila request gagal/timeout agar pemanggil bisa fallback.
 */
export async function fetchOsrmRoute(
  storeLat: number,
  storeLng: number,
  customerLat: number,
  customerLng: number,
  options: FetchRouteOptions = {},
): Promise<RouteResult | null> {
  const timeoutMs = options.timeoutMs ?? 5000
  const url = `https://router.project-osrm.org/route/v1/driving/${storeLng},${storeLat};${customerLng},${customerLat}?overview=full&geometries=geojson`

  try {
    const data = (await fetchJsonWithTimeout(url, timeoutMs)) as {
      code?: string
      routes?: Array<{
        distance: number
        geometry?: { coordinates?: Array<[number, number]> }
      }>
    }

    const route = data?.routes?.[0]
    const geometry = route?.geometry?.coordinates
    if (!route || !geometry || geometry.length < 2) {
      return null
    }

    // GeoJSON adalah [lng, lat], Leaflet/Leaflet marker mengharapkan [lat, lng].
    const coordinates: [number, number][] = geometry.map(
      ([lng, lat]) => [lat, lng],
    )

    return {
      distanceKm: route.distance / 1000,
      coordinates,
      source: 'osrm',
    }
  } catch {
    return null
  }
}

/** Hasil perhitungan ongkir per kilometer. */
export interface DeliveryCalcResult {
  distanceKm: number
  shippingFee: number
  isWithinMaxKm: boolean
  error: string | null
}

/** Hitung ongkir dari jarak jalan eksplisit (km), tanpa faktor koreksi. */
export function calculateShippingFeeFromDistance(
  settings: DeliverySettings,
  distanceKm: number,
): DeliveryCalcResult {
  const effectiveKm = distanceKm

  if (effectiveKm > settings.maxKm) {
    return {
      distanceKm: effectiveKm,
      shippingFee: 0,
      isWithinMaxKm: false,
      error: `Jarak ${effectiveKm.toFixed(1)} km melebihi batas pengantaran ${settings.maxKm.toFixed(1)} km.`,
    }
  }

  let shippingFee: number
  if (effectiveKm <= 1.0) {
    shippingFee = settings.baseFee
  } else {
    shippingFee =
      settings.baseFee + (Math.ceil(effectiveKm) - 1) * settings.feePerKm
  }

  return {
    distanceKm: effectiveKm,
    shippingFee,
    isWithinMaxKm: true,
    error: null,
  }
}

/** Hitung ongkir berdasarkan jarak (per km) dengan pembulatan ke atas (ceil).
 * `storeLat`/`storeLng` adalah koordinat titik lapak dari tabel lokasi aktif. */
export function calculateShippingFeePerKm({
  settings,
  storeLat,
  storeLng,
  customerLat,
  customerLng,
}: {
  settings: DeliverySettings
  storeLat: number
  storeLng: number
  customerLat: number
  customerLng: number
}): DeliveryCalcResult {
  const rawDistance = haversineDistanceKm(
    { latitude: storeLat, longitude: storeLng },
    { latitude: customerLat, longitude: customerLng },
  )

  const distanceKm = rawDistance * settings.distanceMultiplier

  if (distanceKm > settings.maxKm) {
    return {
      distanceKm,
      shippingFee: 0,
      isWithinMaxKm: false,
      error: `Jarak ${distanceKm.toFixed(1)} km melebihi batas pengantaran ${settings.maxKm.toFixed(1)} km.`,
    }
  }

  let shippingFee: number
  if (distanceKm <= 1.0) {
    shippingFee = settings.baseFee
  } else {
    shippingFee =
      settings.baseFee + (Math.ceil(distanceKm) - 1) * settings.feePerKm
  }

  return {
    distanceKm,
    shippingFee,
    isWithinMaxKm: true,
    error: null,
  }
}
