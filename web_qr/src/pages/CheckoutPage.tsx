import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon, SectionCard } from '../components/customer-ui'
import { useToast } from '../components/useToast'
import { SetupNotice } from '../components/SetupNotice'
import { DeliveryLocationMap } from '../components/DeliveryLocationMap'
import { useActiveLocation } from '../context/useActiveLocation'
import { useCart } from '../context/useCart'
import { createOnlineOrder } from '../lib/payments'
import { validateCheckoutInput } from '../lib/checkout-validation'
import { formatRupiah, isSupabaseConfigured, supabase } from '../lib/supabase'
import {
  buildTrackingPath,
  generateTicketCode,
  isTicketCodeConflict,
  saveTrackingTokenForTicket,
} from '../lib/ticketCode'
import {
  formatDistanceKm,
  calculateShippingFeePerKm,
  calculateShippingFeeFromDistance,
  fetchOsrmRoute,
} from '../lib/distance'
import type { DeliverySettings } from '../lib/distance'
import '../customer.css'

type OrderType = 'DELIVERY' | 'PICKUP'
type PaymentMethod = 'CASH' | 'QRIS'
type LocationState = 'initial' | 'loading' | 'found' | 'shared' | 'failed'

const CONTACT_KEY = 'lapak-jajanan-customer-contact'

interface SavedContact {
  name?: string
  whatsapp?: string
}

/** Identitas pelanggan dari kunjungan sebelumnya (localStorage). */
function readSavedContact(): SavedContact {
  try {
    const raw = localStorage.getItem(CONTACT_KEY)
    if (!raw) return {}
    return JSON.parse(raw) as SavedContact
  } catch {
    return {}
  }
}

function phoneDigits(value: string) {
  return value.replace(/\D/g, '')
}

