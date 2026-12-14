import { useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Icon } from '../components/customer-ui'
import { SetupNotice } from '../components/SetupNotice'
import { useToast } from '../components/useToast'
import { useOrderHistory } from '../hooks/useOrderHistory'
import { formatRupiah } from '../lib/pricing'
import type { OrderHistoryEntry } from '../types'
import '../customer.css'

const WA_HELP = '6281288992345'
const WA_RECEIPT = '6281388992345'

const STATUS_LABEL: Record<OrderHistoryEntry['order_status'], string> = {
  MENUNGGU_KONFIRMASI: 'Menunggu Konfirmasi',
  DIPROSES: 'Diproses',
  DIANTAR: 'Diantar',
  SELESAI: 'Selesai',
}

function progressOf(order: OrderHistoryEntry): number {
  switch (order.order_status) {
    case 'MENUNGGU_KONFIRMASI':
      return 1 / 3
    case 'DIPROSES':
      return 2 / 3
    case 'DIANTAR':
      return 2 / 3
    case 'SELESAI':
      return 1
  }
}

export function HistoryPage() {
  const navigate = useNavigate()
  const { show, node: toast } = useToast()
  const {
    whatsapp,
    setWhatsapp,
    orders,
    pagination,
    searched,
    loading,
    loadingMore,
    error,
    search,
    loadMore,
  } = useOrderHistory()
  const [showCompleted, setShowCompleted] = useState(false)

  function handleSearch(event: FormEvent) {
    event.preventDefault()
    void search()
  }

  const activeOrders = orders.filter((order) => order.order_status !== 'SELESAI')
  const completedOrders = orders.filter((order) => order.order_status === 'SELESAI')
  const activeOrder = activeOrders[0] ?? null

  function openWhatsApp(phone: string, message?: string) {
    const text = message ? `?text=${encodeURIComponent(message)}` : ''
    window.open(`https://wa.me/${phone}${text}`, '_blank', 'noopener,noreferrer')
  }

  function openTracking(ticketCode: string) {
    navigate(`/track/${ticketCode}`, {
      state: { customerWhatsapp: whatsapp.trim() },
    })
  }

  return (
    <div className="c-shell">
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
            <span>Riwayat Pesanan Pelanggan</span>
          </p>
        </div>
        <span className="c-avatar">
          <Icon name="person" />
        </span>
      </header>

      <main className="c-body">
        <SetupNotice />

        <div className="c-tabs">
          <button
            type="button"
            className={`c-tab${showCompleted ? '' : ' active'}`}
            onClick={() => setShowCompleted(false)}
          >
            <Icon name={showCompleted ? 'circle' : 'radio_button_checked'} />
            Dalam Proses ({activeOrders.length})
          </button>
          <button
            type="button"
            className={`c-tab${showCompleted ? ' active' : ''}`}
            onClick={() => setShowCompleted(true)}
          >
            <Icon name={showCompleted ? 'radio_button_checked' : 'history'} />
            Riwayat Selesai ({completedOrders.length})
          </button>
        </div>

        <form className="c-search-row" onSubmit={handleSearch}>
          <input
            value={whatsapp}
            onChange={(event) => setWhatsapp(event.target.value)}
            placeholder="Masukkan nomor WhatsApp (081234567890)"
            inputMode="tel"
            aria-label="Nomor WhatsApp"
          />
          <button type="submit" disabled={loading}>
            {loading ? 'Mencari...' : 'Cari'}
          </button>
        </form>

        {error && (
          <div className="c-error-box" role="alert" style={{ marginBottom: 12 }}>
            <Icon name="error_outline" />
            <span>{error}</span>
          </div>
        )}

        {!searched && !loading && (
          <div className="c-empty">
            <Icon name="receipt_long" />
            <strong>Cek Riwayat Pesanan Anda</strong>
            <p>Masukkan nomor WhatsApp yang Anda gunakan saat checkout untuk melihat daftar pesanan.</p>
          </div>
        )}

        {loading && (
          <div className="c-track-card">
            <div className="c-spin" />
            <p style={{ textAlign: 'center', marginTop: 8 }}>Memuat riwayat pesanan...</p>
          </div>
        )}

        {searched && !loading && !error && orders.length === 0 && (
          <div className="c-empty">
            <Icon name="receipt_long" />
            <strong>Tidak ada pesanan untuk nomor ini.</strong>
            <p>Periksa kembali nomor WhatsApp yang dipakai saat checkout.</p>
          </div>
        )}

        {!loading && orders.length > 0 && showCompleted && (
          completedOrders.length === 0 ? (
            <div className="c-empty">
              <Icon name="history" />
              <strong>Belum ada pesanan selesai.</strong>
              <p>Pesanan yang sudah diserahterimakan akan muncul di sini.</p>
            </div>
          ) : (
            completedOrders.map((entry) => {
              const date = new Date(entry.created_at).toLocaleString('id-ID', {
                day: 'numeric',
                month: 'short',
                year: 'numeric',
                hour: '2-digit',
                minute: '2-digit',
              })
              const type = entry.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'
              return (
                <article className="c-completed-card" key={entry.ticket_code}>
                  <div className="c-completed-top">
                    <span className="c-completed-check">
                      <Icon name="check" />
                    </span>
                    <div className="c-completed-main">
                      <div className="c-top">
                        <span className="c-ticket">{entry.ticket_code}</span>
                        <span className={`c-badge tiny${type === 'Pickup' ? '' : ' green'}`}>{type}</span>
                      </div>
                      <small>{date}</small>
                    </div>
                    <span className="c-completed-amount">{formatRupiah(Number(entry.total_amount))}</span>
                  </div>
                  <div className="c-completed-divider" />
                  <div className="c-receipt-actions" style={{ marginTop: 0 }}>
                    <button
                      type="button"
                      className="c-outline-button"
                      onClick={() => openTracking(entry.ticket_code)}
                    >
                      <Icon name="receipt_long" />
                      Lihat Struk
                    </button>
                    <button
                      type="button"
                      className="c-fill-button"
                      onClick={() => {
                        show(`Pilih menu dari katalog untuk memesan ulang ${entry.ticket_code}.`)
                        navigate('/')
                      }}
                    >
                      <Icon name="replay" />
                      Pesan Lagi
                    </button>
                  </div>
                </article>
              )
            })
          )
        )}

        {!loading && orders.length > 0 && !showCompleted && (
          !activeOrder ? (
            <div className="c-empty">
              <Icon name="check_circle" />
              <strong>Tidak ada pesanan aktif.</strong>
              <p>Lihat tab Riwayat Selesai untuk pesanan sebelumnya.</p>
            </div>
          ) : (
            activeOrders.map((currentOrder) => {
              const subtotal = Number(currentOrder.subtotal_amount)
              const shipping = Number(currentOrder.shipping_fee)
              const total = Number(currentOrder.total_amount)
              const pb1 = Number(
                currentOrder.pb1_amount ?? Math.max(0, total - subtotal - shipping),
              )

              return (
                <div key={currentOrder.ticket_code} style={{ marginBottom: 16 }}>
                  <div className="c-active-banner">
                    <span className="c-active-banner-icon">
                      <Icon name={currentOrder.order_type === 'PICKUP' ? 'storefront' : 'two_wheeler'} />
                    </span>
                    <div className="c-active-banner-main">
                      <div className="c-top">
                        <strong>{currentOrder.ticket_code}</strong>
                        <span className="c-live-badge">{STATUS_LABEL[currentOrder.order_status]}</span>
                      </div>
                      <p>
                        {currentOrder.order_type === 'PICKUP' ? 'Pickup di Gerai' : 'Delivery'} •{' '}
                        {formatRupiah(total)}
                      </p>
                    </div>
                    <button
                      type="button"
                      className="c-track-button"
                      onClick={() => openTracking(currentOrder.ticket_code)}
                    >
                      <Icon name="near_me" />
                      Lacak
                    </button>
                  </div>

                  <article className="c-receipt">
                    <div className="c-receipt-head">
                      <div className="c-receipt-head-main">
                        <div className="c-top">
                          <span className="c-ticket">{currentOrder.ticket_code}</span>
                          <span className="c-badge tiny green">
                            <Icon name={currentOrder.order_type === 'PICKUP' ? 'storefront' : 'two_wheeler'} />
                            {currentOrder.order_type === 'PICKUP' ? 'Pickup' : 'Delivery'}
                          </span>
                        </div>
                        <small>
                          {new Date(currentOrder.created_at).toLocaleString('id-ID', {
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
                        <span className="c-paid">
                          <Icon name="verified" />
                          {currentOrder.payment_status === 'PAID' ? 'Lunas' : 'Belum Dibayar'}
                        </span>
                      </div>
                    </div>

                    <div className="c-progress">
                      <div className="c-progress-labels">
                        <span>Diterima</span>
                        <span className="on">Diproses</span>
                        <span>Selesai</span>
                      </div>
                      <div className="c-progress-track">
                        <div
                          className="c-progress-fill"
                          style={{ width: `${Math.round(progressOf(currentOrder) * 100)}%` }}
                        />
                      </div>
                    </div>

                    <div className="c-receipt-body">
                      <div className="c-receipt-items">
                        {currentOrder.items.map((item, idx) => (
                          <div className="c-receipt-item" key={`${item.menu_name}-${idx}`}>
                            <span className="c-qty">{item.quantity}x</span>
                            <span className="c-name">{item.menu_name}</span>
                            <span className="c-price">{formatRupiah(Number(item.subtotal))}</span>
                          </div>
                        ))}
                      </div>

                      <div className="c-receipt-cost">
                        <div className="c-cost-row">
                          <span>
                            {currentOrder.order_type === 'PICKUP'
                              ? 'Biaya Layanan Pickup'
                              : 'Ongkir Delivery'}
                          </span>
                          <strong>{shipping === 0 ? 'Gratis' : formatRupiah(shipping)}</strong>
                        </div>
                        <div className="c-cost-row">
                          <span>PB1 (10%)</span>
                          <strong>{formatRupiah(pb1)}</strong>
                        </div>
                        <div className="c-cost-row total">
                          <span>Total Tagihan</span>
                          <strong>{formatRupiah(total)}</strong>
                        </div>
                      </div>

                      <div className="c-receipt-actions">
                        <button
                          type="button"
                          className="c-outline-button"
                          onClick={() => openTracking(currentOrder.ticket_code)}
                        >
                          <Icon name="near_me" />
                          Lacak Status
                        </button>
                        <button
                          type="button"
                          className="c-fill-button wa"
                          onClick={() =>
                            openWhatsApp(
                              WA_RECEIPT,
                              `Halo Lapak Jajan, saya ingin menanyakan pesanan ${currentOrder.ticket_code}.`,
                            )
                          }
                        >
                          <Icon name="chat" />
                          Hubungi Gerai
                        </button>
                      </div>
                    </div>
                  </article>
                </div>
              )
            })
          )
        )}

        {!loading && pagination.hasMore && (
          <button
            type="button"
            className="c-wide-button soft"
            style={{ marginBottom: 16 }}
            onClick={() => void loadMore()}
            disabled={loadingMore}
          >
            <Icon name="expand_more" />
            {loadingMore ? 'Memuat...' : 'Muat Lebih Banyak'}
          </button>
        )}

        <div className="c-help-banner">
          <span className="c-help-icon">
            <Icon name="support_agent" />
          </span>
          <strong>Butuh bantuan pesanan?</strong>
          <button
            type="button"
            className="c-help-button"
            onClick={() => openWhatsApp(WA_HELP, 'Halo Lapak Jajan, saya butuh bantuan pesanan.')}
          >
            Chat CS
          </button>
        </div>
      </main>

      {toast}
    </div>
  )
}
