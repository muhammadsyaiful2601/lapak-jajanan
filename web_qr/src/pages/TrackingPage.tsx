import { useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import type { RealtimeChannel } from '@supabase/supabase-js'
import { Icon } from '../components/customer-ui'
import { useToast } from '../components/useToast'
import { SetupNotice } from '../components/SetupNotice'
import { formatRupiah, supabase } from '../lib/supabase'
import type { OjekDriver, Order, OrderItem, OrderStatus } from '../types'
import '../customer.css'

const STATUS_FLOW: OrderStatus[] = ['MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI']

const STEP_META: Record<OrderStatus, { title: string; icon: string }> = {
  MENUNGGU_KONFIRMASI: { title: 'Menunggu Konfirmasi', icon: 'check' },
  DIPROSES: { title: 'Diproses di Dapur', icon: 'check' },
  DIANTAR: { title: 'Diantar Kurir', icon: 'two_wheeler' },
  SELESAI: { title: 'Selesai', icon: 'flag' },
}

const WA_STORE = '6281388992345'
const DEMO_WHATSAPP = '+62 813-8899-2345'

const DEMO_ORDER: Order = {
  id: 'demo-order',
  ticket_code: 'TKT-101',
  order_type: 'DELIVERY',
  order_source: 'WEB_QR',
  customer_name: 'Rizky Ramadhan',
  customer_whatsapp: DEMO_WHATSAPP,
  delivery_address: 'Titik lokasi: -6.2241,106.8095',
  delivery_lat: -6.2241,
  delivery_lng: 106.8095,
  shipping_fee: 10000,
  payment_method: 'QRIS',
  payment_status: 'PAID',
  order_status: 'DIANTAR',
  subtotal_amount: 53000,
  total_amount: 68300,
  created_at: new Date().toISOString(),
}

const DEMO_ITEMS: OrderItem[] = [
  { menu_name: 'Bakmi Spesial Komplit', quantity: 1, unit_price: 28000, subtotal: 28000 },
  { menu_name: 'Dimsum Mentai', quantity: 1, unit_price: 20000, subtotal: 20000 },
  { menu_name: 'Es Teh Manis', quantity: 1, unit_price: 5000, subtotal: 5000 },
]

const DEMO_OJEK: OjekDriver = {
  id: 'demo-ojek',
  name: 'Pak Budi',
  whatsapp_number: '6281234567890',
  vehicle_plate: 'AB 1234 CD',
  is_online: true,
  is_busy: false,
}

type RealtimeState = 'connecting' | 'live' | 'offline'

function pickOjek(value: Order['ojek_drivers']): OjekDriver | null {
  if (!value) return null
  return Array.isArray(value) ? (value[0] ?? null) : value
}

function formatClock(value?: string | null): string | null {
  if (!value) return null
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return null
  return date.toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' })
}

function formatDateTime(value?: string | null): string | null {
  if (!value) return null
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return null
  return date.toLocaleString('id-ID', {
    day: 'numeric',
    month: 'short',
    hour: '2-digit',
    minute: '2-digit',
  })
}

function statusTimestamp(order: Order, status: OrderStatus): string | null {
  switch (status) {
    case 'MENUNGGU_KONFIRMASI':
      return formatClock(order.created_at)
    case 'DIPROSES':
      return formatClock(order.processed_at ?? order.confirmed_at)
    case 'DIANTAR':
      return formatClock(order.delivered_at ?? order.processed_at)
    case 'SELESAI':
      return formatClock(order.completed_at ?? order.delivered_at)
  }
}

function statusDescription(status: OrderStatus, ojek: OjekDriver | null): string {
  switch (status) {
    case 'MENUNGGU_KONFIRMASI':
      return 'Pesanan diterima dan menunggu konfirmasi kasir.'
    case 'DIPROSES':
      return 'Pesanan sedang disiapkan di dapur Lapak Jajanan.'
    case 'DIANTAR':
      return ojek
        ? `Diantar ${ojek.name}${ojek.vehicle_plate ? ` • ${ojek.vehicle_plate}` : ''}.`
        : 'Pesanan sedang diantar oleh ojek langganan.'
    case 'SELESAI':
      return 'Pesanan telah diserahterimakan. Terima kasih!'
  }
}

function waDigits(value?: string | null): string {
  return (value ?? '').replace(/\D/g, '')
}

export function TrackingPage() {
  const { ticketCode = '' } = useParams()
  const navigate = useNavigate()
  const { show, node: toast } = useToast()

  const [order, setOrder] = useState<Order | null>(supabase ? null : DEMO_ORDER)
  const [orderItems, setOrderItems] = useState<OrderItem[]>(supabase ? [] : DEMO_ITEMS)
  const [ojek, setOjek] = useState<OjekDriver | null>(supabase ? null : DEMO_OJEK)
  const [notFound, setNotFound] = useState(false)
  const [realtime, setRealtime] = useState<RealtimeState>(supabase ? 'connecting' : 'offline')
  const [lastUpdated, setLastUpdated] = useState<Date | null>(null)
  const channelRef = useRef<RealtimeChannel | null>(null)

  useEffect(() => {
    if (!ticketCode) return

    // Mode preview tanpa env Supabase — data contoh sudah diisi saat inisialisasi.
    if (!supabase) return

    const client = supabase
    let active = true

    async function loadItems(orderId: string) {
      const { data } = await client
        .from('order_items')
        .select('*')
        .eq('order_id', orderId)
        .order('menu_name')
      if (!active) return
      setOrderItems((data as OrderItem[]) ?? [])
      setLastUpdated(new Date())
    }

    async function loadOjek(ojekId: string | null | undefined) {
      if (!ojekId) {
        if (active) setOjek(null)
        return
      }
      const { data } = await client.from('ojek_drivers').select('*').eq('id', ojekId).maybeSingle()
      if (!active) return
      setOjek((data as OjekDriver) ?? null)
    }

    async function bootstrap() {
      const { data, error } = await client
        .from('orders')
        .select('*, ojek_drivers(*)')
        .eq('ticket_code', ticketCode)
        .maybeSingle()

      if (!active) return

      if (error || !data) {
        setNotFound(true)
        setOrder(null)
        setOrderItems([])
        setOjek(null)
        setRealtime('offline')
        return
      }

      const found = data as Order
      setOrder(found)
      setNotFound(false)
      setOjek(pickOjek(found.ojek_drivers))
      setLastUpdated(new Date())
      void loadItems(found.id)
      if (found.ojek_id && !pickOjek(found.ojek_drivers)) {
        void loadOjek(found.ojek_id)
      }

      channelRef.current = client
        .channel(`lapak-order-${ticketCode}`)
        .on(
          'postgres_changes',
          {
            event: 'UPDATE',
            schema: 'public',
            table: 'orders',
            filter: `ticket_code=eq.${ticketCode}`,
          },
          (payload) => {
            const row = payload.new as unknown as Partial<Order>
            setOrder((previous) => (previous ? { ...previous, ...row } : previous))
            setLastUpdated(new Date())
            if (row.ojek_id !== undefined) {
              void loadOjek(row.ojek_id)
            }
          },
        )
        .on(
          'postgres_changes',
          {
            event: '*',
            schema: 'public',
            table: 'order_items',
            filter: `order_id=eq.${found.id}`,
          },
          () => {
            void loadItems(found.id)
          },
        )
        .subscribe((status) => {
          if (!active) return
          if (status === 'SUBSCRIBED') setRealtime('live')
          else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT') setRealtime('offline')
        })
    }

    void bootstrap()

    return () => {
      active = false
      if (channelRef.current) {
        void client.removeChannel(channelRef.current)
        channelRef.current = null
      }
    }
  }, [ticketCode])

  const currentIndex = order ? Math.max(0, STATUS_FLOW.indexOf(order.order_status)) : 0
  const displayTicket = order?.ticket_code || ticketCode || 'TKT-101'
  const isPaid = order?.payment_status === 'PAID'
  const isCash = order?.payment_method === 'CASH'
  const isDelivery = order?.order_type !== 'PICKUP'

  const displayItems = orderItems.length > 0 ? orderItems : !supabase ? DEMO_ITEMS : []
  const total = order ? Number(order.total_amount) : 68300
  const subtotal = order ? Number(order.subtotal_amount) : 53000
  const shipping = order ? Number(order.shipping_fee) : 10000
  const pb1 = Number(
    order?.pb1_amount ?? Math.max(0, total - subtotal - shipping),
  )

  const customerWhatsapp = order?.customer_whatsapp ?? (order ? null : DEMO_WHATSAPP)
  const storeWhatsapp = waDigits(customerWhatsapp) || waDigits(DEMO_WHATSAPP) || WA_STORE

  const createdLabel = order
    ? formatDateTime(order.created_at)
    : 'Hari ini, 12:35 WIB'

  const statusWord = order?.order_status === 'SELESAI' ? 'Selesai' : 'Live Update'
  const realtimeLabel =
    realtime === 'live' ? 'Live' : realtime === 'connecting' ? 'Menghubungkan' : 'Preview'

  function copyTicket() {
    void navigator.clipboard
      ?.writeText(displayTicket)
      .then(() => show('Kode pesanan berhasil disalin.'))
      .catch(() => show('Kode pesanan tidak dapat disalin.'))
  }

  function openWhatsApp(phone: string, message?: string) {
    const text = message ? `?text=${encodeURIComponent(message)}` : ''
    window.open(`https://wa.me/${waDigits(phone)}${text}`, '_blank', 'noopener')
  }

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

        {notFound ? (
          <div className="c-empty">
            <Icon name="search_off" />
            <strong>Pesanan tidak ditemukan.</strong>
            <p>
              Periksa kembali kode tiket <b>{ticketCode}</b> atau buka halaman riwayat
              untuk melihat pesanan dengan nomor WhatsApp Anda.
            </p>
            <button type="button" className="c-primary-button" onClick={() => navigate('/riwayat')}>
              <Icon name="history" />
              Buka Riwayat Pesanan
            </button>
          </div>
        ) : (
          <>
            <div className="c-banner-success">
              <span className="c-circle-icon">
                <Icon name={isPaid ? 'check' : 'payments'} />
              </span>
              <div>
                <strong>
                  {isPaid
                    ? `Pembayaran ${isCash ? 'Tunai' : 'QRIS'} Lunas`
                    : isCash
                      ? 'Pembayaran Tunai'
                      : 'Menunggu Pembayaran'}
                </strong>
                <span>
                  {isPaid
                    ? `Dibayar via ${isCash ? 'Cash' : 'Payment Gateway'}.`
                    : isCash
                      ? 'Bayar tunai saat pesanan diterima/diambil.'
                      : 'Selesaikan pembayaran QRIS sesuai nominal.'}
                </span>
              </div>
              <Icon name={isPaid ? 'verified' : 'schedule'} />
            </div>

            <section className="c-track-card">
              <div className="c-greeting" style={{ alignItems: 'flex-start' }}>
                <div className="c-greeting-main">
                  <span className="c-id-label">KODE PESANAN</span>
                  <div className="c-id-row">
                    <span className="c-id-code">{displayTicket}</span>
                    <button
                      type="button"
                      className="c-copy-button"
                      aria-label="Salin Kode Pesanan"
                      onClick={copyTicket}
                    >
                      <Icon name="content_copy" />
                    </button>
                  </div>
                </div>
                <span className="c-badge">
                  <Icon name="two_wheeler" />
                  {order?.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'}
                </span>
              </div>

              <div className="c-info-tiles">
                <div className="c-info-tile">
                  <small>Pemesan</small>
                  <strong>{order?.customer_name || 'Rizky Ramadhan'}</strong>
                </div>
                <div className="c-info-tile">
                  <small>Waktu Pesan</small>
                  <strong>{createdLabel}</strong>
                </div>
              </div>

              {isDelivery && order?.delivery_address ? (
                <p className="c-detail-line" style={{ marginTop: 10 }}>
                  <Icon name="location_on" />
                  <span>{order.delivery_address}</span>
                </p>
              ) : null}

              <div className="c-eta-box">
                <Icon name="schedule" />
                <div>
                  <small>Status Terkini</small>
                  <strong>{order ? order.order_status.replaceAll('_', ' ') : 'MENUNGGU KONFIRMASI'}</strong>
                </div>
                <span className="c-dot" />
              </div>
            </section>

            {isDelivery && (
              <section className="c-ojek-card">
                <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                  <Icon name="two_wheeler" />
                </span>
                <div className="c-ojek-main">
                  <span className="c-ojek-tag">{ojek ? 'OJEK LANGGANAN BERTUGAS' : 'OJEK LANGGANAN'}</span>
                  <h3>{ojek ? ojek.name : 'Menunggu penugasan ojek'}</h3>
                  <p>
                    {ojek
                      ? [
                          ojek.vehicle_plate || 'Tanpa plat',
                          ojek.is_online ? (ojek.is_busy ? 'Sedang mengantar' : 'Online') : 'Offline',
                        ].join(' • ')
                      : 'Admin akan menugaskan ojek setelah pesanan dikonfirmasi.'}
                  </p>
                  {ojek && (
                    <button
                      type="button"
                      className="c-wa-button"
                      onClick={() =>
                        openWhatsApp(
                          ojek.whatsapp_number,
                          `Halo ${ojek.name}, saya pelanggan Lapak Jajanan dengan kode ${displayTicket}. Mohon info posisi pengantaran pesanan saya.`,
                        )
                      }
                    >
                      <Icon name="chat" />
                      Hubungi Ojek via WhatsApp
                    </button>
                  )}
                </div>
              </section>
            )}

            <section className="c-wa-card">
              <span className="c-circle-icon lg" style={{ background: '#2e7d32' }}>
                <Icon name="chat" />
              </span>
              <div className="c-wa-card-main">
                <span className="c-wa-tag">STRUK DIGITAL</span>
                <h3>Struk Resmi via WhatsApp</h3>
                <p>
                  Rincian biaya dan kode pesanan dikirim ke{' '}
                  {customerWhatsapp || 'nomor WhatsApp yang didaftarkan'}.
                </p>
                <button
                  type="button"
                  className="c-wa-button"
                  onClick={() => openWhatsApp(storeWhatsapp)}
                >
                  <Icon name="forum" />
                  Buka Obrolan WhatsApp Gerai
                </button>
              </div>
            </section>

            <section className="c-track-card">
              <h3>
                <Icon name="timeline" />
                <span>Pelacakan Pesanan</span>
                <span className="c-badge green tiny">{statusWord}</span>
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
                const state =
                  index < currentIndex ? 'done' : index === currentIndex ? 'active' : 'pending'
                const meta = STEP_META[status]
                const time = order ? statusTimestamp(order, status) : null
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
                        <time>{time ?? (index <= currentIndex ? 'Sekarang' : '—')}</time>
                      </div>
                      <p>{statusDescription(status, ojek)}</p>
                    </div>
                  </div>
                )
              })}
            </section>

            <section className="c-track-card">
              <div className="c-menu-head">
                <h3>Rincian Menu</h3>
                <span>{displayItems.length > 0 ? `${displayItems.length} Produk` : 'Belum ada item'}</span>
              </div>

              {displayItems.map((item, index) => (
                <div className="c-menu-row" key={`${item.menu_name}-${index}`}>
                  <span className="c-qty">{item.quantity}x</span>
                  <span className="c-name">
                    {item.menu_name}
                    {item.item_note ? ` (${item.item_note})` : ''}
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
                  <span>
                    {order?.order_type === 'PICKUP' ? 'Biaya Layanan Pickup' : 'Ongkos Kirim Delivery'}
                  </span>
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
                  <span>
                    {isPaid
                      ? `Lunas ${isCash ? 'Tunai' : 'QRIS'}`
                      : isCash
                        ? 'Bayar Tunai'
                        : 'Belum Dibayar'}
                  </span>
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
