import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { QRCodeSVG } from 'qrcode.react'
import { Icon } from '../components/customer-ui'
import { SetupNotice } from '../components/SetupNotice'
import { useToast } from '../components/useToast'
import {
  fetchPaymentStatus,
  simulateQrisPayment,
  type PaymentOrderStatus,
} from '../lib/payments'
import { formatRupiah, supabase } from '../lib/supabase'
import {
  buildTrackingPath,
  getTrackingTokenForTicket,
  saveTrackingTokenForTicket,
} from '../lib/ticketCode'
import '../customer.css'

const STATUS_COPY: Record<
  PaymentOrderStatus['payment_status'],
  { title: string; description: string; tone: 'success' | 'pending' | 'danger' }
> = {
  PENDING: {
    title: 'Menunggu Pembayaran',
    description: 'Scan QRIS di bawah ini sebelum kode kedaluwarsa.',
    tone: 'pending',
  },
  PAID: {
    title: 'Pembayaran Berhasil & Lunas',
    description: 'Pesanan Anda sudah dibayar dan diteruskan ke gerai.',
    tone: 'success',
  },
  EXPIRED: {
    title: 'Pembayaran kedaluwarsa',
    description: 'Kode QRIS sudah melewati batas waktu. Silakan buat pesanan ulang.',
    tone: 'danger',
  },
  FAILED: {
    title: 'Pembayaran Gagal',
    description: 'Transaksi tidak dapat diproses. Silakan coba lagi.',
    tone: 'danger',
  },
  REFUNDED: {
    title: 'Pembayaran Dikembalikan',
    description: 'Dana pembayaran telah direfund oleh gerai.',
    tone: 'danger',
  },
}

function formatCountdown(milliseconds: number): string {
  const totalSeconds = Math.max(0, Math.floor(milliseconds / 1000))
  const minutes = Math.floor(totalSeconds / 60)
    .toString()
    .padStart(2, '0')
  const seconds = (totalSeconds % 60).toString().padStart(2, '0')
  return `${minutes}:${seconds}`
}

function formatDateTime(value: string | null): string {
  if (!value) return '-'
  return new Date(value).toLocaleString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  })
}