export function CheckoutPage() {
  const { items, subtotal, clear, hasUnavailableItems } = useCart()
  const navigate = useNavigate()
  const { node: toast } = useToast()

  const [deliverySettings, setDeliverySettings] = useState<DeliverySettings | null>(null)
  const [paymentGatewayEnabled, setPaymentGatewayEnabled] = useState<boolean | null>(null)
  const [storeCoords, setStoreCoords] = useState<{ lat: number; lng: number } | null>(null)
  const [deliverySettingsLoading, setDeliverySettingsLoading] = useState(Boolean(supabase))
  const [deliverySettingsError, setDeliverySettingsError] = useState('')
  const {
    location: pickupLocation,
    label: locationLabel,
    isLoading: locationLoading,
    error: locationProviderError,
    now,
  } = useActiveLocation()
  const resolvedLocationId = pickupLocation?.id ?? ''
  const pickupLocationError =
    locationProviderError ??
    (supabase && !locationLoading && !pickupLocation
      ? 'Belum ada gerai aktif yang tersedia.'
      : '')
  const [orderType, setOrderType] = useState<OrderType>('DELIVERY')
  const [paymentMethod, setPaymentMethod] = useState<PaymentMethod>('CASH')
  const [customerName, setCustomerName] = useState(() => readSavedContact().name ?? '')
  const [whatsapp, setWhatsapp] = useState(() => readSavedContact().whatsapp ?? '')
  const [deliveryAddress, setDeliveryAddress] = useState('')
  const [deliveryLandmark, setDeliveryLandmark] = useState('')
  const [locationState, setLocationState] = useState<LocationState>('initial')
  const [coordinates, setCoordinates] = useState<{
    latitude: number
    longitude: number
  } | null>(null)
  const [locationAccuracy, setLocationAccuracy] = useState<number | null>(null)
  const [routeCoords, setRouteCoords] = useState<[number, number][] | null>(null)
  const [routeSource, setRouteSource] = useState<'osrm' | 'fallback'>('fallback')
  const [osrmDistanceKm, setOsrmDistanceKm] = useState<number | null>(null)
  const [error, setError] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [closedStoreModal, setClosedStoreModal] = useState(false)
  const [closedStoreApology, setClosedStoreApology] = useState('')
  const proceedDespiteClosedStoreRef = useRef(false)

  // Kode tiket dibuat otomatis (TKT-101, TKT-102, ...) saat halaman dibuka.
  const [ticketCode, setTicketCode] = useState('')

  useEffect(() => {
    let cancelled = false
    void generateTicketCode(supabase)
      .then((code) => {
        if (!cancelled) setTicketCode(code)
      })
      .catch((caught: unknown) => {
        if (!cancelled) {
          setError(
            caught instanceof Error
              ? caught.message
              : 'Gagal memuat kode tiket pesanan.',
          )
        }
      })
    return () => {
      cancelled = true
    }
  }, [])

  // Isi ulang identitas pelanggan dilakukan lewat nilai awal useState di atas.
  useEffect(() => {
    if (!supabase) return

    let active = true
    void (async () => {
      try {
        const [settingsResult, locationsResult] = await Promise.all([
          supabase
            .from('store_settings')
            .select('delivery_base_fee, delivery_fee_per_km, delivery_distance_multiplier, delivery_max_km, payment_gateway_enabled, qr_image_url')
            .eq('id', 1)
            .maybeSingle(),
          supabase
            .from('locations')
            .select('latitude, longitude')
            .eq('is_deleted', false)
            .not('latitude', 'is', null)
            .not('longitude', 'is', null)
            .order('created_at', { ascending: false })
            .limit(1)
            .maybeSingle(),
        ])
        if (settingsResult.error) throw settingsResult.error
        if (!active) return
        if (settingsResult.data) {
          const data = settingsResult.data
          setDeliverySettings({
            baseFee: Number(data.delivery_base_fee),
            feePerKm: Number(data.delivery_fee_per_km),
            distanceMultiplier: Number(data.delivery_distance_multiplier),
            maxKm: Number(data.delivery_max_km),
          })
          setPaymentGatewayEnabled(Boolean(data.payment_gateway_enabled))
        }
        if (locationsResult.error) throw locationsResult.error
        if (!active) return
        if (locationsResult.data) {
          const loc = locationsResult.data
          setStoreCoords({
            lat: Number(loc.latitude),
            lng: Number(loc.longitude),
          })
        }
      } catch (caught) {
        if (active) {
          const msg =
            caught instanceof Error ? caught.message : 'Pengaturan ongkir gagal dimuat.'
          setDeliverySettingsError(msg)
        }
      } finally {
        if (active) setDeliverySettingsLoading(false)
      }
    })()

    return () => {
      active = false
    }
  }, [])

  // Nilai rute efektif: dibatalkan bila titik lokasi/gerai belum lengkap.
  const hasRoutingInput =
    orderType === 'DELIVERY' && Boolean(coordinates) && Boolean(storeCoords)
  const activeRouteSource =
    hasRoutingInput && routeSource === 'osrm' ? 'osrm' : 'fallback'
  const activeOsrmDistanceKm =
    hasRoutingInput && routeSource === 'osrm' ? osrmDistanceKm : null
  const activeRouteCoords = hasRoutingInput ? routeCoords : null

  // Hitung otomatis jarak dari gerak ke titik pengantaran dan ongkir per km.
  const deliveryCalc = useMemo(() => {
    if (
      orderType !== 'DELIVERY' ||
      !coordinates ||
      !deliverySettings ||
      !storeCoords
    ) {
      return null
    }
    if (activeRouteSource === 'osrm' && activeOsrmDistanceKm != null) {
      return calculateShippingFeeFromDistance(deliverySettings, activeOsrmDistanceKm)
    }
    return calculateShippingFeePerKm({
      settings: deliverySettings,
      storeLat: storeCoords.lat,
      storeLng: storeCoords.lng,
      customerLat: coordinates.latitude,
      customerLng: coordinates.longitude,
    })
  }, [
    coordinates,
    deliverySettings,
    storeCoords,
    orderType,
    activeRouteSource,
    activeOsrmDistanceKm,
  ])

  const distanceKm = deliveryCalc?.distanceKm ?? null
  const shippingFee = orderType === 'DELIVERY' ? deliveryCalc?.shippingFee ?? 0 : 0
  const deliveryError = deliveryCalc?.error ?? null
  const total = subtotal + shippingFee

  // Ambil rute jalan OSRM (debounce 400ms, timeout 5s) dengan fallback garis lurus.
  useEffect(() => {
    if (!hasRoutingInput || !coordinates || !storeCoords) return

    let cancelled = false
    const timer = setTimeout(() => {
      void fetchOsrmRoute(
        storeCoords.lat,
        storeCoords.lng,
        coordinates.latitude,
        coordinates.longitude,
        { timeoutMs: 5000 },
      ).then((route) => {
        if (cancelled) return
        if (route) {
          setRouteCoords(route.coordinates)
          setRouteSource('osrm')
          setOsrmDistanceKm(route.distanceKm)
        } else {
          setRouteCoords(null)
          setRouteSource('fallback')
          setOsrmDistanceKm(null)
        }
      })
    }, 400)

    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [hasRoutingInput, storeCoords, coordinates, orderType])

  const mapsUrl = useMemo(
    () =>
      coordinates
        ? `https://maps.google.com/?q=${coordinates.latitude},${coordinates.longitude}`
        : '',
    [coordinates],
  )

  function detectLocation() {
    setLocationState('loading')
    if (!('geolocation' in navigator)) {
      setLocationState('failed')
      return
    }
    navigator.geolocation.getCurrentPosition(
      (position) => {
        setCoordinates({
          latitude: position.coords.latitude,
          longitude: position.coords.longitude,
        })
        setLocationAccuracy(position.coords.accuracy)
        setLocationState('found')
      },
      () => setLocationState('failed'),
      { enableHighAccuracy: true, timeout: 8000, maximumAge: 60000 },
    )
  }

  function openWhatsAppLocation() {
    if (!mapsUrl) return
    const message = encodeURIComponent(
      `Halo Lapak Jajanan, ini lokasi pengantaran saya: ${mapsUrl}`,
    )
    window.open(`https://wa.me/?text=${message}`, '_blank', 'noopener,noreferrer')
    setLocationState('shared')
  }

  async function submitOrder() {
    setError('')

    if (!supabase) {
      setError('Supabase belum dikonfigurasi. Isi file .env terlebih dahulu.')
      return
    }

    const validationError = validateCheckoutInput({
      isSupabaseConfigured,
      itemCount: items.length,
      hasUnavailableItems,
      locationSelector: resolvedLocationId || null,
      storeLocation: pickupLocation,
      now,
      storeLocationError: pickupLocationError,
      customerName,
      customerWhatsapp: whatsapp,
      orderType,
      deliveryAddress,
      deliveryLandmark,
      deliverySettingsLoading,
      deliverySettingsError,
      deliveryCalc,
      allowClosedStore: proceedDespiteClosedStoreRef.current,
    })

    if (validationError.ok === false) {
      if ('closedStore' in validationError && validationError.closedStore) {
        proceedDespiteClosedStoreRef.current = false
        setClosedStoreApology(validationError.apology)
        setClosedStoreModal(true)
      } else if ('error' in validationError) {
        proceedDespiteClosedStoreRef.current = false
        setError(validationError.error)
      }
      return
    }
    if (orderType === 'DELIVERY' && !coordinates) {
      setError('Pilih titik lokasi pengantaran pada peta atau gunakan GPS.')
      return
    }
    if (orderType === 'DELIVERY' && coordinates && deliveryCalc && !deliveryCalc.isWithinMaxKm) {
      setError(
        deliveryCalc.error ?? `Lokasi pengantaran (${formatDistanceKm(distanceKm ?? 0)} dari gerai) di luar jangkauan pengantaran.`,
      )
      return
    }

    setSubmitting(true)
    try {
      // Pesanan CASH & QRIS dibuat lewat Edge Function: harga dihitung ulang
      // di server dan kredensial gateway tidak pernah menyentuh browser.
      let activeTicketCode = ticketCode || (await generateTicketCode(supabase))
      let result: Awaited<ReturnType<typeof createOnlineOrder>> | null = null

      const maxAttempts = 3
      for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
        try {
          result = await createOnlineOrder({
            ticket_code: activeTicketCode,
            location_id: resolvedLocationId,
            order_type: orderType,
            payment_method: paymentMethod,
            customer_name: customerName.trim(),
            customer_whatsapp: whatsapp.trim(),
            delivery_address:
              orderType === 'DELIVERY'
                ? `${deliveryAddress.trim()}\nPatokan: ${deliveryLandmark.trim()}`
                : null,
            delivery_lat:
              orderType === 'DELIVERY' ? coordinates?.latitude ?? null : null,
            delivery_lng:
              orderType === 'DELIVERY' ? coordinates?.longitude ?? null : null,
            items: items.map((item) => ({
              menu_id: item.menuId,
              quantity: item.quantity,
              note: item.note,
              variant_id: item.variantId ?? 'reguler',
              topping_ids: item.toppings?.map((topping) => topping.id) ?? [],
            })),
          })
          break
        } catch (caught) {
          if (isTicketCodeConflict(caught) && attempt < maxAttempts) {
            activeTicketCode = await generateTicketCode(supabase)
            setTicketCode(activeTicketCode)
            continue
          }
          throw caught
        }
      }

      if (!result) {
        throw new Error('Gagal membuat pesanan setelah beberapa percobaan.')
      }

      const trackingToken = result.order.tracking_token?.trim() ?? ''
      if (trackingToken) {
        saveTrackingTokenForTicket(result.order.ticket_code, trackingToken)
      }
      localStorage.setItem(
        CONTACT_KEY,
        JSON.stringify({
          name: customerName.trim(),
          whatsapp: whatsapp.trim(),
          lastTicketCode: result.order.ticket_code,
        }),
      )
      clear()
      if (paymentMethod === 'QRIS' && result.payment) {
        // Gateway aktif: tampilkan QRIS Midtrans di halaman pembayaran
        const tokenQuery = trackingToken
          ? `?token=${encodeURIComponent(trackingToken)}`
          : ''
        navigate(
          `/pay/${result.order.ticket_code}${tokenQuery}`,
          { replace: true },
        )
      } else if (paymentMethod === 'QRIS' && result.qr_image_url) {
        // Gateway nonaktif: tampilkan QR statis di halaman pembayaran
        const tokenQuery = trackingToken
          ? `?token=${encodeURIComponent(trackingToken)}`
          : ''
        navigate(
          `/pay/${result.order.ticket_code}${tokenQuery}&manual=1`,
          { replace: true },
        )
      } else if (trackingToken) {
        navigate(buildTrackingPath(trackingToken))
      } else {
        navigate(`/pay/${result.order.ticket_code}`, { replace: true })
      }
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : 'Terjadi kesalahan saat checkout')
    } finally {
      setSubmitting(false)
    }
  }

  async function handleSubmit(event: FormEvent) {
    event.preventDefault()
    await submitOrder()
  }

  const locationBody = () => {
    switch (locationState) {
      case 'initial':
        return (
          <>
            <div className="c-loc-intro">
              <span className="c-square-icon">
                <Icon name="add_location_alt" />
              </span>
              <div>
                <h3>Lokasi Pengantaran</h3>
                <p>Bagikan titik lokasi agar kurir mudah menemukan alamat Anda.</p>
              </div>
            </div>
            <button type="button" className="c-wide-button" onClick={detectLocation}>
              <Icon name="my_location" />
              Gunakan Lokasi Saya
            </button>
          </>
        )
      case 'loading':
        return (
          <>
            <div className="c-loc-intro">
              <span className="c-square-icon">
                <Icon name="location_searching" />
              </span>
              <div>
                <h3>Sedang mendeteksi lokasi...</h3>
                <p>Mohon tunggu sebentar.</p>
              </div>
            </div>
            <div className="c-spin" />
          </>
        )
      case 'found':
        return (
          <>
            <div className="c-found-head">
              <Icon name="check_circle" />
              <span>Lokasi berhasil ditemukan</span>
              <span className="c-gps">
                {locationAccuracy === null
                  ? 'Lokasi peta'
                  : `GPS ±${Math.round(locationAccuracy)} m`}
              </span>
            </div>
            <div className="c-coord-tile">
              <span className="c-square-icon">
                <Icon name="location_on" />
              </span>
              <div className="c-coord-tile-main">
                <strong>
                  Koordinat: {coordinates?.latitude.toFixed(6)},{' '}
                  {coordinates?.longitude.toFixed(6)}
                </strong>
                <span>Titik lokasi ini akan disimpan bersama pesanan.</span>
              </div>
              <button type="button" className="c-text-button" onClick={detectLocation}>
                <Icon name="refresh" />
                Perbarui
              </button>
            </div>
            <button type="button" className="c-wide-button wa" onClick={openWhatsAppLocation}>
              <Icon name="share_location" />
              Bagikan Lokasi via WhatsApp
            </button>
            <p className="c-center-hint">
              WhatsApp akan terbuka dengan tautan Google Maps untuk Anda bagikan.
            </p>
          </>
        )
      case 'shared':
        return (
          <>
            <div className="c-found-head">
              <Icon name="bookmark_added" />
              <span>Tautan lokasi siap dibagikan</span>
            </div>
            <a className="c-map-link" href={mapsUrl} target="_blank" rel="noreferrer">
              <Icon name="map" />
              <span>maps.google.com/?q={coordinates?.latitude},{coordinates?.longitude}</span>
              <Icon name="open_in_new" />
            </a>
            <button type="button" className="c-wide-button soft" onClick={openWhatsAppLocation}>
              <Icon name="refresh" />
              Bagikan Ulang Lokasi via WhatsApp
            </button>
          </>
        )
      case 'failed':
        return (
          <>
            <div className="c-error-box">
              <Icon name="location_off" />
              <span>Lokasi belum berhasil didapatkan. Aktifkan izin lokasi, lalu coba lagi.</span>
            </div>
            <button type="button" className="c-wide-button" onClick={detectLocation}>
              <Icon name="refresh" />
              Coba Lagi
            </button>
          </>
        )
    }
  }

  return (
    <form className="c-shell c-checkout-shell" onSubmit={handleSubmit}>
      <header className="c-appbar">
        <button type="button" className="c-icon-button" aria-label="Kembali" onClick={() => navigate(-1)}>
          <Icon name="arrow_back" />
        </button>
        <h1 className="c-appbar-title">Checkout</h1>
        <button
          type="button"
          className="c-icon-button accent"
          aria-label="Pesanan saya"
          onClick={() => navigate('/riwayat')}
        >
          <Icon name="receipt_long" />
        </button>
      </header>

      <div className="c-body c-checkout-body">
        <SetupNotice />

        <div className="c-greeting">
          <div className="c-greeting-main">
            <span className="c-greeting-chip">☕&nbsp; Lapak Jajanan • Table &amp; Delivery</span>
            <p className="c-greeting-title">Selesaikan Pesanan</p>
          </div>
          <span className="c-eta-pill">
            <Icon name="timer" />
            Est. 15-20 mnt
          </span>
        </div>

        <div className="c-spacer-12" />

        <div className="c-checkout-grid">
          <div className="c-checkout-main">
        <SectionCard title="Data Penerima" icon="person_pin_circle">
          <label className="c-field-label c-field-label-spaced" htmlFor="cust-name">
            Nama Lengkap
          </label>
          <div className="c-field-wrap">
            <Icon name="badge" />
            <input
              id="cust-name"
              className="c-field"
              required
              value={customerName}
              onChange={(event) => setCustomerName(event.target.value)}
              placeholder="Nama penerima"
              autoComplete="name"
            />
            <span className="c-field-suffix">
              <Icon name="check_circle" />
            </span>
          </div>

          <label className="c-field-label c-field-label-spaced" htmlFor="cust-wa">
            Nomor WhatsApp Aktif
          </label>
          <div className="c-field-wrap">
            <Icon name="chat_bubble" />
            <input
              id="cust-wa"
              className="c-field"
              type="tel"
              required
              aria-describedby="cust-wa-hint"
              value={whatsapp}
              onChange={(event) => setWhatsapp(event.target.value)}
              placeholder="081234567890"
              inputMode="tel"
              autoComplete="tel"
            />
            <span className="c-field-suffix">
              {phoneDigits(whatsapp).length >= 9 &&
                phoneDigits(whatsapp).length <= 15 && (
                  <Icon name="check_circle" />
                )}
            </span>
          </div>
          <p id="cust-wa-hint" className="c-field-hint">
            Gunakan nomor aktif, misalnya 081234567890 atau +6281234567890.
          </p>

          <p className="c-note-row">
            <Icon name="notifications_active" />
            <span>Struk dan update pesanan dikirim via WhatsApp</span>
          </p>
        </SectionCard>

        <div className="c-spacer-12" />

        <SectionCard
          title="Metode Pemenuhan"
          icon="moped"
          trailing={<span className="c-card-trailing">Area Aktif</span>}
        >
          <div className="c-seg">
            <button
              type="button"
              aria-pressed={orderType === 'DELIVERY'}
              className={`c-seg-button${orderType === 'DELIVERY' ? ' active' : ''}`}
              onClick={() => {
                setOrderType('DELIVERY')
                setError('')
              }}
            >
              <Icon name="two_wheeler" />
              Delivery (Antar)
            </button>
            <button
              type="button"
              aria-pressed={orderType === 'PICKUP'}
              className={`c-seg-button${orderType === 'PICKUP' ? ' active' : ''}`}
              onClick={() => {
                setOrderType('PICKUP')
                setError('')
              }}
            >
              <Icon name="storefront" />
              Pickup (Ambil Sendiri)
            </button>
          </div>

          {orderType === 'DELIVERY' ? (
            <div className="c-panel">
              <p className="c-field-hint c-delivery-help">
                Isi alamat lengkap dan patokan terdekat pada kolom terpisah agar
                kurir mudah menemukan lokasi Anda.
              </p>

              <label className="c-field-label c-field-label-spaced" htmlFor="delivery-address">
                Alamat lengkap (wajib)
              </label>
              <div className="c-field-wrap">
                <Icon name="location_on" />
                <input
                  id="delivery-address"
                  className="c-field"
                  required
                  aria-describedby="delivery-address-hint"
                  autoComplete="street-address"
                  value={deliveryAddress}
                  onChange={(event) => setDeliveryAddress(event.target.value)}
                  placeholder="Nama jalan, nomor rumah, RT/RW"
                />
              </div>
              <p
                id="delivery-address-hint"
                className="c-field-hint c-delivery-help"
              >
                Contoh: Jl. Merdeka No. 10, RT 02/RW 05.
              </p>

              <label
                className="c-field-label c-field-label-spaced"
                htmlFor="delivery-landmark"
              >
                Patokan terdekat untuk kurir (wajib)
              </label>
              <div className="c-field-wrap">
                <Icon name="location_on" />
                <input
                  id="delivery-landmark"
                  className="c-field"
                  required
                  aria-describedby="delivery-landmark-hint"
                  value={deliveryLandmark}
                  onChange={(event) => setDeliveryLandmark(event.target.value)}
                  placeholder="Contoh: seberang masjid, pagar hijau"
                />
              </div>
              <p
                id="delivery-landmark-hint"
                className="c-field-hint c-delivery-help"
              >
                Isi ciri atau tempat yang mudah dikenali dekat alamat Anda.
              </p>

              <label className="c-field-label c-field-label-spaced" htmlFor="shipping-rate">
                Ongkir Berdasarkan Jarak (per km)
              </label>
              {deliverySettingsLoading ? (
                <p className="c-field-hint">Memuat pengaturan ongkir...</p>
              ) : deliverySettingsError ? (
                <div className="c-error-box" role="alert">
                  <Icon name="error_outline" />
                  <span>Pengaturan ongkir gagal dimuat: {deliverySettingsError}</span>
                </div>
              ) : !deliverySettings ? (
                <div className="c-info-box" role="status">
                  <Icon name="info" />
                  <span>Belum ada pengaturan ongkir yang diatur admin.</span>
                </div>
              ) : (
                <>
                  <p className="c-field-hint c-delivery-help">
                    Ongkir dihitung otomatis dari jarak gerai ke titik pengantaran Anda.
                  </p>
                  <div className="c-delivery-location">
                    <strong>Titik lokasi pengantaran</strong>
                    <span>Klik peta atau geser pin untuk memilih titik lokasi pengantaran.</span>
                    {locationBody()}
                    {pickupLocation?.latitude != null && pickupLocation?.longitude != null && (
                      <p className="c-helper" style={{ marginBottom: 8 }}>
                        <Icon name="storefront" />
                        Posisi gerai <strong>{pickupLocation.name}</strong> ditampilkan pada peta (pin cokelat). Pilih titik antar Anda di sekitar gerai.
                      </p>
                    )}
                    <div className="c-checkout-map-stack">
                      <DeliveryLocationMap
                        value={coordinates}
                        outlet={
                          pickupLocation?.latitude != null && pickupLocation?.longitude != null
                            ? {
                                latitude: pickupLocation.latitude,
                                longitude: pickupLocation.longitude,
                                name: pickupLocation.name,
                              }
                            : null
                        }
                        onChange={(latitude, longitude) => {
                          setCoordinates({ latitude, longitude })
                          setLocationAccuracy(null)
                          setLocationState('found')
                        }}
                        routeCoords={activeRouteCoords}
                        routeSource={activeRouteSource}
                      />
                    </div>
                    {distanceKm != null && (
                      <div className="c-zone-info">
                        <span className="c-zone-label">
                          {activeRouteSource === 'osrm' ? 'Rute jalan' : 'Estimasi garis lurus'}{' '}
                          · <strong>{formatDistanceKm(distanceKm)}</strong>
                        </span>
                        <span className="c-zone-value">
                          Ongkir: {formatRupiah(shippingFee)}
                        </span>
                        {deliveryError && (
                          <span className="c-zone-label c-zone-out" style={{ display: 'block', marginTop: 4 }}>
                            {deliveryError}
                          </span>
                        )}
                      </div>
                    )}
                  </div>
                </>
              )}
            </div>
          ) : (
            <div className="c-panel">
              <div className="c-pickup-head">
                <span className="c-square-icon">
                  <Icon name="storefront" />
                </span>
                <div>
                  <h3>Lapak Jajanan — {pickupLocation?.name ?? locationLabel}</h3>
                  <p>Estimasi siap ~15–20 menit</p>
                </div>
              </div>
              {pickupLocationError && (
                <div className="c-error-box" role="alert">
                  <Icon name="error_outline" />
                  <span>Informasi gerai gagal dimuat: {pickupLocationError}</span>
                </div>
              )}
              <div className="c-detail-box">
                <p className="c-detail-line">
                  <Icon name="location_on" />
                  <span>
                    {pickupLocation?.address ??
                      'Alamat gerai belum tersedia. Buka tautan dari QR gerai.'}
                  </span>
                </p>
                <p className="c-detail-line">
                  <Icon name="schedule" />
                  <span>
                    Jam Operasional&nbsp;
                    {pickupLocation
                      ? `${pickupLocation.open_time.slice(0, 5)}–${pickupLocation.close_time.slice(0, 5)}`
                      : 'mengikuti gerai'}
                  </span>
                </p>
              </div>
              <p className="c-pickup-note">
                Tunjukkan nomor pesanan {ticketCode || 'TKT-...'} kepada kasir saat mengambil
                pesanan.
              </p>
            </div>
          )}
        </SectionCard>

        <div className="c-spacer-12" />

        <SectionCard title="Metode Pembayaran" icon="payments">
          <button
            type="button"
            className={`c-pay-option${paymentMethod === 'QRIS' ? ' active' : ''}`}
            onClick={() => setPaymentMethod('QRIS')}
          >
            <span className="c-pay-radio" />
            <span className="c-pay-copy">
              {paymentGatewayEnabled === false ? (
                <>
                  <strong>QRIS Statis (Verifikasi Manual)</strong>
                  <span>Scan QR statis, transfer, lalu unggah bukti transfer</span>
                </>
              ) : (
                <>
                  <strong>QRIS Instant</strong>
                  <span>Bayar dengan aplikasi bank/e-wallet, lunas terverifikasi otomatis</span>
                </>
              )}
            </span>
            <Icon name="qr_code_2" />
          </button>

          {paymentMethod === 'QRIS' && (
            <div className="c-qr-box">
              <span className="c-qr-frame c-qr-frame-placeholder">
                <Icon name="qr_code_2" />
              </span>
              <div className="c-qr-copy">
                {paymentGatewayEnabled === false ? (
                  <>
                    <span className="c-qr-badge c-qr-badge-static">QRIS Statis</span>
                    <h4>Pembayaran QRIS Manual</h4>
                    <p>Nominal pembayaran {formatRupiah(total)}</p>
                    <small>
                      Scan kode QR statis di halaman pembayaran, transfer melalui aplikasi bank/e-wallet, lalu unggah bukti transfer. Pesanan akan diproses setelah kasir memverifikasi bukti Anda.
                    </small>
                  </>
                ) : (
                  <>
                    <span className="c-qr-badge">Midtrans Sandbox</span>
                    <h4>QRIS dibuat setelah pesanan</h4>
                    <p>Nominal pembayaran {formatRupiah(total)}</p>
                    <small>
                      Kode QR tampil di halaman pembayaran dan berlaku 15 menit.
                    </small>
                  </>
                )}
              </div>
            </div>
          )}

          <button
            type="button"
            className={`c-pay-option${paymentMethod === 'CASH' ? ' active' : ''}`}
            onClick={() => setPaymentMethod('CASH')}
          >
            <span className="c-pay-radio" />
            <span className="c-pay-copy">
              <strong>Cash (Tunai di Tempat)</strong>
              <span>
                {orderType === 'DELIVERY'
                  ? 'Bayar saat pesanan sampai'
                  : 'Bayar saat mengambil pesanan di gerai'}
              </span>
            </span>
            <Icon name="payments" />
          </button>
        </SectionCard>

          </div>

          <aside className="c-checkout-side">
        <SectionCard title="Rincian Pembayaran" icon="receipt_long">
          <div className="c-item-list">
            {items.length === 0 ? (
              <div className="c-item-row">
                <span>Keranjang masih kosong</span>
              </div>
            ) : (
              items.map((item) => (
                <div className="c-item-row" key={item.key}>
                  <span>
                    {item.quantity}x {item.name}
                    {item.quantity > 1 && (
                      <small> · {formatRupiah(item.unitPrice)}/item</small>
                    )}
                  </span>
                  <strong>{formatRupiah(item.unitPrice * item.quantity)}</strong>
                </div>
              ))
            )}
          </div>

          <div className="c-price-row">
            <span>Subtotal Menu ({items.length} item)</span>
            <strong>{formatRupiah(subtotal)}</strong>
          </div>
          <div className="c-price-row">
            <span>
              {orderType === 'DELIVERY'
                ? `Ongkos Kirim${distanceKm != null ? ` · ${formatDistanceKm(distanceKm)}` : ''}`
                : 'Ongkos Kirim Pickup'}
            </span>
            <strong className={orderType === 'PICKUP' ? 'free' : ''}>
              {orderType === 'PICKUP'
                ? 'Gratis (Rp0)'
                : deliverySettingsLoading
                  ? 'Memuat tarif...'
                  : formatRupiah(shippingFee)}
            </strong>
          </div>
          <div className="c-total-box">
            <div>
              <h4>Total Pembayaran</h4>
              <p>
                {orderType === 'DELIVERY'
                  ? 'Termasuk ongkir'
                  : 'Bebas biaya pickup'}
              </p>
            </div>
            <span>{formatRupiah(total)}</span>
          </div>
        </SectionCard>

            <div className="c-side-confirm">
              {error && (
                <p className="c-form-error" role="alert">
                  {error}
                </p>
              )}
              <p className="c-secure-row">
                <Icon name="lock" />
                <span>Data pesanan dikirim ke gerai untuk dikonfirmasi.</span>
              </p>
              <button type="submit" className="c-pay-button" disabled={submitting}>
                <Icon name={paymentMethod === 'QRIS' ? 'qr_code_scanner' : 'payments'} />
                <span className="c-pay-label">
                  {submitting
                    ? 'Memproses...'
                    : paymentMethod === 'QRIS'
                      ? 'Buat Pesanan & Tampilkan QR'
                      : 'Konfirmasi Pesanan Tunai'}
                </span>
                <span className="c-pay-total">{formatRupiah(total)}</span>
                <Icon name="arrow_forward" />
              </button>
            </div>

            <p className="c-fresh-note">
              <Icon name="coffee" />
              <span>Pesanan diramu segar setelah dikonfirmasi.</span>
            </p>
          </aside>
        </div>
      </div>

      <div className="c-bottombar">
        <div className="c-bottombar-inner">
          {error && (
            <p className="c-form-error" role="alert">
              {error}
            </p>
          )}
          <p className="c-secure-row">
            <Icon name="lock" />
            <span>Data pesanan dikirim ke gerai untuk dikonfirmasi.</span>
          </p>
          <button type="submit" className="c-pay-button" disabled={submitting}>
            <Icon name={paymentMethod === 'QRIS' ? 'qr_code_scanner' : 'payments'} />
            <span className="c-pay-label">
              {submitting
                ? 'Memproses...'
                : paymentMethod === 'QRIS'
                  ? 'Buat Pesanan & Tampilkan QR'
                  : 'Konfirmasi Pesanan Tunai'}
            </span>
            <span className="c-pay-total">{formatRupiah(total)}</span>
            <Icon name="arrow_forward" />
          </button>
        </div>
      </div>

      {toast}

      {closedStoreModal && (
        <div className="c-closed-store-overlay" role="dialog" aria-modal="true" aria-label="Gerai tutup">
          <div className="c-closed-store-card">
            <div className="c-circle-icon lg" style={{ background: '#fff3e0' }}>
              <Icon name="store" />
            </div>
            <h3 className="c-closed-store-title">Gerai Sedang Tutup</h3>
            <p className="c-closed-store-apology">{closedStoreApology}</p>
            <div className="c-closed-store-actions">
              <button
                type="button"
                className="c-closed-store-button c-closed-store-button-soft"
                onClick={() => {
                  setClosedStoreModal(false)
                }}
              >
                Batal Pesanan
              </button>
              <button
                type="button"
                className="c-closed-store-button c-closed-store-button-primary"
                onClick={() => {
                  setClosedStoreModal(false)
                  proceedDespiteClosedStoreRef.current = true
                  void submitOrder()
                }}
              >
                Pesan &amp; Bayar Nanti
              </button>
            </div>
          </div>
        </div>
      )}
    </form>
  )
}
