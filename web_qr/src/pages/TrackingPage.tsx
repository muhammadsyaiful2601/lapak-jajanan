import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Icon } from '../components/customer-ui'
import { useToast } from '../components/useToast'
import { SetupNotice } from '../components/SetupNotice'
import {
  fetchOrderTracking,
  type TrackingOrder,
  type TrackingOrderItem,
} from '../lib/payments'
import { formatRupiah, supabase } from '../lib/supabase'
import type { OrderStatus } from '../types'
import '../customer.css'

const STATUS_FLOW: OrderStatus[] = ['MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI']

const STEP_META: Record<
  OrderStatus,
  { title: string; description: string; time: string; icon: string }
> = {
  MENUNGGU_KONFIRMASI: {
    title: 'Menunggu Konfirmasi',
    description: 'Pesanan telah diterima kasir Lapak Jajanan.',
    time: '12:35 WIB',
    icon: 'check',
  },
  DIPROSES: {
    title: 'Diproses di Dapur',
    description: 'Pesanan sedang disiapkan di dapur.',
    time: '12:37 WIB',
    icon: 'check',
  },
  DIANTAR: {
    title: 'Diantar Kurir',
    description: 'Pesanan sedang diantar oleh ojek langganan.',
    time: '12:45 WIB',
    icon: 'two_wheeler',
  },
  SELESAI: {
    title: 'Selesai',
    description: 'Pesanan diserahterimakan kepada pemesan.',
    time: 'Estimasi 12:55 WIB',
    icon: 'flag',
  },
  DITOLAK: {
    title: 'Ditolak / Dibatalkan',
    description: 'Pesanan tidak dapat diproses oleh gerai.',
    time: 'Dibatalkan',
    icon: 'cancel',
  },
}

function waDigits(value?: string | null): string {
  return (value ?? '').replace(/\D/g, '')
}

function openWhatsApp(phone?: string, message?: string) {
  const target = waDigits(phone)
  const text = message ? `?text=${encodeURIComponent(message)}` : ''
  window.open(target ? `https://wa.me/${target}${text}` : `https://wa.me/${text}`, '_blank', 'noopener')
}

type RealtimeState = 'connecting' | 'live' | 'offline'

function formatWibTime(value: string | null): string {
  if (!value) return 'Menunggu'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return '-'
  const hhmm = date.toLocaleTimeString('id-ID', {
    hour: '2-digit',
    minute: '2-digit',
  })
  return `${hhmm} WIB`
}

function statusTimestamp(order: TrackingOrder, status: OrderStatus): string {
  switch (status) {
    case 'MENUNGGU_KONFIRMASI':
      return formatWibTime(order.created_at)
    case 'DIPROSES':
      return formatWibTime(order.processed_at ?? order.confirmed_at)
    case 'DIANTAR':
      return order.order_type === 'PICKUP'
        ? 'Siap diambil'
        : formatWibTime(order.delivered_at)
    case 'SELESAI':
      return formatWibTime(order.completed_at)
    case 'DITOLAK':
      return formatWibTime(order.rejected_at)
  }
}

function statusDescription(
  order: TrackingOrder,
  status: OrderStatus,
): string {
  if (status === 'DIANTAR') {
    if (order.order_type === 'PICKUP') {
      return `Siap diambil di ${order.location_name ?? 'gerai Lapak Jajan'}.`
    }
    if (order.ojek) {
      return `Kurir: ${order.ojek.name}${
        order.ojek.vehicle_plate ? ` • ${order.ojek.vehicle_plate}` : ''
      }`
    }
    return 'Pesanan akan diantar kurir setelah selesai disiapkan.'
  }
  if (status === 'DITOLAK') {
    return order.rejection_reason ?? STEP_META.DITOLAK.description
  }
  return STEP_META[status].description
}