export function PaymentPage() {
  const { ticketCode = '' } = useParams()
  const [searchParams] = useSearchParams()
  const navigate = useNavigate()
  const { show, node: toast } = useToast()

  const queryToken = searchParams.get('token')?.trim() ?? ''
  const trackingToken = queryToken || getTrackingTokenForTicket(ticketCode)
  const isManual = searchParams.get('manual') === '1'

  const [storeSettings, setStoreSettings] = useState<{
    qr_image_url: string | null
    payment_gateway_enabled: boolean
  } | null>(null)

  const [proofFile, setProofFile] = useState<File | null>(null)
  const [uploadingProof, setUploadingProof] = useState(false)
  const [proofUploaded, setProofUploaded] = useState(false)
  const [uploadedProofUrl, setUploadedProofUrl] = useState<string | null>(null)

  useEffect(() => {
    if (!isManual || !supabase) return
    let cancelled = false
    void (async () => {
      const { data } = await supabase
        .from('store_settings')
        .select('qr_image_url, payment_gateway_enabled')
        .eq('id', 1)
        .maybeSingle()
      if (!cancelled) setStoreSettings(data)
    })()
    return () => {
      cancelled = true
    }
  }, [isManual])

  async function handleUploadProof() {
    if (!proofFile || !supabase || !ticketCode) return
    setUploadingProof(true)
    try {
      const fileName = `proof-${ticketCode}-${Date.now()}.${proofFile.name.split('.').pop() ?? 'jpg'}`
      const { error: uploadError } = await supabase.storage
        .from('payment-proofs')
        .upload(fileName, proofFile, { upsert: false })
      if (uploadError) {
        console.error('Storage upload error:', {
          message: uploadError.message,
          statusCode: uploadError.statusCode,
          code: (uploadError as { code?: string }).code,
        })
        throw new Error(
          `Gagal mengunggah file ke Storage: ${uploadError.message} (status ${uploadError.statusCode ?? '?'})`,
        )
      }

      const { data: urlData } = supabase.storage
        .from('payment-proofs')
        .getPublicUrl(fileName)

      // Update order with payment_proof_url via Edge Function (service_role)
      // agar anon tidak perlu GRANT UPDATE langsung ke tabel orders.
      const { data: fnData, error: fnError } = await supabase.functions.invoke(
        'upload-payment-proof',
        { body: { ticket_code: ticketCode, proof_url: urlData.publicUrl } },
      )
      if (fnError) {
        console.error('Edge Function upload-payment-proof error:', fnError)
        // Rollback: hapus file yang baru di-upload
        await supabase.storage
          .from('payment-proofs')
          .remove([fileName])
          .catch((removeErr) => {
            console.error('Rollback (hapus file) gagal:', removeErr)
          })
        throw new Error(
          `Gagal menyimpan URL bukti ke database: ${fnError.message ?? 'unknown'}`,
        )
      }
      if (fnData?.error) {
        console.error('Edge Function returned error:', fnData.error)
        await supabase.storage
          .from('payment-proofs')
          .remove([fileName])
          .catch((removeErr) => {
            console.error('Rollback (hapus file) gagal:', removeErr)
          })
        throw new Error(fnData.error)
      }

      setUploadedProofUrl(urlData.publicUrl)
      setProofUploaded(true)
      show('Bukti pembayaran berhasil diunggah. Menunggu verifikasi gerai.')
    } catch (caught) {
      console.error('handleUploadProof error:', caught)
      show(
        caught instanceof Error
          ? caught.message
          : 'Gagal mengunggah bukti pembayaran.',
      )
    } finally {
      setUploadingProof(false)
    }
  }

  useEffect(() => {
    if (ticketCode && queryToken) {
      saveTrackingTokenForTicket(ticketCode, queryToken)
    }
  }, [ticketCode, queryToken])

  const [order, setOrder] = useState<PaymentOrderStatus | null>(null)
  const [loading, setLoading] = useState(true)
  const [pageError, setPageError] = useState('')
  const [simulating, setSimulating] = useState(false)
  const [now, setNow] = useState(() => Date.now())
  // Simpan ticket_code setelah fetch pertama agar Realtime bisa filter per pesanan.
  const orderTicketRef = useRef<string | null>(null)

  const load = useCallback(
    async (silent = false) => {
      if (!ticketCode) {
        setPageError('Kode pesanan tidak ditemukan pada tautan.')
        setLoading(false)
        return
      }
      if (!silent) setLoading(true)
      try {
        const next = await fetchPaymentStatus(ticketCode)
        setOrder(next)
        setPageError('')
        orderTicketRef.current = next.ticket_code
      } catch (caught) {
        if (!silent) {
          setPageError(
            caught instanceof Error
              ? caught.message
              : 'Status pembayaran gagal dimuat.',
          )
        }
      } finally {
        if (!silent) setLoading(false)
      }
    },
    [ticketCode],
  )

  // Fetch awal saat halaman dibuka.
  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect -- fetch awal saat halaman dibuka
    void load()
  }, [load])

  // Supabase Realtime — langsung reload saat status pembayaran berubah di database.
  useEffect(() => {
    if (!supabase || !ticketCode) return
    const client = supabase

    const suffix =
      typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
        ? crypto.randomUUID()
        : `${Date.now()}-${Math.random().toString(36).slice(2)}`

    const channel = client
      .channel(`payment-order-${suffix}`)
      .on(
        'postgres_changes',
        {
          event: 'UPDATE',
          schema: 'public',
          table: 'orders',
          filter: `ticket_code=eq.${ticketCode}`,
        },
        () => {
          void load(true)
        },
      )
      .subscribe()

    return () => {
      void client.removeChannel(channel)
    }
  }, [ticketCode, load])

  const paymentStatus = order?.payment_status
  const orderStatus = order?.order_status

  // Polling fallback tiap 10 detik selama masih PENDING atau menunggu konfirmasi.
  useEffect(() => {
    if (paymentStatus !== 'PENDING' && orderStatus !== 'MENUNGGU_KONFIRMASI') return
    const timer = window.setInterval(() => {
      void load(true)
    }, 10000)
    return () => window.clearInterval(timer)
  }, [paymentStatus, orderStatus, load])

  // Hitung mundur hanya berjalan saat menunggu pembayaran.
  useEffect(() => {
    if (paymentStatus !== 'PENDING') return
    const timer = window.setInterval(() => setNow(Date.now()), 1000)
    return () => window.clearInterval(timer)
  }, [paymentStatus])

  const expiresAt = order?.expires_at ? new Date(order.expires_at).getTime() : null
  const remainingMs = expiresAt ? expiresAt - now : null
  const countdown =
    remainingMs !== null ? formatCountdown(remainingMs) : null

  const isCash = order?.payment_method === 'CASH'
  const isCountdownExpired =
    !isCash && remainingMs !== null && remainingMs <= 0
  const isPaid = paymentStatus === 'PAID'
  const isPending = paymentStatus === 'PENDING' && !isCountdownExpired
  const isExpired =
    paymentStatus === 'EXPIRED' ||
    (paymentStatus === 'PENDING' && isCountdownExpired)
  const isFailed = paymentStatus === 'FAILED' || paymentStatus === 'REFUNDED'

  // Saat countdown baru saja menyentuh 0, sinkronkan status dari server.
  useEffect(() => {
    if (paymentStatus !== 'PENDING' || !isCountdownExpired || !ticketCode) return
    let active = true
    void fetchPaymentStatus(ticketCode)
      .then((next) => {
        if (active) setOrder(next)
      })
      .catch(() => {
        // Status tetap ditampilkan sebagai kedaluwarsa oleh countdown lokal.
      })
    return () => {
      active = false
    }
  }, [paymentStatus, isCountdownExpired, ticketCode])

  async function checkStatus() {
    await load(true)
    show('Status pembayaran diperbarui.')
  }

  async function handleSimulate() {
    if (!ticketCode || isCountdownExpired || paymentStatus !== 'PENDING') return
    setSimulating(true)
    try {
      await simulateQrisPayment(ticketCode)
      await load(true)
      show('Pembayaran demo berhasil. Pesanan ditandai lunas.')
    } catch (caught) {
      setPageError(
        caught instanceof Error
          ? caught.message
          : 'Simulasi pembayaran gagal.',
      )
    } finally {
      setSimulating(false)
    }
  }

  // Pesanan tunai tidak punya QR; tampilkan instruksi bayar di gerai.
  const effectiveStatus = isExpired
    ? 'EXPIRED'
    : (paymentStatus ?? 'PENDING')
  const statusCopy =
    isCash && isPending
      ? {
          title: 'Pesanan Diterima',
          description: 'Siapkan uang tunai saat pesanan diantar atau diambil.',
          tone: 'pending' as const,
        }
      : STATUS_COPY[effectiveStatus as keyof typeof STATUS_COPY]

  return (
    <div className="c-shell">
      <header className="c-appbar">
        <button
          type="button"
          className="c-icon-button"
          aria-label="Kembali ke katalog"
          onClick={() => navigate('/')}
        >
          <Icon name="arrow_back" />
        </button>
        <h1 className="c-appbar-title">
          {isCash ? 'Status Pesanan' : 'Pembayaran QRIS'}
        </h1>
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

        {loading && !order && (
          <section className="c-track-card c-pay-loading" role="status">
            <div className="c-spin" />
            <p>Memuat status pembayaran...</p>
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
              onClick={() => navigate('/')}
            >
              <Icon name="restaurant_menu" />
              Kembali ke Katalog
            </button>
          </section>
        )}

        {order && (
          <>
            <div className={`c-pay-status-banner ${statusCopy.tone}`} role="status">
              <span className="c-circle-icon">
                <Icon
                  name={
                    statusCopy.tone === 'success'
                      ? 'check'
                      : statusCopy.tone === 'danger'
                        ? 'error'
                        : 'hourglass_top'
                  }
                />
              </span>
              <div>
                <strong>{statusCopy.title}</strong>
                <span>{statusCopy.description}</span>
              </div>
              {isPending && <span className="c-pay-status-pill">PENDING</span>}
              {isPaid && <Icon name="verified" />}
            </div>

            <section className="c-track-card">
              <div className="c-greeting" style={{ alignItems: 'flex-start' }}>
                <div className="c-greeting-main">
                  <span className="c-id-label">ID PESANAN</span>
                  <div className="c-id-row">
                    <span className="c-id-code">{order.ticket_code}</span>
                    <button
                      type="button"
                      className="c-copy-button"
                      aria-label="Salin ID Pesanan"
                      onClick={() => {
                        void navigator.clipboard
                          ?.writeText(order.ticket_code)
                          .then(() => show('ID pesanan berhasil disalin.'))
                          .catch(() => show('ID pesanan tidak dapat disalin.'))
                      }}
                    >
                      <Icon name="content_copy" />
                    </button>
                  </div>
                </div>
                <span className="c-badge">
                  <Icon name={isCash ? 'payments' : 'qr_code_2'} />
                  {isCash ? 'CASH' : 'QRIS'}
                </span>
              </div>

              <div className="c-pay-total-row">
                <div>
                  <small>Total Pembayaran</small>
                  <strong>{formatRupiah(order.total_amount)}</strong>
                </div>
                {isPending && countdown && !isManual && (
                  <span className={`c-countdown${remainingMs !== null && remainingMs <= 0 ? ' expired' : ''}`}>
                    <Icon name="timer" />
                    {remainingMs !== null && remainingMs <= 0
                      ? 'Kedaluwarsa'
                      : countdown}
                  </span>
                )}
              </div>
            </section>

            {isPending && !isCash && (
              <section className="c-track-card c-qr-payment-card">
                <h3>
                  <Icon name="qr_code_scanner" />
                  <span>{isManual ? 'Scan QRIS Statis untuk Membayar' : 'Scan untuk Membayar'}</span>
                  {!isManual && (
                    <span className="c-card-trailing c-qr-live">Live</span>
                  )}
                </h3>

                {order.mock && (
                  <div className="c-info-box c-mb-12">
                    <Icon name="science" />
                    <span>
                      Mode demo aktif. QR ini tidak dapat dibayar melalui
                      aplikasi bank; gunakan tombol simulasi di bawah untuk UAT.
                    </span>
                  </div>
                )}

                <div className="c-qr-canvas">
                  {isManual && storeSettings?.qr_image_url ? (
                    <img src={storeSettings.qr_image_url} alt="Kode QRIS statis" />
                  ) : order.qr_string ? (
                    <QRCodeSVG
                      value={order.qr_string}
                      size={232}
                      level="M"
                      marginSize={2}
                      bgColor="#ffffff"
                      fgColor="#1c1c19"
                      aria-label="Kode QRIS pembayaran"
                    />
                  ) : order.qr_url ? (
                    <img src={order.qr_url} alt="Kode QRIS pembayaran" />
                  ) : (
                    <div className="c-qr-empty">
                      <Icon name="qr_code_2" />
                      <span>QR belum tersedia.</span>
                    </div>
                  )}
                </div>

                <p className="c-qr-nominal">
                  Nominal: <strong>{formatRupiah(order.total_amount)}</strong>
                </p>
                {isManual && (
                  <div className="c-info-box c-mt-12">
                    <Icon name="info" />
                    <span>
                      Setelah transfer, pesanan Anda akan diverifikasi oleh gerai.
                      Status pembayaran akan berubah menjadi lunas setelah verifikasi.
                    </span>
                  </div>
                )}
                {isManual && (
                  <div className="c-proof-upload c-mt-12">
                    <h4>Unggah Bukti Transfer</h4>
                    {proofUploaded ? (
                      <div className="c-info-box">
                        <Icon name="check_circle" />
                        <span>Bukti pembayaran berhasil diunggah. Menunggu verifikasi gerai.</span>
                        {uploadedProofUrl && (
                          <img
                            src={uploadedProofUrl}
                            alt="Bukti transfer"
                            style={{ maxWidth: '100%', marginTop: 8, borderRadius: 8 }}
                          />
                        )}
                      </div>
                    ) : (
                      <>
                        <input
                          type="file"
                          accept="image/*"
                          onChange={(e) => {
                            const file = e.target.files?.[0] ?? null
                            setProofFile(file)
                          }}
                        />
                        <button
                          type="button"
                          className="c-primary-button c-mt-8"
                          disabled={!proofFile || uploadingProof}
                          onClick={() => void handleUploadProof()}
                        >
                          <Icon name="cloud_upload" />
                          {uploadingProof ? 'Mengunggah...' : 'Unggah Bukti'}
                        </button>
                      </>
                    )}
                  </div>
                )}
                {order.expires_at && (
                  <p className="c-qr-expiry">
                    Berlaku sampai {formatDateTime(order.expires_at)}
                  </p>
                )}

                <ol className="c-pay-steps">
                  <li>Buka aplikasi mobile banking atau e-wallet QRIS.</li>
                  <li>Pilih Scan QRIS, lalu arahkan ke kode di atas.</li>
                  <li>Periksa nominal dan konfirmasi pembayaran.</li>
                  <li>
                    {isManual
                      ? 'Pesanan diproses setelah kasir memverifikasi bukti pembayaran.'
                      : 'Status pesanan berubah otomatis setelah lunas.'}
                  </li>
                </ol>

                <button
                  type="button"
                  className="c-primary-button c-mt-12"
                  onClick={() => void checkStatus()}
                >
                  <Icon name="refresh" />
                  Cek Status Pembayaran
                </button>

                {order.mock && !isManual && (
                  <button
                    type="button"
                    className="c-wide-button soft c-mt-8"
                    disabled={simulating}
                    onClick={() => void handleSimulate()}
                  >
                    <Icon name="bolt" />
                    {simulating ? 'Memproses simulasi...' : 'Simulasikan Pembayaran (Demo)'}
                  </button>
                )}
              </section>
            )}

            {isPending && isCash && (
              <section className="c-track-card">
                <h3>
                  <Icon name="payments" />
                  <span>Pembayaran Tunai</span>
                </h3>
                <div className="c-info-box">
                  <Icon name="storefront" />
                  <span>
                    Bayar langsung di gerai saat pesanan diserahkan. Simpan ID
                    pesanan <strong>{order.ticket_code}</strong> untuk ditunjukkan
                    ke kasir.
                  </span>
                </div>
                <button
                  type="button"
                  className="c-primary-button c-mt-12"
                  onClick={() =>
                    navigate(
                      trackingToken ? buildTrackingPath(trackingToken) : '/riwayat',
                    )
                  }
                >
                  <Icon name="timeline" />
                  Lihat Status Pesanan
                </button>
                <button
                  type="button"
                  className="c-wide-button soft c-mt-8"
                  onClick={() => void checkStatus()}
                >
                  <Icon name="refresh" />
                  Cek Status Pembayaran
                </button>
              </section>
            )}

            {isPaid && (
              <section className="c-track-card c-pay-success-card">
                <span className="c-success-check">
                  <Icon name="check" />
                </span>
                <h3>Pembayaran Lunas</h3>
                <p>
                  Dibayar pada {formatDateTime(order.paid_at)}. Pesanan
                  diteruskan ke gerai untuk dikonfirmasi.
                </p>
                {order.gateway_transaction_id && (
                  <p className="c-pay-ref">
                    Ref gateway: <code>{order.gateway_transaction_id}</code>
                  </p>
                )}
                <button
                  type="button"
                  className="c-primary-button c-mt-12"
                  onClick={() =>
                    navigate(
                      trackingToken ? buildTrackingPath(trackingToken) : '/riwayat',
                    )
                  }
                >
                  <Icon name="timeline" />
                  Lihat Status Pesanan
                </button>
                <button
                  type="button"
                  className="c-wide-button soft c-mt-8"
                  onClick={() => navigate('/')}
                >
                  <Icon name="restaurant_menu" />
                  Pesan Menu Lainnya
                </button>
              </section>
            )}

            {(isExpired || isFailed) && (
              <section className="c-track-card">
                <div className="c-error-box" role="alert">
                  <Icon name="timer_off" />
                  <span>
                    {isExpired
                      ? 'Pembayaran kedaluwarsa. Kode QRIS sudah tidak berlaku dan pesanan tidak dapat dibayar.'
                      : 'Pembayaran tidak berhasil. Silakan buat pesanan ulang.'}
                  </span>
                </div>
                <button
                  type="button"
                  className="c-primary-button c-mt-12"
                  onClick={() => navigate('/')}
                >
                  <Icon name="restaurant_menu" />
                  Pesan Ulang
                </button>
                <button
                  type="button"
                  className="c-wide-button soft c-mt-8"
                  onClick={() => void checkStatus()}
                >
                  <Icon name="refresh" />
                  Cek Status Lagi
                </button>
              </section>
            )}

            <section className="c-track-card">
              <h3>
                <Icon name="receipt_long" />
                <span>Rincian Pembayaran</span>
              </h3>
              <div className="c-price-row">
                <span>Subtotal Menu</span>
                <strong>{formatRupiah(order.subtotal_amount)}</strong>
              </div>
              <div className="c-price-row">
                <span>
                  {order.order_type === 'PICKUP'
                    ? 'Ongkos Kirim Pickup'
                    : 'Ongkos Kirim Delivery'}
                </span>
                <strong className={order.shipping_fee === 0 ? 'free' : ''}>
                  {order.shipping_fee === 0
                    ? 'Gratis (Rp0)'
                    : formatRupiah(order.shipping_fee)}
                </strong>
              </div>
              <div className="c-total-box">
                <div>
                  <h4>Total Pembayaran</h4>
                  <p>
                    {isPaid ? 'Sudah dibayar' : 'Belum dibayar'} •{' '}
                    {order.payment_method}
                  </p>
                </div>
                <span>{formatRupiah(order.total_amount)}</span>
              </div>
              {pageError && (
                <p className="c-form-error c-mt-12" role="alert">
                  {pageError}
                </p>
              )}
            </section>
          </>
        )}
      </main>

      {toast}
    </div>
  )
}
