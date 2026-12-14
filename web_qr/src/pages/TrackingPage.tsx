import type { FormEvent } from 'react'
import { useLocation, useNavigate, useParams } from 'react-router-dom'
import { Icon, SectionCard } from '../components/customer-ui'
import { SetupNotice } from '../components/SetupNotice'
import { useToast } from '../components/useToast'
import { useOrderTracking } from '../hooks/useOrderTracking'
import { formatRupiah } from '../lib/pricing'
import { isSupabaseConfigured } from '../lib/supabase'
import type { OrderStatus } from '../types'
import '../customer.css'

const STATUS_FLOW: OrderStatus[] = ['MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI']

const STEP_META: Record<
  OrderStatus,
  { title: string; description: string; icon: string }
> = {
  MENUNGGU_KONFIRMASI: {
    title: 'Menunggu Konfirmasi',
    description: 'Pesanan telah diterima kasir Lapak Jajan.',
    icon: 'check',
  },
  DIPROSES: {
    title: 'Diproses di Dapur',
    description: 'Pesanan sedang disiapkan di dapur.',
    icon: 'check',
  },
  DIANTAR: {
    title: 'Diantar Kurir',
    description: 'Kurir sedang mengantarkan pesanan ke alamat Anda.',
    icon: 'two_wheeler',
  },
  SELESAI: {
    title: 'Selesai',
    description: 'Pesanan diserahterimakan kepada pemesan.',
    icon: 'flag',
  },
}

const WA_NUMBER = '+62 813-8899-2345'
const WA_DIGITS = '6281388992345'

function formatTimeLabel(iso: string | null): string {
  if (!iso) return '—'
  return `${new Date(iso).toLocaleTimeString('id-ID', {
    hour: '2-digit',
    minute: '2-digit',
  })} WIB`
}

