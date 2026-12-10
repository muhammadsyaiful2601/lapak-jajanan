import { useEffect, useMemo, useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon, SectionCard } from '../components/customer-ui'
import { useToast } from '../components/useToast'
import { SetupNotice } from '../components/SetupNotice'
import { useCart } from '../context/useCart'
import { getLocationLabel, getLocationSelector } from '../lib/location'
import { calculatePb1 } from '../lib/pricing'
import { formatRupiah, supabase } from '../lib/supabase'
import { generateTicketCode, isTicketCodeConflict } from '../lib/ticketCode'
import type { Location, ShippingRate } from '../types'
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

/** Preview QR 17×17 identik dengan `_QrPreviewPainter` di mobile. */
function QrPreview() {
  const cells = 17
  const finder = (row: number, col: number, top: number, left: number) => {
    const r = row - top
    const c = col - left
    if (r < 0 || c < 0 || r >= 7 || c >= 7) return false
    return r === 0 || r === 6 || c === 0 || c === 6 || (r >= 2 && r <= 4 && c >= 2 && c <= 4)
  }

  const rects: Array<{ x: number; y: number }> = []
  for (let row = 0; row < cells; row++) {
    for (let col = 0; col < cells; col++) {
      const inFinder =
        finder(row, col, 0, 0) || finder(row, col, 0, cells - 7) || finder(row, col, cells - 7, 0)
      const dark = inFinder || ((row * 7 + col * 11 + row * col) % 5 < 2)
      if (dark) rects.push({ x: col, y: row })
    }
  }

  return (
    <svg viewBox={`0 0 ${cells} ${cells}`} role="img" aria-label="Pratinjau QRIS">
      {rects.map((rect) => (
        <rect key={`${rect.x}-${rect.y}`} x={rect.x} y={rect.y} width={1} height={1} fill="#1c1c19" />
      ))}
    </svg>
  )
}