export function TrackingPage() {
  const { trackingToken = '' } = useParams()
  const navigate = useNavigate()
  const { show, node: toast } = useToast()

  const canLoadOrder = Boolean(supabase && trackingToken)
  const [order, setOrder] = useState<TrackingOrder | null>(null)
  const [orderItems, setOrderItems] = useState<TrackingOrderItem[]>([])
  const [loading, setLoading] = useState(canLoadOrder)
  const [pageError, setPageError] = useState('')
  const [lastUpdated, setLastUpdated] = useState<Date | null>(null)
  const [realtime, setRealtime] = useState<RealtimeState>('connecting')
  const orderIdRef = useRef<string | null>(null)

  const load = useCallback(
    async (silent = false) => {
      if (!supabase || !trackingToken) {
        setLoading(false)
        setRealtime('offline')
        setPageError(
          supabase
            ? 'Token pelacakan pesanan tidak ditemukan pada tautan.'
            : 'Supabase belum dikonfigurasi. Status pesanan tidak dapat dimuat.',
        )
        return
      }
      if (!silent) setLoading(true)
      try {
        const result = await fetchOrderTracking(trackingToken)
        setOrder(result.order)
        setOrderItems(result.items)
        setPageError('')
        setLastUpdated(new Date())
        orderIdRef.current = result.order.id
      } catch (caught) {
        if (!silent) {
          setPageError(
            caught instanceof Error
              ? caught.message
              : 'Status pesanan gagal dimuat.',
          )
        }
      } finally {
        if (!silent) setLoading(false)
      }
    },
    [trackingToken],
  )

  // Fetch awal saat halaman dibuka.
  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect
    void load()
  }, [load])

  // Supabase Realtime — subscribe ke perubahan baris order setelah order_id diketahui.
  useEffect(() => {
    if (!supabase || !canLoadOrder) return
    const client = supabase

    const suffix =
      typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
        ? crypto.randomUUID()
        : `${Date.now()}-${Math.random().toString(36).slice(2)}`

    const channel = client
      .channel(`tracking-order-${suffix}`)
      .on(
        'postgres_changes',
        {
          event: 'UPDATE',
          schema: 'public',
          table: 'orders',
        },
        (payload) => {
          // Hanya reload bila baris yang berubah adalah pesanan yang sedang dilacak.
          const changed = payload.new as { id?: string }
          if (orderIdRef.current && changed?.id !== orderIdRef.current) return
          void load(true)
        },
      )
      .subscribe((status) => {
        if (status === 'SUBSCRIBED') setRealtime('live')
        else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT')
          setRealtime('offline')
      })

    return () => {
      void client.removeChannel(channel)
    }
  }, [canLoadOrder, load])

  // Polling fallback tiap 8 detik bila realtime offline atau pesanan belum selesai.
  const orderStatus = order?.order_status
  useEffect(() => {
    if (!canLoadOrder || orderStatus === 'SELESAI') return
    const timer = window.setInterval(() => {
      void load(true)
    }, 8000)
    return () => window.clearInterval(timer)
  }, [canLoadOrder, orderStatus, load])

  const currentIndex = order ? Math.max(0, STATUS_FLOW.indexOf(order.order_status as OrderStatus)) : 0
  const displayTicket = order?.ticket_code || '-'
  const isPaid = order?.payment_status === 'PAID'
  const isExpired = order?.payment_status === 'EXPIRED'
  const isFailed =
    order?.payment_status === 'FAILED' || order?.payment_status === 'REFUNDED'
  const isQrisPending =
    order?.payment_method === 'QRIS' && order?.payment_status === 'PENDING'
  const isDelivery = order?.order_type !== 'PICKUP'
  const ojek = order?.ojek ?? null
  // Status DITOLAK dari Edge Function (tidak ada di STATUS_FLOW normal).
  const isRejected = (order?.order_status as string) === 'DITOLAK'

  const total = order ? Number(order.total_amount) : 0
  const subtotal = order ? Number(order.subtotal_amount) : 0
  const shipping = order ? Number(order.shipping_fee) : 0

  const itemsToDisplay = orderItems

  const realtimeLabel =
    realtime === 'live'
      ? 'Realtime'
      : realtime === 'connecting'
        ? 'Menghubungkan...'
        : 'Polling 8 detik'

  function copyTicket() {
    void navigator.clipboard
      ?.writeText(displayTicket)
      .then(() => show('ID pesanan berhasil disalin.'))
      .catch(() => show('ID pesanan tidak dapat disalin.'))
  }

  function stepTime(status: OrderStatus): string {
    if (!order) return '-'
    return statusTimestamp(order, status)
  }

  function stepDescription(status: OrderStatus): string {
    if (!order) return 'Informasi pesanan belum tersedia.'
    return statusDescription(order, status)
  }

  function splitDeliveryAddress(address?: string | null) {
    if (!address) return { alamat: '', patokan: '' }
    const newlineMatch = address.match(/^(.*?)\n\s*Patokan:\s*(.*)$/s)
    if (newlineMatch) {
      return { alamat: newlineMatch[1].trim(), patokan: newlineMatch[2].trim() }
    }
    const idx = address.indexOf('Patokan:')
    if (idx > -1) {
      return {
        alamat: address.slice(0, idx).replace(/,\s*$/, '').trim(),
        patokan: address.slice(idx + 'Patokan:'.length).trim(),
      }
    }
    return { alamat: address.trim(), patokan: '' }
  }

  return (
    <div className="c-shell c-track-shell">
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

        {canLoadOrder && loading && !order && (
          <section className="c-track-card c-pay-loading" role="status">
            <div className="c-spin" />
            <p>Memuat status pesanan...</p>
          </section>
        )}

        {pageError && !order && (
          <section className="c-track-card">
            <div className="c-error-box" role="alert">
              <Icon name="error_outline" />
              <span>{pageError}</span>
            </div>
            <button type="button" className="c-primary-button c-mt-12" onClick={() => void load()}>
              <Icon name="refresh" />
              Coba Lagi
            </button>
            <button
              type="button"
              className="c-wide-button soft c-mt-8"
              onClick={() => navigate('/riwayat')}
            >
              <Icon name="history" />
              Buka Riwayat Pesanan
            </button>
          </section>
        )}

        {order && (
          <>
            {isQrisPending && order && (
              <section className="c-track-card">
                <button
                  type="button"
                  className="c-primary-button"
                  onClick={() =>
                    navigate(
                      `/pay/${order.ticket_code}?token=${encodeURIComponent(trackingToken)}`,
                    )
                  }
                >
                  <Icon name="qr_code_scanner" />
                  Buka Halaman Pembayaran QRIS
                </button>
              </section>
            )}

            <div className="c-track-layout">
              <div className="c-track-col c-track-col-left">
                <div className={`c-banner-success${isExpired || isFailed ? ' danger' : ''}`}>
              <span className="c-circle-icon">
                <Icon name={isExpired || isFailed ? 'error' : 'check'} />
              </span>
              <div>
                <strong>
                  {isPaid
                    ? order?.payment_method === 'CASH'
                      ? 'Pembayaran Tunai Lunas'
                      : 'Pembayaran QRIS Berhasil & Lunas'
                    : isExpired
                      ? 'Pembayaran kedaluwarsa'
                      : isFailed
                        ? 'Pembayaran Tidak Berhasil'
                        : 'Menunggu Pembayaran'}
                </strong>
                <span>
                  {isPaid
                    ? order?.payment_method === 'CASH'
                      ? 'Pembayaran tunai telah dikonfirmasi kasir.'
                      : `via Payment Gateway${
                          order?.gateway_transaction_id
                            ? ` (${order.gateway_transaction_id})`
                            : ''
                        }`
                    : isExpired
                      ? 'Buat pesanan baru untuk mendapatkan QRIS baru.'
                      : isFailed
                        ? 'Silakan hubungi gerai atau ulangi pembayaran.'
                        : order?.payment_method === 'QRIS'
                          ? 'Selesaikan pembayaran QRIS agar pesanan segera diproses.'
                          : 'Bayar tunai saat pesanan diterima atau diambil.'}
                </span>
              </div>
              <Icon name={isExpired || isFailed ? 'report' : 'verified'} />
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
                  <Icon name={order?.order_type === 'PICKUP' ? 'storefront' : 'two_wheeler'} />
                  {order?.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'}
                </span>              </div>

              <div className="c-info-tiles">
                <div className="c-info-tile">
                  <small>Pemesan</small>
                  <strong>{order?.customer_name || 'Rizky Ramadhan'}</strong>
                </div>
                <div className="c-info-tile">
                  <small>Waktu</small>
                  <strong>
                    {order
                      ? new Date(order.created_at).toLocaleString('id-ID', {
                          day: 'numeric',
                          month: 'short',
                          hour: '2-digit',
                          minute: '2-digit',
                        })
                      : 'Hari ini, 12:35 WIB'}
                  </strong>
                </div>
              </div>

              {isDelivery && order?.delivery_address && (
                <p className="c-detail-line" style={{ marginTop: 10 }}>
                  <Icon name="location_on" />
                  <span>{splitDeliveryAddress(order.delivery_address).alamat}</span>
                  {splitDeliveryAddress(order.delivery_address).patokan && (
                    <span
                      style={{
                        display: 'block',
                        marginTop: 3,
                        fontSize: 11,
                        color: 'var(--c-on-surface-variant)',
                      }}
                    >
                      Patokan: {splitDeliveryAddress(order.delivery_address).patokan}
                    </span>
                  )}
                </p>
              )}

              <div className={`c-eta-box${order?.order_status === 'SELESAI' ? ' c-eta-success' : ''}`}>
                <Icon name="schedule" />
                <div>
                  <small>{order?.order_type === 'PICKUP' ? 'Lokasi Pickup' : 'Estimasi Tiba'}</small>
                  <strong>
                    {order?.order_type === 'PICKUP'
                      ? `${order.location_name ?? 'Gerai Lapak Jajanan'} • ~15-20 Menit`
                      : order
                        ? order.order_status.replaceAll('_', ' ')
                        : '~20-25 Menit'}
                  </strong>
                </div>
                <span className="c-dot" />
              </div>
            </section>

            {isRejected ? (
              <section className="c-track-card">
                <div className="c-error-box" role="alert">
                  <Icon name="cancel" />
                  <span>
                    <strong>Pesanan ditolak oleh gerai.</strong>
                    {order.rejection_reason
                      ? ` Alasan: ${order.rejection_reason}`
                      : ' Silakan hubungi gerai atau buat pesanan baru.'}
                  </span>
                </div>
                <button type="button" className="c-primary-button c-mt-12" onClick={() => navigate('/')}>
                  <Icon name="restaurant_menu" />
                  Buat Pesanan Baru
                </button>
              </section>
            ) : (
              <section className="c-track-card">
                <h3>
                  <Icon name="timeline" />
                  <span>Pelacakan Pesanan</span>
                  <span className="c-badge green tiny">{realtimeLabel}</span>
                </h3>

                <p className="c-live-note">
                  <span className={`c-live-dot ${realtime}`} />
                  {realtimeLabel}
                  {lastUpdated
                    ? ` • diperbarui ${lastUpdated.toLocaleTimeString('id-ID', {
                        hour: '2-digit',
                        minute: '2-digit',
                      })}`
                    : ' • menunggu data'}
                </p>

                {STATUS_FLOW.map((status, index) => {
                  const state = index < currentIndex ? 'done' : index === currentIndex ? 'active' : 'pending'
                  const meta = STEP_META[status]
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
                          <time>{stepTime(status)}</time>
                        </div>
                        <p>{stepDescription(status)}</p>
                      </div>
                    </div>
                  )
                })}
              </section>
            )}
              </div>

              <div className="c-track-col c-track-col-right">
                {isDelivery && (
                  <section className="c-ojek-card">
                    <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                      <Icon name="two_wheeler" />
                    </span>
                    <div className="c-ojek-main">
                      <span className="c-ojek-tag">
                        {ojek ? 'OJEK LANGGANAN BERTUGAS' : 'OJEK LANGGANAN'}
                      </span>
                      <h3>{ojek ? ojek.name : 'Menunggu penugasan ojek'}</h3>
                      <p>
                        {ojek
                          ? ojek.vehicle_plate || 'Tanpa plat'
                          : 'Admin akan menugaskan ojek setelah pesanan dikonfirmasi.'}
                      </p>
                    </div>
                  </section>
                )}

                <section className="c-wa-card">
                  <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                    <Icon name="chat" />
                  </span>
                  <div className="c-wa-card-main">
                    <span className="c-wa-tag">SIAP VIA WHATSAPP</span>
                    <h3>Struk Resmi Digital via WhatsApp</h3>
                    <p>
                      Simpan atau kirim rincian pesanan Anda melalui WhatsApp gerai.
                    </p>
                    <button
                      type="button"
                      className="c-wa-button"
                      onClick={() =>
                        openWhatsApp(
                          undefined,
                          `Halo Lapak Jajanan, saya ingin menanyakan pesanan ${displayTicket}.`,
                        )
                      }
                    >
                      <Icon name="forum" />
                      Buka Obrolan WhatsApp Gerai
                    </button>
                  </div>
                </section>

                <section className="c-track-card">
                  <div className="c-menu-head">
                    <h3>Rincian Menu</h3>
                    <span>
                      {itemsToDisplay.length > 0
                        ? `${itemsToDisplay.length} Produk`
                        : 'Belum ada item'}
                    </span>
                  </div>

                  {itemsToDisplay.map((item, index) => (
                    <div className="c-menu-row" key={`${item.menu_name}-${index}`}>
                      <span className="c-qty">{item.quantity}x</span>
                      <span className="c-name">
                        {item.menu_name}
                        {item.selected_toppings.length > 0
                          ? ` (${item.selected_toppings.join(', ')})`
                          : ''}
                        {item.item_note ? ` • ${item.item_note}` : ''}
                      </span>
                      <span className="c-price">{formatRupiah(Number(item.subtotal))}</span>
                    </div>
                  ))}

                  <div className="c-cost-box">
                    <div className="c-cost-row">
                      <span>Subtotal</span>
                      <strong>{formatRupiah(subtotal)}</strong>
                    </div>
                    <div className="c-cost-row">
                      <span>{order?.order_type === 'PICKUP' ? 'Biaya Layanan Pickup' : 'Ongkos Kirim Delivery'}</span>
                      <strong>{shipping === 0 ? 'Gratis' : formatRupiah(shipping)}</strong>
                    </div>
                    <div className="c-cost-row total">
                      <span>Total Pembayaran</span>
                      <strong>{formatRupiah(total)}</strong>
                    </div>
                    <div className="c-paid-row">
                      <Icon name="verified" />
                      <span>
                        {isPaid
                          ? order?.payment_method === 'CASH'
                            ? 'Lunas Tunai'
                            : 'Lunas QRIS'
                          : isExpired
                            ? 'QRIS Kedaluwarsa'
                            : isFailed
                              ? 'Pembayaran Gagal'
                              : 'Belum Dibayar'}
                      </span>
                    </div>
                  </div>
                </section>

                <button
                  type="button"
                  className="c-primary-button c-track-order-btn"
                  onClick={() => navigate('/')}
                >
                  <Icon name="restaurant_menu" />
                  Pesan Menu Lainnya
                </button>
              </div>
            </div>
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
