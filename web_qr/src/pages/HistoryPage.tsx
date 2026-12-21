import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  ArrowRight,
  ClipboardList,
  Headset,
  History,
  LoaderCircle,
  Phone,
  Search,
  ShoppingBag,
  Ticket,
} from 'lucide-react'
import { DesktopHeader } from '../components/Layout'
import { Icon } from '../components/customer-ui'
import { useToast } from '../components/useToast'
import { SetupNotice } from '../components/SetupNotice'
import {
  fetchOrderHistory,
  type HistoryOrder,
  type HistoryOrderItem,
} from '../lib/payments'
import { formatRupiah, supabase } from '../lib/supabase'
import { buildTrackingPath } from '../lib/ticketCode'
import type { Order } from '../types'
import '../customer.css'

const WA_HELP = '6281288992345'
const WA_RECEIPT = '6281388992345'
const CONTACT_KEY = 'lapak-jajanan-customer-contact'

type RealtimeState = 'connecting' | 'live' | 'offline'

interface SavedContact {
  name?: string
  whatsapp?: string
  lastTicketCode?: string
}

/** Nomor WhatsApp & kode tiket terakhir yang tersimpan di perangkat pelanggan. */
function readSavedContact(): SavedContact {
  try {
    const raw = localStorage.getItem(CONTACT_KEY)
    if (!raw) return {}
    return JSON.parse(raw) as SavedContact
  } catch {
    return {}
  }
}

const STATUS_LABEL: Record<Order['order_status'], string> = {
  MENUNGGU_KONFIRMASI: 'Menunggu Konfirmasi',
  DIPROSES: 'Diproses di Dapur',
  DIANTAR: 'Diantar Kurir',
  SELESAI: 'Selesai',
  DITOLAK: 'Ditolak / Dibatalkan',
}

function progressOf(order: Order): number {
  switch (order.order_status) {
    case 'MENUNGGU_KONFIRMASI':
      return 1 / 3
    case 'DIPROSES':
      return 2 / 3
    case 'DIANTAR':
      return 2 / 3
    case 'SELESAI':
      return 1
    case 'DITOLAK':
      return 0
  }
}

function paymentStatusBadge(order: Order): string {
  const method = order.payment_method === 'CASH' ? 'Tunai' : 'QRIS'
  switch (order.payment_status) {
    case 'PAID':
      return `${method} • Lunas`
    case 'EXPIRED':
      return `${method} • Kedaluwarsa`
    case 'FAILED':
      return `${method} • Gagal`
    case 'REFUNDED':
      return `${method} • Direfund`
    default:
      return order.payment_method === 'CASH'
        ? 'Tunai • Bayar di Kasir'
        : 'QRIS • Belum Dibayar'
  }
}

function isPaymentAlertStatus(status: Order['payment_status']): boolean {
  return status === 'EXPIRED' || status === 'FAILED' || status === 'REFUNDED'
}

