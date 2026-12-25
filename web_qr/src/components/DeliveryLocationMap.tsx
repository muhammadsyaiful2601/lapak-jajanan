import { useEffect, useRef } from 'react'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'

interface DeliveryLocationMapProps {
  value: { latitude: number; longitude: number } | null
  onChange: (latitude: number, longitude: number) => void
  /** Posisi gerai aktif (diatur admin) sebagai acuan area pengantaran. */
  outlet?: { latitude: number; longitude: number; name?: string } | null
  /** Koordinat rute jalan OSRM ([lat, lng]) bila tersedia. */
  routeCoords?: [number, number][] | null
  /** Sumber jalur rute: rute jalan (OSRM) atau estimasi garis lurus. */
  routeSource?: 'osrm' | 'fallback'
}

/** Fokus awal peta ke area gerai utama (Senja Tebet), bukan skala nasional. */
const DEFAULT_CENTER: L.LatLngExpression = [-6.23841, 106.85292]
const DEFAULT_ZOOM = 15

function createPinIcon() {
  return L.divIcon({
    className: 'c-leaflet-icon',
    html: '<span class="c-map-pin" aria-hidden="true"></span>',
    iconSize: [28, 28],
    iconAnchor: [14, 28],
  })
}

function createOutletIcon() {
  return L.divIcon({
    className: 'c-leaflet-icon',
    html: '<span class="c-map-pin c-map-pin--outlet" aria-hidden="true"></span>',
    iconSize: [30, 30],
    iconAnchor: [15, 30],
  })
}

export function DeliveryLocationMap({
  value,
  onChange,
  outlet,
  routeCoords,
  routeSource = 'fallback',
}: DeliveryLocationMapProps) {
  const containerRef = useRef<HTMLDivElement>(null)
  const mapRef = useRef<L.Map | null>(null)
  const markerRef = useRef<L.Marker | null>(null)
  const outletMarkerRef = useRef<L.Marker | null>(null)
  const routeLineRef = useRef<L.Polyline | null>(null)
  const onChangeRef = useRef(onChange)
  const placePinRef = useRef<(latitude: number, longitude: number) => void>(
    () => {},
  )
  const latitude = value?.latitude
  const longitude = value?.longitude
  const outletLat = outlet?.latitude
  const outletLng = outlet?.longitude
  const outletName = outlet?.name

  useEffect(() => {
    onChangeRef.current = onChange
  }, [onChange])

  useEffect(() => {
    if (!containerRef.current) return

    const map = L.map(containerRef.current, { scrollWheelZoom: false }).setView(
      DEFAULT_CENTER,
      DEFAULT_ZOOM,
    )

    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19,
      attribution:
        '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>',
    }).addTo(map)

    const placePin = (latitude: number, longitude: number) => {
      const position: L.LatLngExpression = [latitude, longitude]
      let marker = markerRef.current
      if (marker) {
        marker.setLatLng(position)
      } else {
        marker = L.marker(position, {
          draggable: true,
          icon: createPinIcon(),
        }).addTo(map)
        marker.on('dragend', () => {
          const movedTo = marker?.getLatLng()
          if (movedTo) onChangeRef.current(movedTo.lat, movedTo.lng)
        })
        markerRef.current = marker
      }

      map.setView(position, Math.max(map.getZoom(), 15))
      onChangeRef.current(latitude, longitude)
    }

    placePinRef.current = placePin
    map.on('click', ({ latlng }) => {
      placePinRef.current(latlng.lat, latlng.lng)
    })
    mapRef.current = map

    return () => {
      placePinRef.current = () => {}
      markerRef.current = null
      outletMarkerRef.current = null
      if (routeLineRef.current) {
        routeLineRef.current.remove()
        routeLineRef.current = null
      }
      mapRef.current = null
      map.remove()
    }
  }, [])

  useEffect(() => {
    if (!mapRef.current) return
    if (outletLat === undefined || outletLng === undefined) {
      if (outletMarkerRef.current) {
        outletMarkerRef.current.remove()
        outletMarkerRef.current = null
      }
      return
    }
    const position: L.LatLngExpression = [outletLat, outletLng]
    if (!outletMarkerRef.current) {
      outletMarkerRef.current = L.marker(position, {
        draggable: false,
        icon: createOutletIcon(),
        keyboard: false,
      })
        .addTo(mapRef.current)
        .bindTooltip(outletName ? `Gerai: ${outletName}` : 'Lokasi gerai', {
          direction: 'top',
          offset: [0, -28],
        })
    } else {
      outletMarkerRef.current.setLatLng(position)
      outletMarkerRef.current.setTooltipContent(
        outletName ? `Gerai: ${outletName}` : 'Lokasi gerai',
      )
    }

    // If no customer pin yet, center on outlet so user sees where the store is.
    if (latitude === undefined || longitude === undefined) {
      mapRef.current.setView(position, Math.max(mapRef.current.getZoom(), 15))
    }
  }, [outletLat, outletLng, outletName, latitude, longitude])

  // Gambar rute dari gerai ke titik pengantaran (OSRM jika ada, fallback garis lurus).
  useEffect(() => {
    if (!mapRef.current) return

    const hasOutlet = outletLat != null && outletLng != null
    const hasCustomer = latitude != null && longitude != null

    if (routeLineRef.current) {
      routeLineRef.current.remove()
      routeLineRef.current = null
    }

    if (!hasOutlet || !hasCustomer) return

    const usesRoadRoute =
      routeSource === 'osrm' && routeCoords != null && routeCoords.length >= 2

    const positions: L.LatLngExpression[] = usesRoadRoute
      ? routeCoords!.map(([lat, lng]) => [lat, lng])
      : [
          [outletLat, outletLng],
          [latitude, longitude],
        ]

    const route = L.polyline(positions, {
      color: '#7C3A1F',
      weight: 4,
      opacity: 0.9,
      ...(usesRoadRoute
        ? { dashArray: undefined, lineJoin: 'round', lineCap: 'round' }
        : { dashArray: '7, 8', lineJoin: 'round', lineCap: 'round' }),
    }).addTo(mapRef.current)

    routeLineRef.current = route

    mapRef.current.fitBounds(route.getBounds(), { padding: [60, 60] })
  }, [outletLat, outletLng, latitude, longitude, routeCoords, routeSource])

  useEffect(() => {
    if (latitude === undefined || longitude === undefined || !mapRef.current) {
      return
    }

    const position: L.LatLngExpression = [latitude, longitude]
    let marker = markerRef.current
    if (marker) {
      marker.setLatLng(position)
    } else {
      marker = L.marker(position, {
        draggable: true,
        icon: createPinIcon(),
      }).addTo(mapRef.current)
      marker.on('dragend', () => {
        const movedTo = marker?.getLatLng()
        if (movedTo) onChangeRef.current(movedTo.lat, movedTo.lng)
      })
      markerRef.current = marker
    }
    mapRef.current.setView(position, Math.max(mapRef.current.getZoom(), 15))
  }, [latitude, longitude])

  return (
    <div
      ref={containerRef}
      className="c-leaflet-map"
      role="application"
      aria-label="Peta lokasi pengantaran. Klik peta atau geser pin untuk memilih lokasi."
    />
  )
}