export function TrackingPage() {
  const { ticketCode = '' } = useParams()
  const location = useLocation()
  const navigate = useNavigate()
  const { show, node: toast } = useToast()

  const navState = location.state as { customerWhatsapp?: string } | null
  const {
    ticketInput,
    setTicketInput,
    whatsappInput,
    setWhatsappInput,
    result,
    loading,
    error,
    hasSearched,
    verifyAndTrack,
    refresh,
  } = useOrderTracking(ticketCode, navState?.customerWhatsapp)

  const order = result?.order ?? null
  const orderItems = result?.items ?? []
  const driver = result?.driver ?? null

  const currentIndex = order ? Math.max(0, STATUS_FLOW.indexOf(order.order_status)) : 0
  const displayTicket = order?.ticket_code ?? (ticketInput || ticketCode || '—')
  const isPaid = order?.payment_status === 'PAID'

  function copyTicket() {
    if (!displayTicket || displayTicket === '—') return
    void navigator.clipboard
      ?.writeText(displayTicket)
      .then(() => show('ID pesanan berhasil disalin.'))
      .catch(() => show('ID pesanan tidak dapat disalin.'))
  }

  function openWhatsApp(phone = WA_DIGITS) {
    const cleanPhone = phone.replace(/\D/g, '')
    window.open(`https://wa.me/${cleanPhone}`, '_blank', 'noopener,noreferrer')
  }

  function handleVerifySubmit(event: FormEvent) {
    event.preventDefault()
    void verifyAndTrack()
  }

  const total = order ? Number(order.total_amount) : 0
  const subtotal = order ? Number(order.subtotal_amount) : 0
  const shipping = order ? Number(order.shipping_fee) : 0
  const pb1 = order ? Number(order.pb1_amount ?? Math.max(0, total - subtotal - shipping)) : 0

  return (
    <div className="c-shell">
      <header className="c-appbar">
        <button type="button" className="c-icon-button" aria-label="Kembali" onClick={() => navigate(-1)}>
          <Icon name="arrow_back" />
        </button>
        <h1 className="c-appbar-title">Konfirmasi &amp; Tracking</h1>
        <button
          type="button"
          className="c-icon-button accent"
          aria-label="Pesanan saya"
          onClick={() => navigate('/riwayat')}
        >
          <Icon name="receipt_long" />
        </button>
      </header>

      <main className="c-body">
        <SetupNotice />

        <SectionCard title="Verifikasi Pesanan" icon="verified_user">
          <form onSubmit={handleVerifySubmit}>
            <label className="c-field-label" style={{ marginTop: 12 }} htmlFor="track-ticket">
              Kode Tiket Pesanan
            </label>
            <div className="c-field-wrap">
              <Icon name="confirmation_number" />
              <input
                id="track-ticket"
                className="c-field"
                required
                value={ticketInput}
                onChange={(event) => setTicketInput(event.target.value)}
                placeholder="Contoh: TKT-1234ABCD"
              />
            </div>

            {isSupabaseConfigured && (
              <>
                <label className="c-field-label" style={{ marginTop: 12 }} htmlFor="track-wa">
                  Nomor WhatsApp Saat Checkout
                </label>
                <div className="c-field-wrap">
                  <Icon name="chat_bubble" />
                  <input
                    id="track-wa"
                    className="c-field"
                    type="tel"
                    required
                    value={whatsappInput}
                    onChange={(event) => setWhatsappInput(event.target.value)}
                    placeholder="081234567890"
                    inputMode="tel"
                  />
                </div>
              </>
            )}

            <div className="c-spacer-12" />
            <button type="submit" className="c-wide-button" disabled={loading}>
              <Icon name="search" />
              {loading ? 'Memeriksa Pesanan...' : 'Cek Status Pesanan'}
            </button>
          </form>
        </SectionCard>

        {loading && (
          <div className="c-track-card" style={{ marginTop: 12 }}>
            <div className="c-spin" />
            <p style={{ textAlign: 'center', marginTop: 8 }}>Memuat status pesanan...</p>
          </div>
        )}

        {!loading && error && (
          <div className="c-error-box" role="alert" style={{ marginTop: 12 }}>
            <Icon name="error_outline" />
            <span>{error}</span>
          </div>
        )}

        {!loading && !error && hasSearched && !order && (
          <div className="c-empty" style={{ marginTop: 12 }}>
            <Icon name="receipt_long" />
            <strong>Pesanan tidak ditemukan</strong>
            <p>Pastikan kode tiket dan nomor WhatsApp sesuai dengan data saat checkout.</p>
          </div>
        )}

        {!loading && order && (
          <>
            <div className="c-spacer-12" />

            <div className="c-banner-success">
              <span className="c-circle-icon">
                <Icon name="check" />
              </span>
              <div>
                <strong>
                  {isPaid ? 'Pembayaran Lunas' : 'Menunggu Pembayaran'}
                </strong>
                <span>
                  {isPaid
                    ? `Pembayaran ${order.payment_method} terverifikasi.`
                    : order.payment_method === 'QRIS'
                      ? 'Menunggu konfirmasi pembayaran QRIS.'
                      : 'Bayar tunai saat pesanan diterima.'}
                </span>
              </div>
              <Icon name="verified" />
            </div>

            <section className="c-track-card">
              <div className="c-greeting" style={{ alignItems: 'flex-start' }}>
                <div className="c-greeting-main">
                  <span className="c-id-label">ID PESANAN</span>
                  <div className="c-id-row">
                    <span className="c-id-code">{displayTicket}</span>
                    <button type="button" className="c-copy-button" aria-label="Salin ID Pesanan" onClick={copyTicket}>
                      <Icon name="content_copy" />
                    </button>
                  </div>
                </div>
                <span className="c-badge">
                  <Icon name={order.order_type === 'PICKUP' ? 'storefront' : 'two_wheeler'} />
                  {order.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'}
                </span>
              </div>

              <div className="c-info-tiles">
                <div className="c-info-tile">
                  <small>Pemesan</small>
                  <strong>{order.customer_name}</strong>
                </div>
                <div className="c-info-tile">
                  <small>Waktu</small>
                  <strong>
                    {new Date(order.created_at).toLocaleString('id-ID', {
                      day: 'numeric',
                      month: 'short',
                      hour: '2-digit',
                      minute: '2-digit',
                    })}
                  </strong>
                </div>
              </div>

              {order.delivery_address && (
                <div className="c-eta-box">
                  <Icon name="location_on" />
                  <div>
                    <small>Alamat Pengantaran</small>
                    <strong>{order.delivery_address}</strong>
                  </div>
                </div>
              )}

              <button
                type="button"
                className="c-wide-button soft"
                style={{ marginTop: 12 }}
                onClick={() => void refresh()}
                disabled={loading}
              >
                <Icon name="refresh" />
                Periksa Status Terbaru
              </button>
            </section>

            {driver && (
              <section className="c-wa-card">
                <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                  <Icon name="two_wheeler" />
                </span>
                <div className="c-wa-card-main">
                  <span className="c-wa-tag">KURIR BERTUGAS</span>
                  <h3>{driver.name}</h3>
                  <p>
                    {driver.vehicle_plate
                      ? `Kendaraan: ${driver.vehicle_plate}`
                      : 'Sedang dalam pengantaran'}
                  </p>
                  <button
                    type="button"
                    className="c-wa-button"
                    onClick={() => openWhatsApp(driver.whatsapp_number)}
                  >
                    <Icon name="forum" />
                    Hubungi Kurir via WhatsApp
                  </button>
                </div>
              </section>
            )}

            <section className="c-wa-card">
              <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                <Icon name="chat" />
              </span>
              <div className="c-wa-card-main">
                <span className="c-wa-tag">BANTUAN GERAI</span>
                <h3>Kontak WhatsApp Gerai</h3>
                <p>Hubungi gerai di {WA_NUMBER} jika ada perubahan atau pertanyaan pesanan.</p>
                <button type="button" className="c-wa-button" onClick={() => openWhatsApp()}>
                  <Icon name="forum" />
                  Buka Obrolan WhatsApp Gerai
                </button>
              </div>
            </section>

            <section className="c-track-card">
              <h3>
                <Icon name="timeline" />
                <span>Pelacakan Pesanan</span>
                <span className="c-badge green tiny">Status Terkini</span>
              </h3>

              {STATUS_FLOW.map((status, index) => {
                const state = index < currentIndex ? 'done' : index === currentIndex ? 'active' : 'pending'
                const meta = STEP_META[status]
                const timestampMap: Record<OrderStatus, string | null> = {
                  MENUNGGU_KONFIRMASI: order.created_at,
                  DIPROSES: order.processed_at ?? order.confirmed_at,
                  DIANTAR: order.delivered_at,
                  SELESAI: order.completed_at,
                }
                const description =
                  status === 'DIANTAR' && driver
                    ? `Kurir: ${driver.name}${driver.vehicle_plate ? ` • ${driver.vehicle_plate}` : ''}`
                    : meta.description

                return (
                  <div key={status} className={`c-timeline-step ${state}`}>
                    <div className="c-timeline-rail">
                      <span className={`c-timeline-dot ${state}`}>
                        <Icon name={meta.icon} />
                      </span>
                      {index < STATUS_FLOW.length - 1 && (
                        <span className={`c-timeline-line${index < currentIndex ? ' done' : ''}`} />
                      )}
                    </div>
                    <div className="c-timeline-body">
                      <div className="c-timeline-head">
                        <strong>{meta.title}</strong>
                        <time>{formatTimeLabel(timestampMap[status])}</time>
                      </div>
                      <p>{description}</p>
                    </div>
                  </div>
                )
              })}
            </section>

            <section className="c-track-card">
              <div className="c-menu-head">
                <h3>Rincian Menu</h3>
                <span>{orderItems.length} Produk</span>
              </div>

              {orderItems.map((item, idx) => (
                <div className="c-menu-row" key={`${item.menu_name}-${idx}`}>
                  <span className="c-qty">{item.quantity}x</span>
                  <span className="c-name">{item.menu_name}</span>
                  <span className="c-price">{formatRupiah(Number(item.subtotal))}</span>
                </div>
              ))}

              <div className="c-cost-box">
                <div className="c-cost-row">
                  <span>Subtotal</span>
                  <strong>{formatRupiah(subtotal)}</strong>
                </div>
                <div className="c-cost-row">
                  <span>{order.order_type === 'PICKUP' ? 'Biaya Layanan Pickup' : 'Ongkos Kirim Delivery'}</span>
                  <strong>{shipping === 0 ? 'Gratis' : formatRupiah(shipping)}</strong>
                </div>
                <div className="c-cost-row">
                  <span>PB1 (10%)</span>
                  <strong>{formatRupiah(pb1)}</strong>
                </div>
                <div className="c-cost-row total">
                  <span>Total Pembayaran</span>
                  <strong>{formatRupiah(total)}</strong>
                </div>
                <div className="c-paid-row">
                  <Icon name="verified" />
                  <span>{isPaid ? `Lunas (${order.payment_method})` : 'Belum Dibayar'}</span>
                </div>
              </div>
            </section>
          </>
        )}
      </main>

      <div className="c-track-bottom">
        <button type="button" className="c-primary-button" onClick={() => navigate('/')}>
          <Icon name="restaurant_menu" />
          Pesan Menu Lainnya
        </button>
      </div>

      {toast}
    </div>
  )
}