export function HistoryPage() {
  const navigate = useNavigate()
  const { show, node: toast } = useToast()

  const [savedContact] = useState(readSavedContact)
  const initialWhatsapp = savedContact.whatsapp ?? ''
  const initialTicketCode = savedContact.lastTicketCode ?? ''
  const [whatsapp, setWhatsapp] = useState(initialWhatsapp)
  const [ticketCode, setTicketCode] = useState(initialTicketCode)
  const [activeQuery, setActiveQuery] = useState({
    whatsapp: initialWhatsapp,
    ticketCode: initialTicketCode,
  })
  const [orders, setOrders] = useState<HistoryOrder[]>([])
  const [itemsByOrder, setItemsByOrder] = useState<Record<string, HistoryOrderItem[]>>({})
  const [searched, setSearched] = useState(
    Boolean(initialWhatsapp && initialTicketCode) && Boolean(supabase),
  )
  const [showCompleted, setShowCompleted] = useState(false)
  const [searching, setSearching] = useState(false)
  const [searchError, setSearchError] = useState('')
  const [realtime, setRealtime] = useState<RealtimeState>('connecting')
  const [lastSync, setLastSync] = useState<Date | null>(null)
  const autoLoadRef = useRef(false)
  const loadRequestRef = useRef(0)

  const loadOrders = useCallback(
    async (waTerm: string, ticketTerm: string, silent = false) => {
      if (!supabase) {
        setSearching(false)
        return
      }
      const requestId = ++loadRequestRef.current
      if (!silent) setSearching(true)

      try {
        const result = await fetchOrderHistory(waTerm, ticketTerm)
        if (requestId !== loadRequestRef.current) return
        setOrders(result.orders)
        setItemsByOrder(result.items_by_order)
        setSearchError('')
        setLastSync(new Date())
      } catch (caught) {
        if (requestId !== loadRequestRef.current || silent) return
        setOrders([])
        setItemsByOrder({})
        setSearchError(
          caught instanceof Error
            ? caught.message
            : 'Riwayat pesanan gagal dimuat.',
        )
      } finally {
        if (requestId === loadRequestRef.current) setSearching(false)
      }
    },
    [],
  )

  function handleSearch(event: FormEvent) {
    event.preventDefault()
    const waTerm = whatsapp.trim()
    const ticketTerm = ticketCode.trim().toUpperCase()
    autoLoadRef.current = true
    setSearched(true)
    setActiveQuery({ whatsapp: waTerm, ticketCode: ticketTerm })
    if (waTerm || ticketTerm) {
      const saved = readSavedContact()
      localStorage.setItem(
        CONTACT_KEY,
        JSON.stringify({
          ...saved,
          ...(waTerm ? { whatsapp: waTerm } : {}),
          ...(ticketTerm ? { lastTicketCode: ticketTerm } : {}),
        }),
      )
    }
    void loadOrders(waTerm, ticketTerm)
  }

  // Muat riwayat nomor tersimpan satu kali saat halaman dibuka.
  useEffect(() => {
    if (
      autoLoadRef.current ||
      !searched ||
      !activeQuery.whatsapp ||
      !activeQuery.ticketCode ||
      !supabase
    ) {
      return
    }
    autoLoadRef.current = true
    void loadOrders(activeQuery.whatsapp, activeQuery.ticketCode)
  }, [activeQuery, searched, loadOrders])

  // Supabase Realtime: status pesanan & item berubah tanpa reload.
  useEffect(() => {
    if (!supabase || !searched || !activeQuery.whatsapp || !activeQuery.ticketCode) return
    const client = supabase

    const channel = client
      .channel(`lapak-history-${activeQuery.whatsapp}`)
      .on(
        'postgres_changes',
        {
          event: '*',
          schema: 'public',
          table: 'orders',
          filter: `customer_whatsapp=eq.${activeQuery.whatsapp}`,
        },
        () => {
          void loadOrders(activeQuery.whatsapp, activeQuery.ticketCode, true)
        },
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'order_items' },
        () => {
          void loadOrders(activeQuery.whatsapp, activeQuery.ticketCode, true)
        },
      )
      .subscribe((status) => {
        if (status === 'SUBSCRIBED') setRealtime('live')
        else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT') setRealtime('offline')
      })

    return () => {
      void client.removeChannel(channel)
    }
  }, [activeQuery, searched, loadOrders])

  const activeOrders = orders.filter(
    (order) => order.order_status !== 'SELESAI' && order.order_status !== 'DITOLAK',
  )
  const completedOrders = orders.filter(
    (order) => order.order_status === 'SELESAI' || order.order_status === 'DITOLAK',
  )

  const activeCount = activeOrders.length
  const completedCount = completedOrders.length

  const activeOrder = activeOrders[0]
  const activeOjek = activeOrder?.ojek ?? null
  const activeStatusLabel = activeOrder
    ? activeOrder.order_type === 'PICKUP' && activeOrder.order_status === 'DIANTAR'
      ? 'Siap Diambil'
      : STATUS_LABEL[activeOrder.order_status]
    : ''
  const noSearchResults = searched && !searching && !searchError && orders.length === 0

  // Keep history fresh even when Realtime cannot deliver updates to anonymous sessions.
  useEffect(() => {
    if (!searched || !activeQuery.whatsapp || !activeQuery.ticketCode || activeCount === 0) {
      return
    }

    const timer = window.setInterval(() => {
      void loadOrders(activeQuery.whatsapp, activeQuery.ticketCode, true)
    }, 8000)
    return () => window.clearInterval(timer)
  }, [activeCount, activeQuery, searched, loadOrders])

  const items = activeOrder ? (itemsByOrder[activeOrder.id] ?? []) : []
  const total = activeOrder ? Number(activeOrder.total_amount) : 0
  const shipping = activeOrder ? Number(activeOrder.shipping_fee) : 0

  function openWhatsApp(phone: string, message?: string) {
    const text = message ? `?text=${encodeURIComponent(message)}` : ''
    window.open(`https://wa.me/${phone}${text}`, '_blank', 'noopener')
  }

  return (
    <div className="c-shell history-shell">
      <DesktopHeader />
      <header className="c-brand-header">
        <div className="c-brand-main">
          <div className="c-brand-row">
            <Link to="/" className="c-brand-name" style={{ textDecoration: 'none' }}>
              Lapak Jajan
            </Link>
            <span className="c-brand-sep">/</span>
            <span className="c-brand-sub">Rasa Nusantara</span>
          </div>
          <p className="c-brand-loc">
            <Icon name="circle" />
            <span>Lokasi Utama • Buka 10:00 - 22:00 WIB</span>
          </p>
        </div>
        <span className="c-avatar">
          <Icon name="person" />
        </span>
      </header>

      <main className="c-body">
        <SetupNotice />

        <div className="history-content">
          <div className="history-head">
            <div className="history-heading">
              <h1 className="history-title">Pesanan Saya</h1>
              <p className="history-subtitle">
                Pantau pesanan aktif dan lihat riwayat pesananmu.
              </p>
            </div>
            {searched && (
              <p className="history-live-badge" aria-live="polite">
                <span className={`c-live-dot ${realtime}`} />
                <span>
                  {realtime === 'live'
                    ? 'Riwayat diperbarui otomatis (realtime)'
                    : realtime === 'connecting'
                      ? 'Menghubungkan pembaruan realtime...'
                      : 'Pembaruan realtime tidak aktif'}
                  {lastSync
                    ? ` • ${lastSync.toLocaleTimeString('id-ID', {
                        hour: '2-digit',
                        minute: '2-digit',
                      })}`
                    : ''}
                </span>
              </p>
            )}
          </div>

          <div className="c-tabs history-tabs" role="tablist" aria-label="Filter pesanan">
            <button
              type="button"
              role="tab"
              aria-selected={!showCompleted}
              className={`c-tab${showCompleted ? '' : ' active'}`}
              onClick={() => setShowCompleted(false)}
            >
              <ClipboardList size={15} strokeWidth={1.8} aria-hidden="true" />
              Dalam Proses ({activeCount})
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={showCompleted}
              className={`c-tab${showCompleted ? ' active' : ''}`}
              onClick={() => setShowCompleted(true)}
            >
              <History size={15} strokeWidth={1.8} aria-hidden="true" />
              Riwayat Pesanan ({completedCount})
            </button>
          </div>

          <form className="c-search-row history-search" onSubmit={handleSearch}>
            <label className="history-field">
              <Phone
                className="history-field-icon"
                size={16}
                strokeWidth={1.75}
                aria-hidden="true"
              />
              <input
                value={whatsapp}
                onChange={(event) => setWhatsapp(event.target.value)}
                placeholder="Nomor WhatsApp aktif"
                inputMode="tel"
                autoComplete="tel"
                aria-label="Nomor WhatsApp"
              />
            </label>
            <label className="history-field">
              <Ticket
                className="history-field-icon"
                size={16}
                strokeWidth={1.75}
                aria-hidden="true"
              />
              <input
                value={ticketCode}
                onChange={(event) => setTicketCode(event.target.value)}
                placeholder="Kode pesanan (cth: TKT-105)"
                autoComplete="off"
                aria-label="Kode Pesanan"
              />
            </label>
            <button type="submit" disabled={searching}>
              {searching ? (
                <LoaderCircle
                  className="history-spin"
                  size={15}
                  strokeWidth={2}
                  aria-hidden="true"
                />
              ) : (
                <Search size={15} strokeWidth={2} aria-hidden="true" />
              )}
              {searching ? 'Mencari...' : 'Cari'}
            </button>
          </form>

          {searchError && (
            <div className="c-error-box" role="alert">
              <Icon name="error_outline" />
              <span>{searchError}</span>
            </div>
          )}

          {showCompleted ? (
            completedOrders.length === 0 ? (
              <div className="history-empty-card">
                <span className="history-empty-icon" aria-hidden="true">
                  <History size={26} strokeWidth={1.6} />
                </span>
                <h2>
                  {noSearchResults
                    ? 'Tidak ada pesanan untuk nomor ini'
                    : 'Belum ada riwayat pesanan'}
                </h2>
                <p>
                  {noSearchResults
                    ? 'Periksa kembali nomor WhatsApp atau kode pesanan yang kamu masukkan.'
                    : 'Pesanan selesai dan pesanan yang dibatalkan akan tersimpan di sini.'}
                </p>
                <div className="history-empty-actions">
                  <Link to="/" className="history-empty-primary">
                    <ShoppingBag size={15} strokeWidth={1.9} aria-hidden="true" />
                    Lihat Menu
                  </Link>
                  <button
                    type="button"
                    className="history-empty-link"
                    onClick={() => setShowCompleted(false)}
                  >
                    Kembali ke Dalam Proses
                    <ArrowRight size={14} strokeWidth={1.9} aria-hidden="true" />
                  </button>
                </div>
              </div>
            ) : (
              <div className="history-list">
                {completedOrders.map((order) => {
                  const entry = order as Order & { date?: string; type?: string }
                  const isRejected = order.order_status === 'DITOLAK'
                  const ticket = entry.ticket_code
                  const date =
                    entry.date ??
                    new Date(entry.created_at).toLocaleString('id-ID', {
                      day: 'numeric',
                      month: 'short',
                      year: 'numeric',
                      hour: '2-digit',
                      minute: '2-digit',
                    })
                  const type =
                    entry.type ?? (entry.order_type === 'PICKUP' ? 'Pickup' : 'Delivery')
                  return (
                    <article className="c-completed-card" key={ticket}>
                      <div className="c-completed-top">
                        <span className={`c-completed-check${isRejected ? ' rejected' : ''}`}>
                          <Icon name={isRejected ? 'cancel' : 'check'} />
                        </span>
                        <div className="c-completed-main">
                          <div className="c-top">
                            <span className="c-ticket">{ticket}</span>
                            <span
                              className={`c-badge tiny${isRejected ? ' rejected' : type === 'Pickup' ? '' : ' green'}`}
                            >
                              {isRejected ? 'Dibatalkan' : type}
                            </span>
                          </div>
                          <small>
                            {date} · {STATUS_LABEL[order.order_status]}
                          </small>
                        </div>
                        <span className="c-completed-amount">
                          {formatRupiah(Number(entry.total_amount))}
                        </span>
                      </div>
                      <div className="c-completed-divider" />
                      <div className="c-receipt-actions" style={{ marginTop: 0 }}>
                        <button
                          type="button"
                          className="c-outline-button"
                          disabled={!order.tracking_token}
                          onClick={() =>
                            order.tracking_token &&
                            navigate(buildTrackingPath(order.tracking_token))
                          }
                        >
                          <Icon name="receipt_long" />
                          Lihat Struk
                        </button>
                        <button
                          type="button"
                          className="c-fill-button"
                          onClick={() => {
                            show(`Menu dari pesanan ${ticket} ditambahkan ke keranjang.`)
                            navigate('/')
                          }}
                        >
                          <Icon name="replay" />
                          Pesan Lagi
                        </button>
                      </div>
                    </article>
                  )
                })}
              </div>
            )
          ) : activeOrder ? (
            <div className="history-list">
              <div className="c-active-banner">
                  <span className="c-active-banner-icon">
                    <Icon name="two_wheeler" />
                  </span>
                  <div className="c-active-banner-main">
                    <div className="c-top">
                      <strong>{activeOrder.ticket_code}</strong>
                      <span className="c-live-badge">LIVE</span>
                    </div>
                    <p>
                      {activeOrder.payment_status === 'EXPIRED'
                        ? 'Pembayaran kedaluwarsa • Silakan pesan ulang'
                        : activeOjek
                          ? `${activeStatusLabel} • Ojek: ${activeOjek.name}`
                          : activeOrder.order_type === 'PICKUP'
                            ? `${activeStatusLabel} • Ambil di gerai`
                            : `${activeStatusLabel} • Tiba ~10 mnt`}
                    </p>
                  </div>
                  <button
                    type="button"
                    className="c-track-button"
                    disabled={!activeOrder.tracking_token}
                    onClick={() =>
                      activeOrder.tracking_token &&
                      navigate(buildTrackingPath(activeOrder.tracking_token))
                    }
                  >
                    <Icon name="near_me" />
                    Lacak
                  </button>
                </div>

                <article className="c-receipt">
                  <div className="c-receipt-head">
                    <div className="c-receipt-head-main">
                      <div className="c-top">
                        <span className="c-ticket">{activeOrder.ticket_code}</span>
                        <span className="c-badge tiny green">
                          <Icon name="two_wheeler" />
                          {activeOrder.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'}
                        </span>
                      </div>
                      <small>
                        {new Date(activeOrder.created_at).toLocaleString('id-ID', {
                          day: 'numeric',
                          month: 'long',
                          hour: '2-digit',
                          minute: '2-digit',
                        })}{' '}
                        WIB
                      </small>
                    </div>
                    <div className="c-receipt-head-amount">
                      <strong>{formatRupiah(total)}</strong>
                      <span
                        className={`c-paid${isPaymentAlertStatus(activeOrder.payment_status) ? ' expired' : ''}`}
                      >
                        <Icon
                          name={
                            activeOrder.payment_status === 'PAID'
                              ? 'verified'
                              : isPaymentAlertStatus(activeOrder.payment_status)
                                ? 'timer_off'
                                : 'hourglass_top'
                          }
                        />
                        {paymentStatusBadge(activeOrder)}
                      </span>
                    </div>
                  </div>

                  <div className="c-progress">
                    <div className="c-progress-labels">
                      <span>Pesanan Diterima</span>
                      <span className="on">Di Jalan</span>
                      <span>Tiba</span>
                    </div>
                    <div className="c-progress-track">
                      <div
                        className="c-progress-fill"
                        style={{ width: `${Math.round(progressOf(activeOrder) * 100)}%` }}
                      />
                    </div>
                  </div>

                  <div className="c-receipt-body">
                    <div className="c-receipt-title">
                      <Icon name="receipt_long" />
                      <strong>Pratinjau Struk Digital</strong>
                      <span className="c-wa-sync">
                        <Icon name="chat" />
                        WhatsApp Synced
                      </span>
                    </div>

                    <div className="c-receipt-store">
                      <span className="c-store-avatar">
                        <Icon name="local_cafe" />
                      </span>
                      <div className="c-receipt-store-main">
                        <strong>Lapak Jajan</strong>
                        <span>{activeOrder.location_name ?? 'Lokasi Utama'}</span>
                      </div>
                      <span className="c-store-chip">{activeOrder.ticket_code}</span>
                    </div>

                    <div className="c-receipt-cust">
                      <div className="c-receipt-cust-main">
                        <strong>{activeOrder.customer_name}</strong>
                        <span>{activeOrder.customer_whatsapp ?? '-'}</span>
                      </div>
                      <span className="c-loc-chip-static">
                        <Icon name="pin_drop" />
                        WA Share Loc
                      </span>
                    </div>

                    <div className="c-receipt-items">
                      {items.map((item, index) => (
                        <div className="c-receipt-item" key={`${item.menu_name}-${index}`}>
                          <span className="c-qty">{item.quantity}x</span>
                          <span className="c-name">{item.menu_name}</span>
                          <span className="c-price">{formatRupiah(Number(item.subtotal))}</span>
                        </div>
                      ))}
                    </div>

                    <div className="c-receipt-cost">
                      <div className="c-cost-row">
                        <span>
                          {activeOrder.order_type === 'PICKUP'
                            ? 'Biaya Layanan Pickup'
                            : 'Ongkir Delivery (Share Loc)'}
                        </span>
                        <strong>{shipping === 0 ? 'Gratis' : formatRupiah(shipping)}</strong>
                      </div>
                      <div className="c-cost-row total">
                        <span>Total Tagihan</span>
                        <strong>{formatRupiah(total)}</strong>
                      </div>
                    </div>

                    <div className="c-receipt-msg">
                      <Icon name="mark_chat_read" />
                      <span>Struk terkirim otomatis ke WhatsApp pelanggan.</span>
                    </div>

                    <div className="c-receipt-actions">
                      <button
                        type="button"
                        className="c-outline-button"
                        onClick={() => {
                          show('Menu pesanan ditambahkan ke keranjang.')
                          navigate('/')
                        }}
                      >
                        <Icon name="add_shopping_cart" />
                        Pesan Lagi
                      </button>
                      <button
                        type="button"
                        className="c-fill-button wa"
                        onClick={() =>
                          openWhatsApp(
                            WA_RECEIPT,
                            `Halo Lapak Jajan, saya ingin melihat struk pesanan ${activeOrder.ticket_code}.`,
                          )
                        }
                      >
                        <Icon name="chat" />
                        Buka di WhatsApp
                      </button>
                    </div>
                  </div>
                </article>
            </div>
          ) : (
            <div className="history-empty-card">
              <span className="history-empty-icon" aria-hidden="true">
                <ClipboardList size={26} strokeWidth={1.6} />
              </span>
              <h2>
                {noSearchResults
                  ? 'Tidak ada pesanan untuk nomor ini'
                  : 'Belum ada pesanan yang sedang diproses'}
              </h2>
              <p>
                {noSearchResults
                  ? 'Periksa kembali nomor WhatsApp atau kode pesanan yang kamu masukkan.'
                  : 'Pesanan aktif dan status pengantarannya akan muncul di sini secara otomatis.'}
              </p>
              <div className="history-empty-actions">
                <Link to="/" className="history-empty-primary">
                  <ShoppingBag size={15} strokeWidth={1.9} aria-hidden="true" />
                  Lihat Menu
                </Link>
                <button
                  type="button"
                  className="history-empty-link"
                  onClick={() => setShowCompleted(true)}
                >
                  Riwayat Pesanan
                  <ArrowRight size={14} strokeWidth={1.9} aria-hidden="true" />
                </button>
              </div>
            </div>
          )}

          <div className="history-help">
            <span className="history-help-icon" aria-hidden="true">
              <Headset size={18} strokeWidth={1.8} />
            </span>
            <div className="history-help-copy">
              <strong>Butuh bantuan pesanan?</strong>
              <span>Tim kami siap membantu kendala pesananmu.</span>
            </div>
            <button
              type="button"
              className="history-help-button"
              onClick={() => openWhatsApp(WA_HELP, 'Halo Lapak Jajan, saya butuh bantuan pesanan.')}
            >
              Chat CS
              <ArrowRight size={14} strokeWidth={1.9} aria-hidden="true" />
            </button>
          </div>
        </div>
      </main>

      {toast}
    </div>
  )
}
