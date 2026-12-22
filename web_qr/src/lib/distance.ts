import type { ShippingRate } from '../types'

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

/**
 * Cari tarif ongkir yang cocok dengan jarak.
 * Zona cocok bila min_distance_km <= jarak < max_distance_km.
 * max_distance_km null berarti zona terbatas atas (open-ended).
 */
export function findShippingRateForDistance(
  rates: readonly ShippingRate[],
  distanceKm: number,
): ShippingRate | null {
  const activeRates = rates.filter((rate) => rate.is_active)

  const match = activeRates.find(
    (rate) =>
      distanceKm >= rate.min_distance_km &&
      (rate.max_distance_km === null || distanceKm < rate.max_distance_km),
  )

  return match ?? null
}

/** Cek apakah jarak masih tercakup oleh minimal satu zona aktif. */
export function isDistanceCovered(
  rates: readonly ShippingRate[],
  distanceKm: number,
): boolean {
  return findShippingRateForDistance(rates, distanceKm) !== null
}
