import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon, SectionCard } from '../components/customer-ui'
import { SetupNotice } from '../components/SetupNotice'
import { useToast } from '../components/useToast'
import { useCheckout } from '../hooks/useCheckout'
import { useDeliveryLocation } from '../hooks/useDeliveryLocation'
import {
  isValidWhatsAppDigits,
  validateCheckoutInput,
} from '../lib/checkout-validation'
import { getLocationLabel } from '../lib/location'
import {
  calculateGrandTotal,
  calculateItemSubtotal,
  calculatePb1,
  formatRupiah,
} from '../lib/pricing'
import { isSupabaseConfigured } from '../lib/supabase'
import type { OrderType, PaymentMethod } from '../types'
import '../customer.css'

function createTicketCode() {
  return `TKT-${crypto.randomUUID().replaceAll('-', '').slice(0, 12).toUpperCase()}`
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
  const navigate = useNavigate()
  const { node: toast } = useToast()
  const {
    items,
    subtotal,
    hasUnavailableItems,
    rates,
    selectedRateId,
    setSelectedRateId,
    ratesLoading,
    ratesError,
    locationSelector,
    storeLocation,
    storeLocationError,
    submitting,
    placeOrder,
  } = useCheckout()

  const gps = useDeliveryLocation()

  const [orderType, setOrderType] = useState<OrderType>('DELIVERY')
  const [paymentMethod, setPaymentMethod] = useState<PaymentMethod>('CASH')
  const [customerName, setCustomerName] = useState('')
  const [whatsapp, setWhatsapp] = useState('')
  const [deliveryAddress, setDeliveryAddress] = useState('')
  const [deliveryDetail, setDeliveryDetail] = useState('')
  const [error, setError] = useState('')
  const [ticketCode] = useState(createTicketCode)

  const selectedRate = rates.find((rate) => rate.id === selectedRateId) ?? null
  const shippingFee = orderType === 'DELIVERY' ? Number(selectedRate?.fee ?? 0) : 0
  const pb1 = calculatePb1(subtotal)
  const total = calculateGrandTotal(subtotal, shippingFee)

  async function handleSubmit(event: FormEvent) {
    event.preventDefault()
    if (submitting) return
    setError('')

    const validationError = validateCheckoutInput({
      isSupabaseConfigured,
      itemCount: items.length,
      hasUnavailableItems,
      locationSelector,
      storeLocation,
      storeLocationError,
      customerName,
      customerWhatsapp: whatsapp,
      orderType,
      deliveryAddress,
      ratesLoading,
      ratesError,
      selectedRate,
    })

    if (validationError) {
      setError(validationError)
      return
    }

    try {
      const order = await placeOrder({
        ticketCode,
        orderType,
        paymentMethod,
        customerName: customerName.trim(),
        customerWhatsapp: whatsapp.trim(),
        deliveryAddress: orderType === 'DELIVERY' ? deliveryAddress.trim() : null,
        deliveryDetail: orderType === 'DELIVERY' ? deliveryDetail.trim() || null : null,
        deliveryLat: orderType === 'DELIVERY' ? gps.coordinates?.latitude ?? null : null,
        deliveryLng: orderType === 'DELIVERY' ? gps.coordinates?.longitude ?? null : null,
        shippingRateId: orderType === 'DELIVERY' ? selectedRate?.id ?? null : null,
      })
      navigate(`/track/${order.ticket_code}`, {
        state: { customerWhatsapp: whatsapp.trim() },
      })
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : 'Terjadi kesalahan saat checkout')
    }
  }

  function renderLocationBody() {
    if (gps.status === 'idle') {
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
          <button
            type="button"
            className="c-wide-button"
            onClick={() => void gps.detectLocation()}
          >
            <Icon name="my_location" />
            Gunakan Lokasi Saya
          </button>
        </>
      )
    }

    if (gps.status === 'loading') {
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
    }

    if (gps.status === 'success' && gps.coordinates) {
      return (
        <>
          <div className="c-found-head">
            <Icon name="check_circle" />
            <span>Lokasi berhasil ditemukan</span>
            <span className="c-gps">
              GPS ±{Math.round(gps.coordinates.accuracy)} m
            </span>
          </div>
          <div className="c-coord-tile">
            <span className="c-square-icon">
              <Icon name="location_on" />
            </span>
            <div className="c-coord-tile-main">
              <strong>
                Koordinat: {gps.coordinates.latitude.toFixed(6)},{' '}
                {gps.coordinates.longitude.toFixed(6)}
              </strong>
              <span>Lokasi GPS akan disimpan bersama pesanan.</span>
            </div>
            <button
              type="button"
              className="c-text-button"
              onClick={() => void gps.detectLocation()}
            >
              <Icon name="refresh" />
              Perbarui
            </button>
          </div>
          <a
            className="c-map-link"
            href={gps.mapsUrl}
            target="_blank"
            rel="noopener noreferrer"
          >
            <Icon name="map" />
            <span>Buka di Google Maps</span>
            <Icon name="open_in_new" />
          </a>
          <button
            type="button"
            className="c-wide-button wa"
            onClick={gps.openWhatsAppLocation}
          >
            <Icon name="share_location" />
            {gps.sharedToWhatsApp
              ? 'Bagikan Ulang Lokasi via WhatsApp'
              : 'Bagikan Lokasi via WhatsApp'}
          </button>
          <p className="c-center-hint">
            WhatsApp akan terbuka dengan tautan Google Maps untuk Anda bagikan.
          </p>
        </>
      )
    }

    return (
      <>
        <div className="c-error-box" role="alert">
          <Icon name="location_off" />
          <span>
            {gps.errorMessage ??
              'Lokasi belum berhasil didapatkan. Aktifkan izin lokasi, lalu coba lagi.'}
          </span>
        </div>
        {gps.status !== 'unsupported' && (
          <button
            type="button"
            className="c-wide-button"
            onClick={() => void gps.detectLocation()}
          >
            <Icon name="refresh" />
            Coba Lagi
          </button>
        )}
      </>
    )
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

        {hasUnavailableItems && (
          <div className="c-error-box" role="alert" style={{ marginBottom: 12 }}>
            <Icon name="error_outline" />
            <span>Ada item di keranjang yang baru saja habis. Kembali ke keranjang untuk memperbarui pesanan.</span>
          </div>
        )}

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
              {customerName.trim().length > 0 && <Icon name="check_circle" />}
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
              {isValidWhatsAppDigits(whatsapp) && <Icon name="check_circle" />}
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
                Alamat Lengkap Pengantaran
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
                  placeholder="Nama jalan, nomor rumah, RT/RW"
                />
              </div>

              <label className="c-field-label c-field-label-spaced" htmlFor="delivery-detail">
                Detail Alamat / Patokan (opsional)
              </label>
              <div className="c-field-wrap">
                <Icon name="signpost" />
                <input
                  id="delivery-detail"
                  className="c-field"
                  value={deliveryDetail}
                  onChange={(event) => setDeliveryDetail(event.target.value)}
                  placeholder="Contoh: Pagar hitam depan warung"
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
                <strong>Titik lokasi GPS (opsional)</strong>
                <span>
                  Gunakan GPS agar kurir lebih mudah menemukan alamat. Alamat lengkap
                  tetap wajib diisi agar kurir mudah membaca lokasi.
                </span>
                {renderLocationBody()}
              </div>
            </div>
          ) : (
            <div className="c-panel">
              <div className="c-pickup-head">
                <span className="c-square-icon">
                  <Icon name="storefront" />
                </span>
                <div>
                  <h3>Lapak Jajanan — {getLocationLabel(storeLocation?.name)}</h3>
                  <p>Estimasi siap ~15–20 menit</p>
                </div>
              </div>
              {storeLocationError && (
                <div className="c-error-box" role="alert">
                  <Icon name="error_outline" />
                  <span>Informasi gerai gagal dimuat: {storeLocationError}</span>
                </div>
              )}
              <div className="c-detail-box">
                <p className="c-detail-line">
                  <Icon name="location_on" />
                  <span>
                    {storeLocation?.address ??
                      'Alamat gerai belum tersedia. Buka tautan dari QR gerai.'}
                  </span>
                </p>
                <p className="c-detail-line">
                  <Icon name="schedule" />
                  <span>
                    Jam Operasional&nbsp;
                    {storeLocation
                      ? `${storeLocation.open_time.slice(0, 5)}–${storeLocation.close_time.slice(0, 5)}`
                      : 'mengikuti gerai'}
                  </span>
                </p>
              </div>
              <p className="c-pickup-note">
                Tunjukkan nomor pesanan {ticketCode} kepada kasir saat mengambil pesanan.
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
                  <strong>{formatRupiah(calculateItemSubtotal(item.unitPrice, item.quantity))}</strong>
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
          <button
            type="submit"
            className="c-pay-button"
            disabled={submitting || hasUnavailableItems}
          >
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