export function CheckoutPage() {
  const { items, subtotal, clear } = useCart()
  const navigate = useNavigate()
  const { node: toast } = useToast()

  const [rates, setRates] = useState<ShippingRate[]>([])
  const [selectedRateId, setSelectedRateId] = useState('')
  const [ratesLoading, setRatesLoading] = useState(Boolean(supabase))
  const [ratesError, setRatesError] = useState('')
  const [locationId] = useState(getLocationSelector)
  const [pickupLocation, setPickupLocation] = useState<
    Pick<Location, 'name' | 'address' | 'open_time' | 'close_time'> | null
  >(null)
  const [pickupLocationError, setPickupLocationError] = useState('')
  const [orderType, setOrderType] = useState<OrderType>('DELIVERY')
  const [paymentMethod, setPaymentMethod] = useState<PaymentMethod>('CASH')
  const [customerName, setCustomerName] = useState(() => readSavedContact().name ?? '')
  const [whatsapp, setWhatsapp] = useState(() => readSavedContact().whatsapp ?? '')
  const [deliveryAddress, setDeliveryAddress] = useState('')
  const [locationState, setLocationState] = useState<LocationState>('initial')
  const [coordinates, setCoordinates] = useState<{
    latitude: number
    longitude: number
  } | null>(null)
  const [locationAccuracy, setLocationAccuracy] = useState<number | null>(null)
  const [error, setError] = useState('')
  const [submitting, setSubmitting] = useState(false)

  // Kode tiket dibuat otomatis (TKT-101, TKT-102, ...) saat halaman dibuka.
  const [ticketCode, setTicketCode] = useState('')

  useEffect(() => {
    let cancelled = false
    void generateTicketCode(supabase).then((code) => {
      if (!cancelled) setTicketCode(code)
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
        const { data, error: queryError } = await supabase
          .from('shipping_rates')
          .select('id, zone_name, fee, is_active')
          .eq('is_active', true)
          .order('fee')
        if (queryError) throw queryError
        if (!active) return
        const loadedRates = (data ?? []) as ShippingRate[]
        setRates(loadedRates)
        setSelectedRateId(loadedRates[0]?.id ?? '')
      } catch (caught) {
        if (active) {
          setRatesError(
            caught instanceof Error
              ? caught.message
              : 'Tarif pengantaran gagal dimuat.',
          )
        }
      } finally {
        if (active) setRatesLoading(false)
      }
    })()

    return () => {
      active = false
    }
  }, [])

  useEffect(() => {
    if (!supabase || !locationId) return
    let active = true
    void (async () => {
      try {
        const { data, error: queryError } = await supabase
          .from('locations')
          .select('name, address, open_time, close_time')
          .eq('id', locationId)
          .maybeSingle()
        if (queryError) throw queryError
        if (active) {
          setPickupLocation(data as Pick<
            Location,
            'name' | 'address' | 'open_time' | 'close_time'
          > | null)
        }
      } catch (caught) {
        if (active) {
          setPickupLocationError(
            caught instanceof Error
              ? caught.message
              : 'Informasi lokasi gerai gagal dimuat.',
          )
        }
      }
    })()
    return () => {
      active = false
    }
  }, [locationId])

  const selectedRate = rates.find((rate) => rate.id === selectedRateId) ?? null
  const shippingFee = orderType === 'DELIVERY' ? Number(selectedRate?.fee ?? 0) : 0
  const pb1 = calculatePb1(subtotal)
  const total = subtotal + pb1 + shippingFee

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

  async function handleSubmit(event: FormEvent) {
    event.preventDefault()
    setError('')

    if (!supabase) {
      setError('Supabase belum dikonfigurasi. Isi file .env terlebih dahulu.')
      return
    }
    if (items.length === 0) {
      setError('Keranjang masih kosong.')
      return
    }
    if (!locationId) {
      setError('Gerai belum dipilih. Buka checkout melalui tautan QR gerai.')
      return
    }
    if (!customerName.trim()) {
      setError('Nama penerima wajib diisi.')
      return
    }
    const digits = phoneDigits(whatsapp)
    if (digits.length < 9 || digits.length > 15) {
      setError('Masukkan nomor WhatsApp yang valid (9–15 digit).')
      return
    }
    if (orderType === 'DELIVERY' && !deliveryAddress.trim()) {
      setError('Alamat atau patokan pengantaran wajib diisi.')
      return
    }
    if (orderType === 'DELIVERY' && ratesLoading) {
      setError('Tunggu sampai tarif pengantaran selesai dimuat.')
      return
    }
    if (orderType === 'DELIVERY' && !selectedRate) {
      setError(
        ratesError
          ? `Tarif pengantaran tidak tersedia: ${ratesError}`
          : 'Belum ada zona pengantaran aktif. Silakan hubungi gerai.',
      )
      return
    }

    setSubmitting(true)
    try {
      let activeTicket = ticketCode || (await generateTicketCode(supabase))
      const selectedLocationId =
        locationId && /^[0-9a-f-]{36}$/i.test(locationId) ? locationId : null
      let order: { ticket_code: string } | null = null

      for (let attempt = 0; attempt < 3; attempt++) {
        const { data, error: orderError } = await supabase
          .from('orders')
          .insert({
            ticket_code: activeTicket,
            location_id: selectedLocationId,
            order_source: 'WEB_QR',
            order_type: orderType,
            customer_name: customerName.trim(),
            customer_whatsapp: whatsapp.trim(),
            delivery_address: orderType === 'DELIVERY' ? deliveryAddress.trim() : null,
            delivery_lat: orderType === 'DELIVERY' ? coordinates?.latitude ?? null : null,
            delivery_lng: orderType === 'DELIVERY' ? coordinates?.longitude ?? null : null,
            shipping_fee: shippingFee,
            payment_method: paymentMethod,
            payment_status: 'PENDING',
            order_status: 'MENUNGGU_KONFIRMASI',
            subtotal_amount: subtotal,
            total_amount: total,
            order_items: items.map((item) => ({
              menu_id: item.menuId,
              menu_name: item.name,
              selected_toppings: item.toppingNames,
              quantity: item.quantity,
              unit_price: item.unitPrice,
              subtotal: item.unitPrice * item.quantity,
              item_note: item.note || null,
            })),
          })
          .select('id, ticket_code')
          .single()

        if (!orderError && data) {
          order = data
          break
        }
        if (isTicketCodeConflict(orderError) && attempt < 2) {
          activeTicket = await generateTicketCode(supabase)
          setTicketCode(activeTicket)
          continue
        }
        throw orderError ?? new Error('Gagal membuat pesanan')
      }

      if (!order) throw new Error('Gagal membuat pesanan')
      localStorage.setItem(
        CONTACT_KEY,
        JSON.stringify({ name: customerName.trim(), whatsapp: whatsapp.trim() }),
      )
      clear()
      navigate(`/track/${order.ticket_code}`)
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : 'Terjadi kesalahan saat checkout')
    } finally {
      setSubmitting(false)
    }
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
                <p>Bagikan titik lokasi Anda agar pesanan dapat diantar oleh kurir kami.</p>
              </div>
            </div>
            <div className="c-info-box">
              <Icon name="info" />
              <span>Website akan meminta izin akses lokasi dari browser Anda.</span>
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
                GPS ±{Math.round(locationAccuracy ?? 0)} m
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
                <span>Lokasi GPS akan disimpan bersama pesanan.</span>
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
    <form className="c-shell" onSubmit={handleSubmit}>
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

      <div className="c-body">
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

        <SectionCard title="Data Penerima" icon="person_pin_circle">
          <label className="c-field-label" style={{ marginTop: 12 }} htmlFor="cust-name">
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

          <label className="c-field-label" style={{ marginTop: 12 }} htmlFor="cust-wa">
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
              <label className="c-field-label" htmlFor="delivery-address">
                Alamat / Patokan Pengantaran
              </label>
              <div className="c-field-wrap">
                <Icon name="location_on" />
                <input
                  id="delivery-address"
                  className="c-field"
                  required
                  autoComplete="street-address"
                  value={deliveryAddress}
                  onChange={(event) => setDeliveryAddress(event.target.value)}
                  placeholder="Nama jalan, nomor rumah, patokan"
                />
              </div>

              <label className="c-field-label c-field-label-spaced" htmlFor="shipping-rate">
                Zona Ongkos Kirim
              </label>
              {ratesLoading ? (
                <p className="c-field-hint">Memuat tarif pengantaran...</p>
              ) : ratesError ? (
                <div className="c-error-box" role="alert">
                  <Icon name="error_outline" />
                  <span>Tarif pengantaran gagal dimuat: {ratesError}</span>
                </div>
              ) : rates.length === 0 ? (
                <div className="c-info-box" role="status">
                  <Icon name="info" />
                  <span>Belum ada zona pengantaran aktif.</span>
                </div>
              ) : (
                <select
                  id="shipping-rate"
                  className="c-field c-field-select"
                  value={selectedRateId}
                  onChange={(event) => setSelectedRateId(event.target.value)}
                >
                  {rates.map((rate) => (
                    <option key={rate.id} value={rate.id}>
                      {rate.zone_name} — {formatRupiah(Number(rate.fee))}
                    </option>
                  ))}
                </select>
              )}
              <div className="c-delivery-location">
                <strong>Titik lokasi (opsional)</strong>
                <span>
                  Gunakan GPS agar kurir lebih mudah menemukan alamat. Jika tidak
                  tersedia, alamat dan patokan tetap wajib diisi.
                </span>
                {locationBody()}
              </div>
            </div>
          ) : (
            <div className="c-panel">
              <div className="c-pickup-head">
                <span className="c-square-icon">
                  <Icon name="storefront" />
                </span>
                <div>
                  <h3>Lapak Jajanan — {pickupLocation?.name ?? getLocationLabel()}</h3>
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
              <strong>QRIS Instant</strong>
              <span>Metode pembayaran ditandai menunggu sampai gateway QRIS tersedia</span>
            </span>
            <Icon name="qr_code_2" />
          </button>

          {paymentMethod === 'QRIS' && (
            <div className="c-qr-box">
              <span className="c-qr-frame">
                <QrPreview />
              </span>
              <div className="c-qr-copy">
                <span className="c-qr-badge">Belum aktif</span>
                <h4>Pratinjau QRIS</h4>
                <p>Nominal pembayaran {formatRupiah(total)}</p>
                <small>Pesanan disimpan sebagai menunggu pembayaran.</small>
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

        <div className="c-spacer-12" />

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
                ? `Ongkos Kirim${selectedRate ? ` · ${selectedRate.zone_name}` : ''}`
                : 'Ongkos Kirim Pickup'}
            </span>
            <strong className={orderType === 'PICKUP' ? 'free' : ''}>
              {orderType === 'PICKUP'
                ? 'Gratis (Rp0)'
                : ratesLoading
                  ? 'Memuat tarif...'
                  : selectedRate
                    ? formatRupiah(shippingFee)
                    : 'Tidak tersedia'}
            </strong>
          </div>
          <div className="c-price-row">
            <span>PB1 Resto (10%)</span>
            <strong>{formatRupiah(pb1)}</strong>
          </div>

          <div className="c-total-box">
            <div>
              <h4>Total Pembayaran</h4>
              <p>
                {orderType === 'DELIVERY'
                  ? 'Termasuk pajak & ongkir'
                  : 'Termasuk pajak • Bebas biaya pickup'}
              </p>
            </div>
            <span>{formatRupiah(total)}</span>
          </div>
        </SectionCard>

        <p className="c-fresh-note">
          <Icon name="coffee" />
          <span>Pesanan diramu segar setelah dikonfirmasi.</span>
        </p>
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
                  ? 'Buat Pesanan · QRIS'
                  : 'Konfirmasi Pesanan Tunai'}
            </span>
            <span className="c-pay-total">{formatRupiah(total)}</span>
            <Icon name="arrow_forward" />
          </button>
        </div>
      </div>

      {toast}
    </form>
  )
}
