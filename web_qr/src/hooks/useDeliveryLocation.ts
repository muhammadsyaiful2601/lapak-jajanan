import { useCallback, useMemo, useState } from 'react'
import { buildGoogleMapsUrl } from '../lib/location'
import { detectCurrentPosition } from '../services/location.service'
import type { DeliveryLocationState } from '../types'

const INITIAL_STATE: DeliveryLocationState = {
  status: 'idle',
  coordinates: null,
  errorMessage: null,
}

export function useDeliveryLocation() {
  const [locationState, setLocationState] = useState<DeliveryLocationState>(INITIAL_STATE)
  const [sharedToWhatsApp, setSharedToWhatsApp] = useState(false)

  const detectLocation = useCallback(async () => {
    setSharedToWhatsApp(false)
    setLocationState({
      status: 'loading',
      coordinates: null,
      errorMessage: null,
    })
    const result = await detectCurrentPosition()
    setLocationState(result)
    return result
  }, [])

  const resetLocation = useCallback(() => {
    setSharedToWhatsApp(false)
    setLocationState(INITIAL_STATE)
  }, [])

  const mapsUrl = useMemo(() => {
    if (!locationState.coordinates) return ''
    return buildGoogleMapsUrl(
      locationState.coordinates.latitude,
      locationState.coordinates.longitude,
    )
  }, [locationState.coordinates])

  const openWhatsAppLocation = useCallback(() => {
    if (!mapsUrl) return
    const message = encodeURIComponent(
      `Halo Lapak Jajanan, ini lokasi pengantaran saya: ${mapsUrl}`,
    )
    window.open(`https://wa.me/?text=${message}`, '_blank', 'noopener,noreferrer')
    setSharedToWhatsApp(true)
  }, [mapsUrl])

  return {
    status: locationState.status,
    coordinates: locationState.coordinates,
    errorMessage: locationState.errorMessage,
    mapsUrl,
    sharedToWhatsApp,
    detectLocation,
    resetLocation,
    openWhatsAppLocation,
  }
}
